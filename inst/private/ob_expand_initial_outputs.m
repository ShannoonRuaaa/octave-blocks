function [model, shapes, root_shapes, out_planar] = ob_expand_initial_outputs (model, input_shapes = [], infer_routes = false, passes = 0, in_planar = [])
  % [MODEL, SHAPES] = ob_expand_initial_outputs (MODEL, INPUT_SHAPES)
  % INFER_ROUTES resolves command-API Mux/Demux widths on an executable
  % copy. Native builders retain the widths supplied at construction.
  % Expand every scalar InitialOutput of the conditional subsystems in MODEL
  % (at any depth) to its Outport's shape, found by static shape
  % propagation, as Simulink does at compile time and the C exporters do
  % (ob_c_conditional_unit): a 2-element port with InitialOutput -4 holds
  % [-4 -4] before its subsystem first executes, even when that is after
  % the start (explicit sample offset) or inside another conditional body.
  % SHAPES{p} is the static shape of MODEL's numbered Outport p, or [] when
  % it is unknown.  INPUT_SHAPES{k} is the shape of numbered Inport k ([]
  % unknown); by default MODEL.inputs gives them.
  %
  % Blocks whose result shape is only known by evaluating them (Function
  % blocks, lookup tables, ...) make what they feed unknown.  Those ports
  % keep their scalar initial output here; the runtime expands it from the
  % first value (ob_conditional_output_shapes, ob_refresh_conditional_outputs).
  % The conditional runtime applies this to every body it initializes;
  % callers that start a run (the editor, sim) apply it to the root model.
  % ROOT_SHAPES optionally exposes first-output sizes by root block ID
  % for command-API sample buffers, without evaluating user functions.
  % IN_PLANAR(k) and OUT_PLANAR(p) mark ports whose vector signal is known
  % to be a two-dimensional row or column in Simulink (see ob_signal_block);
  % any other vector counts as one-dimensional.
  if (nargout >= 3), root_shapes = cell (1, numel (model.blocks)); endif
  out_ids = reshape (find (strcmp ({model.blocks.type}, 'Outport')), 1, []);
  shapes = cell (1, numel (out_ids));
  out_planar = false (1, numel (out_ids));
  if (! infer_routes && nargout < 2 && ! scalar_conditional (model)), return; endif
  in_ids = reshape (find (strcmp ({model.blocks.type}, 'Inport')), 1, []);
  if (isempty (input_shapes) && ! iscell (input_shapes))
    input_shapes = cell (1, numel (in_ids));
    if (isfield (model, 'inputs') && iscell (model.inputs))
      for k = 1:min (numel (in_ids), numel (model.inputs))
        signal = model.inputs{k};
        if (isstruct (signal) && isfield (signal, 'shape') && numel (signal.shape) == 2)
          input_shapes{k} = double (signal.shape(:)');
        elseif (isstruct (signal) && isfield (signal, 'values') && ! isempty (signal.values))
          input_shapes{k} = [1 columns(signal.values)];
        endif
      endfor
    endif
  endif
  input_shapes(end+1:numel (in_ids)) = {[]};
  in_planar(end+1:numel (in_ids)) = false;
  % Only a positive [rows cols] is a shape (an empty value is a model error
  % the run reports).
  valid = @(s) isnumeric (s) && numel (s) == 2 && all (s >= 1) && all (s == fix (s));
  input_shapes(! cellfun (valid, input_shapes)) = {[]};
  % Scalar data through scalar blocks leaves nothing to expand.
  if (! infer_routes && nargout < 2 && ! ob_conditional_may_widen (model, input_shapes)), return; endif
  loops = {};
  if (infer_routes), [model, loops] = hide_loops (model, []); endif
  % Compile a copy with placeholder inputs; the shapes of unknown inputs are
  % tracked here, not taken from the placeholders.
  given = model;    % block numbers of FLAT refer to these bodies
  work = model;
  work.inputs = cell (1, numel (in_ids));
  for k = 1:numel (in_ids)
    shape = input_shapes{k};
    if (isempty (shape)), shape = [1 1]; endif
    work.inputs{k} = ob_input_signal (0, zeros (1, prod (shape)), shape);
  endfor
  try
    [flat, signal_map, paths] = ob_compile_model (work);
    [order, edges] = ob_execution_order (flat, true);
  catch
    return;  % an invalid model reports its error when it runs
  end_try_catch
  types = {flat.blocks.type};
  n = numel (types);
  sources = cell (1, n);
  for k = 1:rows (edges)
    sources{edges(k, 2)}(end+1) = edges(k, 1);
  endfor
  sizes = cell (1, n); ports = cell (1, n);
  planar = false (1, n); port_planar = cell (1, n);
  % A vector parameter of a library block fits a one-dimensional signal of
  % its length, and a two-dimensional one of its own orientation only.
  oriented = false (1, n);
  routing = struct ();
  pending = {};
  columns = zeros (0, 2);    % row operands [block port] that pair with a column
  failure = [];
  for id = reshape (order, 1, [])
    block = flat.blocks(id);
    in = sizes(sources{id});
    switch (types{id})
      case {'Constant', 'Unit Delay', 'Discrete Integrator', 'Integrator', 'Rate Transition'}
        if (isnumeric (block.value) && ndims (block.value) == 2), sizes{id} = size (block.value); endif
        % A library Zero-Order Hold has no user-defined initial condition.
        % Size its zero buffer from the signal before consumers see it.
        if (infer_routes && strcmp (types{id}, 'Rate Transition') && numel (in) == 1 ...
            && ! isempty (in{1}) && ! isequal (in{1}, sizes{id}) && all (paths{id} > 0))
          location = paths{id};
          diagram = ob_model_at (model, location(1:end-1));
          original = diagram.blocks(location(end));
          if (isfield (original, 'simulink') && isfield (original.simulink, 'Kind') ...
              && strcmp (original.simulink.Kind, 'ZeroOrderHold'))
            sizes{id} = in{1};
            initial = zeros (in{1});
            if (isscalar (block.value)), initial(:) = block.value; endif
            diagram.blocks(location(end)).value = initial;
            model = ob_set_model_at (model, location(1:end-1), diagram);
          endif
        endif
      case {'Time', 'Step'}
        sizes{id} = [1 1];
      case 'External Input'
        if (block.value <= numel (input_shapes)), sizes{id} = input_shapes{block.value}; endif
      case {'Scope', 'Inport', 'Outport', 'Saturation', 'Dead Zone', 'Transport Delay'}
        if (! isempty (in)), sizes{id} = in{1}; endif
        if (infer_routes && ob_r2026b () && strcmp (types{id}, 'Transport Delay')), sizes{id} = size (limited_state (block.value)); endif
        if (infer_routes && numel (paths{id}) > 1 && any (strcmp (types{id}, {'Inport','Outport'})))
          % Virtual builders are inlined. Collect the actual incoming
          % dimensions before their provisional selection matrices, then
          % publish the resolved widths at the virtual output boundary.
          path = paths{id}(1:end-1);
          key = ['r' sprintf('_%d', path)];
          port = block.value(1);
          if (strcmp (types{id}, 'Inport'))
            routing.(key).inputs{port} = sizes{id};
            routing.(key).planar(port) = is_vector (sizes{id}) && any (planar(sources{id}));
            if (isempty (failure)), failure = check_history (model, path, sizes{id}, routing.(key).planar(port)); endif
          elseif (any (cellfun (@(body) isequal (body, path), loops)))
            sizes{id} = [];    % known once the body is repeated below
          elseif (isfield (routing, key))
            if (! isfield (routing.(key), 'outputs'))
              try
                [model, routing.(key).outputs, deferred, routing.(key).row] = resolve_route (model, path, routing.(key).inputs, routing.(key).planar);
              catch err
                % A state can still take its width from its input below.
                if (isempty (failure)), failure = err; endif
                [routing.(key).outputs, routing.(key).row] = declared_outputs (model, path, routing.(key));
                deferred = false;
              end_try_catch
              if (deferred), pending(end+1,:) = {key, path}; endif
            endif
            if (! isempty (routing.(key).outputs))
              sizes{id} = routing.(key).outputs{port};
            endif
          endif
        endif
      case 'Function'
        if (infer_routes && ! isempty (failure) && any (strcmp (block.name, {'plus', 'minus', 'times', 'rdivide', 'max', 'min'})))
          sizes{id} = entering_vector (in);
        endif
        if (infer_routes && ! isempty (in) && ! any (cellfun (@isempty, in)))
          mark = loop_mark (given, paths{id});
          if (isempty (failure) && isfield (mark, 'Condition') && prod (in{1}) > 1)
            failure = failure_at ('ob_simulink:InvalidParameter', ...
                                  'A condition of %s has %d elements; it must be a scalar', mark.Condition, prod (in{1}));
          endif
          try
            arity = 2;
            if (! any (strcmp (block.name, {'rem', 'mod'}))), [unused, arity] = ob_c_function (block.name, numel (in)); endif
            if (arity == 1), sizes{id} = ob_c_unary_shape (block.name, in{1});
            elseif (arity == 2 && numel (in) == 2)
              if (infer_routes && ! is_provisional (given, paths{id}))
                [in, columns, failure] = pair_vectors (in, columns, id, [1 2], block.name, failure, planar(sources{id}) | oriented(sources{id}));
              endif
              sizes{id} = broadcast (in{1}, in{2});
            endif
          catch err
            if (! strcmp (err.identifier, 'ob_codegen:Unsupported')), rethrow (err); endif
          end_try_catch
        endif
      case 'Gain'
        if (infer_routes && ob_r2026b () && ! isscalar (block.value) && is_matrix_block (given, paths{id}))
          [in, columns, failure] = matrix_factors (in, columns, id, size (block.value), planar(sources{id}), block.name, failure);
        endif
        if (! isempty (in) && isnumeric (block.value)), sizes{id} = product (size (block.value), in{1}); endif
      case 'Product'
        if (infer_routes && ob_r2026b () && is_matrix_block (given, paths{id}))
          [in, columns, failure] = matrix_factors (in, columns, id, [], planar(sources{id}), block.name, failure);
        endif
        if (numel (in) == 2), sizes{id} = product (in{1}, in{2}); endif
      case 'Sum'
        if (numel (in) == 2)
          if (infer_routes && ! is_provisional (given, paths{id}))
            [in, columns, failure] = pair_vectors (in, columns, id, [1 2], block.name, failure, planar(sources{id}) | oriented(sources{id}));
          endif
          sizes{id} = broadcast (in{1}, in{2});
          if (isempty (sizes{id}) && ! (isempty (loops) && isempty (failure))), sizes{id} = entering_vector (in); endif
        endif
      case 'Switch'
        if (infer_routes && numel (in) == 3 && ! is_provisional (given, paths{id}))
          [in, columns, failure] = pair_vectors (in, columns, id, [1 3], block.name, failure, planar(sources{id}) | oriented(sources{id}));
          if (ob_r2026b ())
            [in, columns, failure] = pair_vectors (in, columns, id, [1 2], block.name, failure, planar(sources{id}) | oriented(sources{id}));
            [in, columns, failure] = pair_vectors (in, columns, id, [3 2], block.name, failure, planar(sources{id}) | oriented(sources{id}));
          endif
        endif
        if (infer_routes && ob_r2026b () && numel (in) == 3 && ! any (cellfun (@isempty, in)) ...
            && prod (in{2}) > 1 && ! is_provisional (given, paths{id}))
          % A vector control selects each element on its own.
          sizes{id} = broadcast (broadcast (in{1}, in{3}), in{2});
        elseif (numel (in) == 3 && isequal (in{1}, in{3})), sizes{id} = in{1};
        elseif (numel (in) == 3 && infer_routes && ! any (cellfun (@isempty, in([1 3]))) ...
                && ((ob_r2026b () && any (cellfun (@prod, in([1 3])) == 1)) || isfield (loop_mark (given, paths{id}), 'Holds')))
          sizes{id} = broadcast (in{1}, in{3});    % align_vectors expands the scalar
        endif
      case 'Conditional Subsystem'
        % Expand the body (and its own nested bodies) with the input shapes
        % reaching it, then publish its port shapes to its outputs.
        options = ob_execution_options (block.value, false);
        controls = 1 + ob_is_combined_mode (options.mode);
        data = sources{id}(1:max (0, end - controls));
        location = paths{id}(1:end-1);
        diagram = ob_model_at (model, location(1:end-1));
        body = diagram.blocks(location(end)).value;
        try
          [body, inner, unused, port_planar{id}] = ob_expand_initial_outputs (body, sizes(data), infer_routes, 0, planar(data));
        catch err
          % The widths behind an unfinished For Each Subsystem come later.
          if (isempty (loops) || ! any (cellfun (@isempty, sizes(data)))), rethrow (err); endif
          if (isempty (failure)), failure = err; endif
          continue;
        end_try_catch
        initial = ob_execution_options (body, false).initial_outputs;
        for port = 1:numel (initial)
          if (port <= numel (inner) && ! isempty (inner{port}) && isscalar (initial{port}) ...
              && ! isequal (inner{port}, [1 1]))
            initial{port} = repmat (initial{port}, inner{port});
          endif
          if (infer_routes && port <= numel (inner) && ! isempty (inner{port}) && ! isscalar (initial{port}) ...
              && ! isequal (size (initial{port}), inner{port}))
            if (numel (initial{port}) != prod (inner{port}) || ! isvector (initial{port}) || all (inner{port} > 1))
              error ('ob_simulink:InvalidParameter', ...
                     'The [%d %d] initial output of %s does not match its [%d %d] output %d', ...
                     size (initial{port}), diagram.blocks(location(end)).name, inner{port}, port);
            endif
            initial{port} = reshape (initial{port}, inner{port});
          endif
          if (! isscalar (initial{port})), inner{port} = size (initial{port}); endif
        endfor
        body.execution.initial_outputs = initial;
        diagram.blocks(location(end)).value = body;
        model = ob_set_model_at (model, location(1:end-1), diagram);
        ports{id} = inner;
      case 'Conditional Output'
        core = sources{id}(1);
        if (block.value <= numel (ports{core})), sizes{id} = ports{core}{block.value}; endif
      case 'Limited Integrator'
        if (infer_routes), sizes{id} = size (limited_state (block.value)); endif
        if (isequal (sizes{id}, [0 0])), sizes{id} = []; endif
      otherwise
        % Multiple Function, Function Output:
        % the shape is only known by evaluating the block.
    endswitch
    if (infer_routes && is_vector (sizes{id}))
      if (strcmp (types{id}, 'Constant')), oriented(id) = ob_r2026b () && is_parameter (given, paths{id});
      elseif (any (strcmp (types{id}, {'Function', 'Gain', 'Sum', 'Switch'})))
        wide = cellfun (@(shape) prod (shape) > 1, in);
        oriented(id) = any (wide) && all (oriented(sources{id}(wide)));
      endif
      planar(id) = is_planar (block, given, paths{id}, in, planar(sources{id}));
      if (strcmp (types{id}, 'External Input')), planar(id) = in_planar(block.value);
      elseif (strcmp (types{id}, 'Conditional Output')), planar(id) = port_planar{sources{id}(1)}(block.value);
      elseif (strcmp (types{id}, 'Outport') && numel (paths{id}) > 1)
        key = ['r' sprintf('_%d', paths{id}(1:end-1))];
        if (isfield (routing, key) && isfield (routing.(key), 'outputs') && ! isempty (routing.(key).outputs)), planar(id) = routing.(key).row; endif
      endif
    endif
  endfor
  if (infer_routes)
    try
      [model, widened] = align_vectors (model, given, flat, types, sources, sizes, paths, columns, planar);
    catch err
      % A block that refused its inputs says more than the states behind it.
      if (ob_r2026b () && ! isempty (failure)), err = failure; endif
      rethrow (err);
    end_try_catch
    if (widened)
      if (passes > n)
        error ('ob_simulink:RoutingShape', 'Cannot infer the signal widths in a feedback loop');
      endif
      [model, shapes, root_shapes, out_planar] = ob_expand_initial_outputs (model, input_shapes, true, passes + 1, in_planar);
      return;
    endif
  endif
  repeated = false;
  for k = 1:numel (loops)
    key = ['r' sprintf('_%d', loops{k})];
    given_shapes = {};
    if (isfield (routing, key)), given_shapes = routing.(key).inputs; endif
    if (isempty (given_shapes) || any (cellfun (@isempty, given_shapes))), continue; endif
    model = repeat_body (model, loops{k}, given_shapes);
    repeated = true;
  endfor
  if (repeated)
    [model, shapes, root_shapes, out_planar] = ob_expand_initial_outputs (model, input_shapes, true, 0, in_planar);
    return;
  endif
  if (! isempty (failure)), rethrow (failure); endif
  if (! isempty (loops))
    error ('ob_simulink:RoutingShape', 'Cannot infer the input widths of the For Each Subsystem %s', path_label (model, [loops{1} 0]));
  endif
  % A fixed Delay can publish before its data input has been visited.
  % Finish those bodies with the complete input table. Recompute downstream
  % widths only if a delay_history marker was consumed, ensuring progress.
  resolved = false;
  for k = 1:rows (pending)
    entry = routing.(pending{k,1});
    [model, result] = resolve_route (model, pending{k,2}, entry.inputs, entry.planar);
    resolved |= ! isempty (result);
  endfor
  if (resolved)
    [model, shapes, root_shapes, out_planar] = ob_expand_initial_outputs (model, input_shapes, infer_routes, 0, in_planar);
    return;
  endif
  if (nargout >= 3)
    for item = signal_map
      if (isscalar (item.path) && ! isempty (item.outputs))
        root_shapes{item.path} = sizes{item.outputs(1)};
      endif
    endfor
  endif
  for k = 1:numel (out_ids)
    port = model.blocks(out_ids(k)).value;
    for item = signal_map
      if (isequal (item.path, out_ids(k)))
        if (isnumeric (port) && isscalar (port) && port >= 1 && port == fix (port))
          shapes{port} = sizes{item.outputs(1)};
          out_planar(port) = planar(item.outputs(1));
        endif
        break;
      endif
    endfor
  endfor
endfunction

function shape = entering_vector (in)
  % A feedback loop whose width is not known yet, such as one through a For
  % Each Subsystem or a Selector, gets it from the vector that enters it.
  shape = [];
  if (numel (in) == 2 && xor (isempty (in{1}), isempty (in{2})) && prod ([in{1} in{2}]) > 1), shape = [in{1} in{2}]; endif
endfunction

function [outputs, row] = declared_outputs (model, path, route)
  % The output size of a Selector that waits for the width of a state in
  % its feedback loop: its InputPortWidth says what will arrive.
  outputs = {}; row = false;
  block = ob_model_at (model, path(1:end-1)).blocks(path(end));
  if (! isfield (block.value, 'signal_spec') || ! isfield (block.value.signal_spec, 'width')), return; endif
  spec = block.value.signal_spec;
  if (any (cellfun (@isempty, route.inputs)) || prod (route.inputs{1}) != 1 || spec.width < 1), return; endif
  route.inputs{1} = [spec.width 1];
  try
    [~, shape, row] = ob_signal_block (spec, route.inputs, route.planar, block.name);
    outputs = {shape};
  catch
    % The original error remains.
  end_try_catch
endfunction

function yes = is_vector (shape)
  yes = numel (shape) == 2 && any (shape == 1) && prod (shape) > 1;
endfunction

function yes = is_planar (block, model, path, in, rows)
  % Whether the vector that BLOCK gives is two-dimensional in Simulink: a
  % Constant with VectorParams1D off, a part of a matrix, or a block that
  % passes on such a vector.
  wide = cellfun (@(shape) prod (shape) > 1, in);
  switch (block.type)
    case 'Constant'
      meta = loop_mark (model, path);
      yes = isfield (meta, 'Params') && isfield (meta.Params, 'VectorParams1D') && strcmp (meta.Params.VectorParams1D, 'off');
    case {'Gain', 'Product'}
      % A matrix times a one-dimensional vector is one-dimensional.
      vectors = cellfun (@is_vector, in);
      yes = any (rows(vectors)) || (any (wide) && ! any (vectors));
    otherwise
      yes = any (rows(wide));
  endswitch
endfunction

function failure = check_history (model, path, shape, planar)
  % The vector history of a multi-step Delay belongs to one channel. One
  % with several channels takes a one-dimensional signal. A block with
  % coefficients has a fixed input width.
  failure = [];
  block = ob_model_at (model, path(1:end-1)).blocks(path(end));
  if (isfield (block.value, 'single_channel') && prod (shape) > 1)
    failure = failure_at ('ob_simulink:InvalidParameter', ...
                          'Delay %s has a [%d %d] input; its InitialCondition needs one row per channel', ...
                          block.name, shape);
  elseif (isfield (block.value, 'channel_history') && (planar || (numel (shape) == 2 && all (shape > 1))))
    failure = failure_at ('ob_simulink:InvalidParameter', ...
                          'Delay %s has a two-dimensional [%d %d] input; an InitialCondition with one row per channel needs a vector', ...
                          block.name, shape);
  elseif (isfield (block.value, 'input_rule') && ! isempty (shape))
    failure = check_rule (block.value.input_rule, block.name, shape, planar);
  endif
endfunction

function failure = check_rule (rule, name, shape, planar)
  % The sizes that a block takes at each of its inputs.
  failure = [];
  count = prod (shape);
  matrix = ! any (shape == 1);
  switch (rule.kind)
    case 'width'
      % The columns of a one-dimensional signal or of a column.
      ok = count == rule.count && (count == 1 || ! (matrix || (planar && shape(2) > 1)));
      text = sprintf ('a vector of %d elements', rule.count);
      if (rule.count == 1), text = 'a scalar'; endif
    case 'elements', ok = count == rule.count && ! matrix; text = sprintf ('a vector of %d elements', rule.count);
    case 'columns', ok = count > 1 || rule.count == 1; text = sprintf ('a signal with %d columns', rule.count);
    case 'vector', ok = count >= rule.least && ! matrix; text = 'a vector';
    otherwise, ok = ! matrix; text = 'a vector';
  endswitch
  if (! ok)
    failure = failure_at ('ob_simulink:InvalidParameter', 'An input of %s has the size [%d %d]; it must be %s', name, shape, text);
  endif
endfunction

function yes = is_parameter (model, path)
  % Whether a Constant holds a parameter of the library block around it. The
  % comparisons use theirs as one-dimensional.
  yes = false;
  if (numel (path) < 2 || any (path == 0)), return; endif
  block = ob_model_at (model, path(1:end-2)).blocks(path(end-1));
  yes = isfield (block, 'simulink') && isfield (block.simulink, 'Kind') ...
        && ! any (strcmp (block.simulink.Kind, {'SubSystem', 'CompareToConstant', 'IntervalTest'})) ...
        && ! is_provisional (model, path);
endfunction

function failure = failure_at (identifier, varargin)
  % An error for rethrow; Octave cannot construct an MException.
  failure = struct ('message', sprintf (varargin{:}), 'identifier', identifier);
endfunction

function yes = is_provisional (model, path)
  % The body of a Mux, Demux or similar block has its final widths only
  % after resolve_route has replaced it.
  yes = false;
  if (numel (path) < 2 || any (path == 0)), return; endif
  block = ob_model_at (model, path(1:end-2)).blocks(path(end-1));
  yes = (isfield (block, 'simulink') && isfield (block.simulink, 'RouteSpec')) ...
        || any (isfield (block.value, {'fir_spec', 'signal_spec', 'for_each_join', 'scalar_inputs', 'element_index', 'delay_history', 'external_initial_storage'}));
endfunction

function mark = loop_mark (model, path)
  % Metadata of a block that ob_unroll_iterator added.
  mark = [];
  if (isempty (path) || any (path == 0)), return; endif
  block = ob_model_at (model, path(1:end-1)).blocks(path(end));
  if (isfield (block, 'simulink') && isstruct (block.simulink)), mark = block.simulink; endif
endfunction

function yes = is_matrix_block (model, path)
  % A library Gain or Product that multiplies matrices.
  meta = loop_mark (model, path);
  yes = isfield (meta, 'Params') && isfield (meta.Params, 'Multiplication') && strncmp (meta.Params.Multiplication, 'Matrix', 6);
endfunction

function [in, columns, failure] = matrix_factors (in, columns, id, gain, planar, name, failure)
  % A one-dimensional factor counts as a column. A scalar signal is a 1-by-1
  % matrix there, not a factor for every element.
  if (any (cellfun (@isempty, in))), return; endif
  for k = 1:numel (in)
    if (in{k}(1) == 1 && in{k}(2) > 1 && ! planar(k))
      columns(end+1,:) = [id k];
      in{k} = fliplr (in{k});
    endif
  endfor
  factors = in;
  if (! isempty (gain)), factors = [{gain} in]; endif
  if (numel (factors) == 2 && factors{1}(2) != factors{2}(1) && isempty (failure))
    failure = failure_at ('ob_simulink:InvalidParameter', ...
                          '%s cannot multiply a [%d %d] by a [%d %d] matrix; a vector signal counts as a column', name, factors{:});
  endif
endfunction

function [in, columns, failure] = pair_vectors (in, columns, id, ports, name, failure, planar)
  % Simulink combines two vectors element by element. A signal has no
  % separate one-dimensional form here, so a row can meet a column; the row
  % then becomes a column. Octave would broadcast the two to a matrix.
  % PLANAR marks the operands that Simulink also knows as two-dimensional.
  shapes = in(ports);
  if (any (cellfun (@isempty, shapes)) || any (cellfun (@prod, shapes) == 1) || isequal (shapes{:})), return; endif
  if (prod (shapes{1}) != prod (shapes{2}) || ! any (shapes{1} == 1) || ! any (shapes{2} == 1) ...
      || (ob_r2026b () && all (planar(ports))))
    if (isempty (failure))
      failure = failure_at ('ob_simulink:InvalidParameter', ...
                            'The inputs of %s have different dimensions, [%d %d] and [%d %d]', name, shapes{:});
    endif
    return;
  endif
  row = ports(1 + (shapes{1}(1) != 1));
  columns(end+1,:) = [id row];
  in{row} = fliplr (in{row});
endfunction

function state = limited_state (value)
  % The initial state when it alone sets the width; [] for vector limits.
  state = value;
  if (! isstruct (value)), return; endif
  state = [];
  if (ob_r2026b () && ! isscalar (value.initial))
    % The library block gives its vector limits the size of the state.
    state = value.initial;
    return;
  endif
  if ((! isfield (value, 'lower') || isscalar (value.lower)) && (! isfield (value, 'upper') || isscalar (value.upper)))
    state = value.initial;
  endif
endfunction

function [model, changed] = align_vectors (model, given, flat, types, sources, sizes, paths, columns, planar)
  % Give each state and its input one common shape, as Simulink does: a
  % scalar takes the width of the other, also at a Switch, and vectors pair element by
  % element. COLUMNS lists the row operands to turn into columns.
  % resolve_route sizes the states of the bodies it replaces, and it numbers
  % their blocks anew, so FLAT says nothing about them.
  changed = false;
  for k = 1:rows (columns)
    location = paths{columns(k,1)};
    if (any (location == 0)), continue; endif
    model = insert_before (model, location, columns(k,2), 'Function', [], 'vec');
    changed = true;
  endfor
  expand_inputs = [];
  for id = find (ismember (types, {'Constant', 'Unit Delay', 'Discrete Integrator', 'Integrator', 'Limited Integrator', 'Rate Transition', 'Transport Delay'}))
    state = flat.blocks(id).value;
    if (strcmp (types{id}, 'Limited Integrator') || (strcmp (types{id}, 'Transport Delay') && ob_r2026b ())), state = limited_state (state); endif
    location = paths{id};
    if (strcmp (types{id}, 'Constant'))
      % Only the constant at which an iterator subsystem restarts a state
      % has an input to match: the next value of that state.
      mark = loop_mark (given, location);
      if (! isfield (mark, 'StartOf')), continue; endif
      sources{id} = find (cellfun (@(path) isequal (path, [location(1:end-1) mark.StartOf]), paths), 1);
    endif
    if (! isnumeric (state) || isempty (state) || isempty (sources{id}) || any (location == 0) ...
        || is_provisional (given, location))
      continue;
    endif
    shape = sizes{sources{id}(1)};
    if (isempty (shape) || isequal (shape, size (state))), continue; endif
    if (isscalar (state))
      state = repmat (state, shape);
    elseif (prod (shape) == 1)
      if (! strcmp (types{id}, 'Rate Transition'))
        expand_inputs(end+1) = id;
      endif
      continue;
    elseif (any (shape == 1) && isvector (state) && prod (shape) == numel (state) && ! (ob_r2026b () && planar(sources{id}(1))))
      state = reshape (state, shape);
    else
      error ('ob_simulink:InvalidParameter', 'The [%d %d] initial condition of %s does not match its [%d %d] input', ...
             size (state), flat.blocks(id).name, shape);
    endif
    diagram = ob_model_at (model, location(1:end-1));
    if (isstruct (flat.blocks(id).value))
      whole = diagram.blocks(location(end)).value;
      whole.initial = state;
      for field = {'lower', 'upper'}
        if (isfield (whole, field{1}) && ! isscalar (whole.(field{1}))), whole.(field{1}) = reshape (whole.(field{1}), size (state)); endif
      endfor
      diagram.blocks(location(end)).value = whole;
    else diagram.blocks(location(end)).value = state; endif
    model = ob_set_model_at (model, location(1:end-1), diagram);
    changed = true;
  endfor
  % In a feedback loop a scalar delay history may widen on this pass.
  % Wait for state widths to settle before inserting a scalar expansion.
  if (changed), return; endif
  for id = expand_inputs
    model = insert_before (model, paths{id}, 1, 'Gain', ones (sizes{id}), 'State width');
    changed = true;
  endfor
  if (changed || ! ob_r2026b ()), return; endif
  % A scalar data input of a Switch takes the width of the other one or of
  % the control. It is still a scalar after every state has its width.
  for id = find (strcmp (types, 'Switch'))
    if (numel (sources{id}) != 3 || any (paths{id} == 0) || is_provisional (given, paths{id})), continue; endif
    shapes = sizes(sources{id});
    if (any (cellfun (@isempty, shapes))), continue; endif
    scalar = cellfun (@prod, shapes) == 1;
    if (all (scalar) || ! any (scalar([1 3]))), continue; endif
    wide = shapes{find (! scalar, 1)};
    for port = find (scalar & [true false true])
      model = insert_before (model, paths{id}, port, 'Gain', ones (wide), 'Scalar width');
    endfor
    changed = true;
  endfor
endfunction

function model = insert_before (model, location, port, type, value, name)
  % Put a stateless block on the line that ends at PORT of a block. Loading
  % a saved diagram takes it out again (remove_signal_helpers).
  diagram = ob_model_at (model, location(1:end-1));
  edges = ob_edges (diagram);
  line = edges(:,3) == location(end) & edges(:,4) == port;
  id = numel (diagram.blocks) + 1;
  diagram.blocks(id).type = type; diagram.blocks(id).value = value; diagram.blocks(id).name = name;
  diagram.blocks(id).x = 0; diagram.blocks(id).y = 0;
  diagram.blocks(id).simulink = struct ('BlockType', 'Hidden', 'MaskType', '', 'Kind', 'Hidden', 'SignalHelper', true, 'Params', struct ());
  diagram.edges = [edges(! line,:); edges(line,1:2) id 1; id 1 location(end) port];
  if (isfield (diagram, 'sample_times') && ! isempty (diagram.sample_times))
    diagram.sample_times(end+1:numel (diagram.blocks),:) = 0;
  endif
  model = ob_set_model_at (model, location(1:end-1), diagram);
endfunction

function [model, outputs, deferred, row] = resolve_route (model, path, inputs, flat)
  outputs = {}; deferred = false; row = false;
  parent = ob_model_at (model, path(1:end-1));
  block = parent.blocks(path(end));
  if (isfield (block.value, 'fir_spec'))
    body = ob_fir_from_ports (block.value.fir_spec, inputs);
    outputs = inputs(1);
    model = ob_set_model_at (model, path, body);
    return;
  endif
  if (isfield (block.value, 'for_each_join'))
    if (any (cellfun (@isempty, inputs))), return; endif
    [body, shape] = join_results (block.value.for_each_join, inputs, block.name);
    % A state of an iteration can still become wider.
    body.for_each_join = block.value.for_each_join;
    outputs = {shape};
    model = ob_set_model_at (model, path, body);
    return;
  endif
  if (isfield (block.value, 'signal_spec'))
    if (any (cellfun (@isempty, inputs))), return; endif
    spec = block.value.signal_spec;
    [body, shape, row] = ob_signal_block (spec, inputs, flat, block.name);
    % A state in a feedback loop can still become wider.
    body.signal_spec = spec;
    outputs = {shape};
    model = ob_set_model_at (model, path, body);
    return;
  endif
  if (isfield (block.value, 'input_rule') && strcmp (block.value.input_rule.kind, 'equal'))
    if (! any (cellfun (@isempty, inputs)) && prod (inputs{1}) != prod (inputs{2}))
      error ('ob_simulink:InvalidParameter', 'The inputs of %s have different sizes, [%d %d] and [%d %d]', block.name, inputs{:});
    endif
    return;
  endif
  if (isfield (block.value, 'pid_shapes'))
    rule = block.value.pid_shapes;
    if (rule.reset > 0 && rule.reset <= numel (inputs) && prod (inputs{rule.reset}) > 1)
      error ('ob_simulink:InvalidParameter', 'The reset signal of %s must be a scalar', block.name);
    endif
    data = inputs(1:min (end, rule.data));
    if (rule.filter > 1 && ! any (cellfun (@isempty, data)) && max (cellfun (@prod, data)) != rule.filter)
      error ('ob_simulink:InvalidParameter', ...
             'InitialConditionForFilter of %s has %d elements; with this FilterMethod it must be a scalar or as wide as the input', ...
             block.name, rule.filter);
    endif
    return;
  endif
  if (isfield (block.value, 'scalar_inputs'))
    % An If condition must be scalar, so an unindexed input must be too.
    for k = block.value.scalar_inputs
      if (k <= numel (inputs) && prod (inputs{k}) > 1)
        error ('ob_simulink:InvalidParameter', ...
               'Input %d of %s has %d elements; select one, such as u%d(1)', k, block.name, prod (inputs{k}), k);
      endif
    endfor
    return;
  endif
  if (isfield (block.value, 'element_index'))
    if (isempty (inputs{1}))
      error ('ob_simulink:RoutingShape', 'Cannot infer the input width of %s in %s', block.name, path_label (model, path));
    endif
    body = block.value;
    basis = zeros (1, prod (inputs{1}));
    if (all (inputs{1} > 1) || body.element_index > numel (basis))
      error ('ob_simulink:InvalidParameter', '%s of %s is not an element of its [%d %d] input', ...
             block.name, path_label (model, path), inputs{1});
    endif
    basis(body.element_index) = 1;
    if (inputs{1}(2) == 1)
      body.blocks(2).value = basis;
    else
      body.blocks(2).type = 'Constant';
      body.blocks(2).value = basis';
      body.blocks(4) = body.blocks(2);
      body.blocks(4).type = 'Product';
      body.blocks(4).value = [];
      body.blocks(4).name = 'Select';
      body.edges = [1 1 4 1; 2 1 4 2; 4 1 3 1];
    endif
    body = rmfield (body, 'element_index');
    outputs = {[1 1]};
    model = ob_set_model_at (model, path, body);
    return;
  endif
  if (isfield (block.value, 'delay_history'))
    if (numel (inputs) < 2 || isempty (inputs{1}))
      deferred = true;
      return;
    endif
    if (isempty (inputs{end})), return; endif
    [body, shape] = delay_history (block, inputs{1}, inputs{end});
    outputs = {shape};
    model = ob_set_model_at (model, path, body);
    return;
  endif
  if (isfield (block.value, 'external_initial_storage'))
    % The data and external initial condition determine the state size.
    % Reset detection and first-hit flags stay scalar.
    body = block.value;
    storage = body.external_initial_storage;
    shape = size (body.blocks(storage(1)).value);
    ends = [1 numel(inputs)];
    for k = ends
      if (isempty (inputs{k}) || prod (inputs{k}) == 1), continue; endif
      if (prod (shape) != 1 && ! isequal (shape, inputs{k}))
        if (! ob_r2026b () || prod (shape) != prod (inputs{k}) || ! is_vector (shape) || ! is_vector (inputs{k}) || all (flat(ends)))
          error ('ob_simulink:InvalidParameter', 'Incompatible data and initial state dimensions at %s', block.name);
        endif
        shape = [prod(shape) 1];
        continue;
      endif
      shape = inputs{k};
    endfor
    if (ob_r2026b ())
      for k = ends
        if (isempty (inputs{k}) || isequal (inputs{k}, shape)), continue;
        elseif (prod (inputs{k}) == 1), body = after_port (body, k, 'Gain', ones (shape));
        else body = after_port (body, k, 'Function', []); endif
      endfor
    endif
    for id = storage
      if (isscalar (body.blocks(id).value))
        body.blocks(id).value = repmat (body.blocks(id).value, shape);
      endif
    endfor
    outputs = {shape};
    model = ob_set_model_at (model, path, body);
    return;
  endif
  if (! isfield (block, 'simulink') || ! isfield (block.simulink, 'RouteSpec')), return; endif
  spec = block.simulink.RouteSpec;
  if (any (cellfun (@isempty, inputs)))
    if (any (spec == -1))
      error ('ob_simulink:RoutingShape', 'Cannot infer widths at %s from an unknown signal shape', block.name);
    endif
    return;
  endif
  if (ob_r2026b () && isscalar (inputs) && strcmp (block.simulink.Kind, 'Mux') && isequal (spec, 1))
    % A Mux with one port passes any signal on.
    [body, shape, row] = ob_signal_block (struct ('kind', 'copy'), inputs, flat, block.name);
    outputs = body.signal_sizes = {shape};
    model = ob_set_model_at (model, path, body);
    return;
  endif
  if (any (cellfun (@(s) all (s > 1), inputs)))
    error ('ob_simulink:RoutingShape', 'Block %s requires scalar or vector signals', block.name);
  endif
  widths = cellfun (@prod, inputs);
  if (strcmp (block.simulink.Kind, 'Mux'))
    if (! isscalar (spec) && any (spec != -1 & spec != widths))
      error ('ob_simulink:MuxWidth', 'Mux %s expects widths %s, received %s', ...
             block.name, mat2str (spec), mat2str (widths));
    endif
    if (ob_r2026b () && any (flat))
      % Rows give a row, and a row and a column do not fit together.
      [body, shape, row] = ob_signal_block (struct ('kind', 'concatenate', 'dimension', 0), inputs, flat, block.name);
      outputs = body.signal_sizes = {shape};
    else
      body = ob_mux (numel (widths), widths);
      outputs = {[sum(widths) 1]};
    endif
  else
    % Divide the remaining components among inherited ports. Earlier
    % ports receive the extra components for a nonuniform split.
    inherited = find (spec == -1);
    n = numel (inherited);
    uneven = isscalar (spec) && mod (widths, spec) != 0;
    if (n > 0)
      available = widths - sum (spec(spec > 0));
      if (available < n)
        error ('ob_simulink:DemuxWidth', 'Demux %s needs at least one component per inherited port', block.name);
      endif
      spec(inherited) = floor (available/n) + ((1:n) <= mod (available,n));
      uneven = mod (available, n) != 0;
    endif
    if ((! isscalar (spec) && sum (spec) != widths) || (isscalar (spec) && spec > widths))
      error ('ob_simulink:DemuxWidth', 'Demux %s cannot split width %d with Outputs %s', ...
             block.name, widths, mat2str (spec));
    endif
    body = ob_demux (spec, widths);
    gains = find (strcmp ({body.blocks.type}, 'Gain'));
    outputs = arrayfun (@(g) [rows(body.blocks(g).value) 1], gains, 'uniformoutput', false);
    if (ob_r2026b () && any (flat))
      row = true;
      if (inputs{1}(2) > 1)
        [body, outputs] = row_parts (cellfun (@prod, outputs));
        body.signal_sizes = outputs;
      endif
    endif
    if (uneven)
      warning ('ob_simulink:NonuniformDemux', ...
               'Demux %s distributes input width %d unevenly across outputs %s', ...
               block.name, widths, mat2str (cellfun (@prod, outputs)));
    endif
  endif
  model = ob_set_model_at (model, path, body);
endfunction

function body = after_port (body, port, type, value)
  % Widen the scalar of an input, or make its row a column.
  input = find (strcmp ({body.blocks.type}, 'Inport') & cellfun (@(v) isequal (v, port), {body.blocks.value}), 1);
  lines = body.edges(:,1) == input;
  if (any (ismember ({body.blocks(body.edges(lines,3)).name}, {'Input shape', 'vec'}))), return; endif
  name = 'Input shape';
  if (strcmp (type, 'Function')), name = 'vec'; endif
  [body, id] = ob_builder_block (body, type, value, name, .05, .5);
  body.edges(lines,1) = id;
  body.edges(end+1,:) = [input 1 id 1];
  if (isfield (body, 'sample_times') && ! isempty (body.sample_times)), body.sample_times(end+1:id,:) = 0; endif
endfunction

function [body, shapes] = row_parts (widths)
  % A Demux of a row gives rows.
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u', .05, .5);
  first = 0;
  count = numel (widths);
  for k = 1:count
    part = eye (sum (widths))(:,first + (1:widths(k)));
    first += widths(k);
    [body, part] = B (body, 'Constant', part, 'Columns', .3, k / (count + 1));
    [body, y] = B (body, 'Product', [], 'Select', .5, k / (count + 1), [u part]);
    body = B (body, 'Outport', k, sprintf ('y%d', k), .95, k / (count + 1), y);
    shapes{k} = [1 widths(k)];
  endfor
endfunction

function [model, found] = hide_loops (model, path)
  % Replace the body of each For Each Subsystem by a stand-in without
  % signal paths until the widths of its inputs give the number of
  % iterations. FOUND lists the paths of these bodies.
  found = {};
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    body = model.blocks(id).value;
    if (! isstruct (body) || ! isfield (body, 'blocks')), continue; endif
    if (! isfield (body, 'for_each_body'))
      if (! isfield (body.blocks, 'simulink') || ! strcmp (ob_execution_mode (body), 'virtual')), continue; endif
      control = find (cellfun (@(meta) isstruct (meta) && isfield (meta, 'ForEachSpec'), {body.blocks.simulink}), 1);
      if (isempty (control))
        [model.blocks(id).value, inner] = hide_loops (body, [path id]);
        found = [found inner];
        continue;
      endif
      model.blocks(id).value = stand_in (body, control);
    endif
    found{end+1} = [path id];
  endfor
endfunction

function stub = stand_in (body, control)
  out = find (strcmp ({body.blocks.type}, 'Outport'));
  stub = struct ('blocks', body.blocks([find(strcmp ({body.blocks.type}, 'Inport')) out control]), ...
                 'execution', struct ('mode', 'virtual'), 'for_each_body', body, 'for_each_block', control);
  last = numel (stub.blocks);
  stub.blocks(last).simulink = [];
  sinks = (last-numel (out):last-1)(:);
  one = ones (numel (out), 1);
  stub.edges = [last*one one sinks one];
endfunction

function model = repeat_body (model, path, shapes)
  % One copy of a For Each body per iteration, with its own states.
  block = ob_model_at (model, path(1:end-1)).blocks(path(end));
  template = block.value.for_each_body;
  control = block.value.for_each_block;
  spec = template.blocks(control).simulink.ForEachSpec;
  flat = ! any (cellfun (@(s) all (s > 1), shapes));
  count = [];
  % An open or grounded input gives every iteration a partition of zeros.
  parent = ob_model_at (model, path(1:end-1));
  edges = ob_edges (parent);
  grounded = false (1, numel (shapes));
  for line = edges(edges(:,3) == path(end),:)'
    source = parent.blocks(line(1));
    if (spec.partition(line(4)) && isfield (source, 'simulink') && (isfield (source.simulink, 'OpenInput') ...
        || (isfield (source.simulink, 'Kind') && strcmp (source.simulink.Kind, 'Ground'))))
      grounded(line(4)) = true;
    endif
  endfor
  spec.partition &= ! grounded;
  whole = ! spec.partition;
  for k = find (spec.partition)
    extent = 1;
    if (! all (shapes{k} > 1))
      % A vector counts as one-dimensional, so it is a column here.
      if (spec.dimension(k) == 1), extent = prod (shapes{k}); endif
    elseif (spec.dimension(k) <= 2)
      extent = shapes{k}(spec.dimension(k));
    endif
    n = (extent - spec.width(k)) / (spec.width(k) + spec.offset(k)) + 1;
    whole(k) = extent == spec.width(k);
    if (spec.iterations > 0)
      % A given count takes the first partitions and ignores the rest.
      if (n < spec.iterations)
        error ('ob_simulink:InvalidParameter', ...
               'Input %d of the For Each Subsystem %s has too few elements for the %d iterations of SpecifiedNumIters', ...
               k, block.name, spec.iterations);
      endif
      n = spec.iterations;
    elseif (n < 1 || n != fix (n))
      error ('ob_simulink:InvalidParameter', ...
             'Input %d of the For Each Subsystem %s has %d elements in dimension %d, which partitions of width %d and offset %d do not divide', ...
             k, block.name, extent, spec.dimension(k), spec.width(k), spec.offset(k));
    elseif (! isempty (count) && n != count)
      error ('ob_simulink:InvalidParameter', 'The inputs of the For Each Subsystem %s give %d and %d iterations', block.name, count, n);
    endif
    count = n;
  endfor
  if (isempty (count)), count = max (1, spec.iterations); endif
  B = @ob_builder_block;
  body = B ();
  in = find (strcmp ({template.blocks.type}, 'Inport'));
  source = zeros (1, numel (in));
  for k = 1:numel (in)
    port = template.blocks(in([template.blocks(in).value] == k));
    [body, source(k)] = B (body, 'Inport', k, port.name, .05, k / (numel (in) + 1));
    if (spec.partition(k) && shapes{k}(1) == 1 && shapes{k}(2) > 1 && (! whole(k) || spec.dimension(k) > 1))
      [body, source(k)] = B (body, 'Function', [], 'vec', .15, k / (numel (in) + 1), source(k));
    endif
  endfor
  for k = find (grounded)
    [body, source(k)] = B (body, 'Constant', zeros (spec.width(k), 1), port.name, .15, k / (numel (in) + 1));
  endfor
  copies = zeros (1, count);
  for n = 1:count
    y = n / (count + 1);
    pieces = source;
    for k = find (! whole)
      first = (n - 1) * (spec.width(k) + spec.offset(k));
      index = first + (1:spec.width(k));
      label = sprintf ('%d:%d', index(1), index(end));
      if (! all (shapes{k} > 1))
        [body, pieces(k)] = B (body, 'Gain', eye (prod (shapes{k}))(index,:), label, .3, y, source(k));
      elseif (spec.dimension(k) == 1)
        [body, pieces(k)] = B (body, 'Gain', eye (shapes{k}(1))(index,:), label, .3, y, source(k));
      else
        [body, columns] = B (body, 'Constant', eye (shapes{k}(2))(:,index), label, .25, y);
        [body, pieces(k)] = B (body, 'Product', [], label, .3, y, [source(k) columns]);
      endif
    endfor
    copy = template;
    copy.blocks(control).simulink = [];
    copy.blocks(control).value = n - 1;
    [body, copies(n)] = B (body, 'Subsystem', copy, sprintf ('Iteration %d', n), .5, y, pieces);
  endfor
  out = find (strcmp ({template.blocks.type}, 'Outport'));
  for k = 1:numel (out)
    port = template.blocks(out([template.blocks(out).value] == k));
    y = k / (numel (out) + 1);
    join = ob_mux (count, ones (1, count));
    join.for_each_join = struct ('dimension', spec.join(k), 'flat', flat);
    [body, joined] = B (body, 'Subsystem', join, sprintf ('Join %d', k), .75, y, copies);
    body.edges(body.edges(:,3) == joined,2) = k;
    body = B (body, 'Outport', k, port.name, .95, y, joined);
  endfor
  body.repeated = struct ('template', template, 'copy', copies(1));
  model = ob_set_model_at (model, path, body);
endfunction

function [body, shape] = join_results (spec, shapes, name)
  % Concatenate the results of the iterations of a For Each Subsystem.
  count = numel (shapes);
  piece = shapes{1};
  % With vector inputs only, a row result stands for a one-dimensional one.
  row = spec.flat && piece(1) == 1 && piece(2) > 1;
  if (row), piece = fliplr (piece); endif
  if (spec.dimension > 2 && count > 1)
    error ('ob_simulink:UnsupportedFeature', '%s cannot concatenate along dimension %d', name, spec.dimension);
  endif
  B = @ob_builder_block;
  body = B ();
  total = [];
  for k = 1:count
    y = k / (count + 1);
    [body, u] = B (body, 'Inport', k, sprintf ('u%d', k), .05, y);
    if (row), [body, u] = B (body, 'Function', [], 'vec', .2, y, u); endif
    if (count > 1 && spec.dimension == 1)
      place = eye (count * piece(1))(:,(k-1)*piece(1) + (1:piece(1)));
      [body, u] = B (body, 'Gain', place, 'Place', .4, y, u);
    elseif (count > 1)
      place = eye (count * piece(2))((k-1)*piece(2) + (1:piece(2)),:);
      [body, place] = B (body, 'Constant', place, 'Columns', .3, y);
      [body, u] = B (body, 'Product', [], 'Place', .4, y, [u place]);
    endif
    if (isempty (total)), total = u;
    else [body, total] = B (body, 'Sum', [], 'Join', .4 + .4*k/count, .5, [total u]); endif
  endfor
  shape = piece;
  if (spec.dimension <= 2), shape(spec.dimension) *= count; endif
  body = B (body, 'Outport', 1, 'y', .95, .5, total);
endfunction

function label = path_label (model, path)
  label = ob_model_at (model, path(1:end-2)).blocks(path(end-1)).name;
endfunction

function [body, shape] = delay_history (block, data, initial)
  body = block.value;
  spec = body.delay_history;
  body = rmfield (body, 'delay_history');
  n = numel (spec.stages);
  shape = data;
  captured = [];
  if (prod (initial) == 1)
    if (prod (data) > 1)
      body = expand_scalar (body, spec.seed, data, 'Expand initial');
    endif
  else
    % A vector supplies one channel's history. For multiple channels
    % each column contains one sample, oldest first.
    column = n > 1 && isequal (initial, [n 1]);
    if (column)
      shape = [1 1];
    elseif (initial(2) == n)
      shape = [initial(1) 1];
    else
      error ('ob_simulink:InvalidParameter', 'Delay %s needs one initial history column per stage', block.name);
    endif
    if (prod (data) == 1 && prod (shape) > 1)
      body = expand_scalar (body, spec.data, shape, 'Expand data');
    elseif (! isequal (shape, data))
      error ('ob_simulink:InvalidParameter', 'Delay %s history must match the data channels', block.name);
    endif
    if (n > 1)
      % One hit reads one column, oldest first. Project the captured
      % history on 1 - min (abs (column - position), 1), which is exactly
      % one at that column and zero elsewhere, so storage and work grow
      % linearly with the number of stages.
      captured = initial;
      index = spec.first + (0:n-1);
      if (! column), index = index.'; endif
      B = @ob_builder_block;
      [body, index] = B (body, 'Constant', index, 'Columns', .4, .1);
      [body, one] = B (body, 'Constant', 1, 'Unit', .4, .02);
      [body, weight] = B (body, 'Function', [], 'minus', .5, .1, [index spec.position]);
      [body, weight] = B (body, 'Function', [], 'abs', .55, .1, weight);
      [body, weight] = B (body, 'Function', [], 'min', .6, .1, [weight one]);
      [body, weight] = B (body, 'Function', [], 'minus', .65, .1, [one weight]);
      factors = [spec.history weight];
      if (column), factors = fliplr (factors); endif
      [body, sample] = B (body, 'Product', [], 'Sample', .7, .2, factors);
      edge = body.edges(:,3) == spec.select & body.edges(:,4) == 3;
      body.edges(edge,1) = sample;
    endif
  endif
  if (isempty (captured)), captured = shape; endif
  for id = [spec.stages spec.hold]
    body.blocks(id).value = zeros (shape);
  endfor
  body.blocks(spec.captured).value = zeros (captured);
  if (isfield (body, 'sample_times'))
    body.sample_times(end+1:numel (body.blocks),:) = 0;
  endif
endfunction

function body = expand_scalar (body, source, shape, name)
  edges = find (body.edges(:,1) == source);
  [body, expanded] = ob_builder_block (body, 'Gain', ones (shape), name, .2, .2, source);
  body.edges(edges,1) = expanded;
endfunction

function shape = product (a, b)
  % Octave's matrix product (scalars scale); [] when unknown or invalid.
  shape = [];
  if (isempty (a) || isempty (b)), return; endif
  if (prod (a) == 1), shape = b;
  elseif (prod (b) == 1), shape = a;
  elseif (a(2) == b(1)), shape = [a(1) b(2)]; endif
endfunction

function shape = broadcast (a, b)
  % Octave's element-wise broadcasting; [] when unknown or invalid.
  shape = [];
  if (isempty (a) || isempty (b) || any (a != b & a != 1 & b != 1)), return; endif
  shape = max (a, b);
endfunction

function yes = scalar_conditional (model)
  % Whether some conditional subsystem inside MODEL has a scalar initial
  % output (otherwise there is nothing to expand).
  yes = false;
  for k = reshape (find (strcmp ({model.blocks.type}, 'Subsystem')), 1, [])
    body = model.blocks(k).value;
    if (! isstruct (body) || ! isfield (body, 'blocks')), continue; endif
    try
      options = ob_execution_options (body, false);
    catch
      continue;
    end_try_catch
    if (! strcmp (options.mode, 'virtual') && any (cellfun (@isscalar, options.initial_outputs)))
      yes = true; return;
    endif
    if (scalar_conditional (body)), yes = true; return; endif
  endfor
endfunction
