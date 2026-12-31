function [flat, signal_map, block_paths] = ob_compile_model (model, topology_only = false)
  % Inline virtual subsystem boundaries before dependency sorting/integration.
  % Clock inheritance needs the same port mapping before workspace input
  % tables exist. That graph is for analysis only and cannot be executed.
  [edges, rates, inputs] = ob_validate_model (model, ! topology_only);
  % Plain single-output graphs already use flat block numbers and ports.
  % Reuse validated edges and strip editor metadata just as compile_level
  % does. Root Inports, nested graphs and output proxies require remapping.
  blocks = model.blocks;
  kinds = {blocks.type};
  if (! isempty (blocks) && ! any (strcmp (kinds, 'Subsystem') | strcmp (kinds, 'Inport') | strcmp (kinds, 'Goto') | strcmp (kinds, 'From')) ...
      && ! isfield (blocks, 'outputs') && ! any (cellfun ('isclass', {blocks.value}, 'cell')))
    flat.blocks = struct ('type', {blocks(:).type}, 'value', {blocks(:).value}, ...
                          'name', {blocks(:).name}, 'x', {blocks(:).x}, 'y', {blocks(:).y});
    flat.edges = full (double (edges));
    flat.sample_times = rates;
    flat.major_holds = [];
    block_paths = num2cell (1:numel (blocks));
    signal_map = struct ('path', block_paths, 'outputs', block_paths);
  else
    [flat, signal_map, block_paths] = compile_level (model, []);
  endif
  if (topology_only), return; endif
  flat.inputs = inputs;
  if (isfield (model, 'step_endpoint')), flat.step_endpoint = model.step_endpoint; endif
  % Only user-facing control blocks have these rules. Switches used as
  % implementation details (e.g. Multiport Switch) still reject NaN indices.
  if (isfield (model, 'simulink_controls') && model.simulink_controls)
    flat.simulink_controls = false (1, numel (block_paths));
    for id = 1:numel (block_paths)
      path = block_paths{id};
      if (any (path == 0)), continue; endif
      source = model;
      for level = path(1:end-1), source = source.blocks(level).value; endfor
      b = source.blocks(path(end));
      flat.simulink_controls(id) = isfield (b, 'simulink') && isstruct (b.simulink) ...
          && isfield (b.simulink, 'BlockType') ...
          && any (strcmp (b.simulink.BlockType, {'Saturate','Switch','DeadZone'}));
    endfor
  endif
  if (isfield (model, 'simulink_ode4')), flat.simulink_ode4 = model.simulink_ode4; endif
  if (isfield (model, 'simulink_major_delay')), flat.simulink_major_delay = model.simulink_major_delay; endif
  if (isfield (model, 'simulink_delay45')), flat.simulink_delay45 = model.simulink_delay45; endif
  if (isfield (model, 'simulink_level45')), flat.simulink_level45 = model.simulink_level45; endif
  if (isfield (model, 'simulink_ode3')), flat.simulink_ode3 = model.simulink_ode3; endif
  if (isfield (model, 'ode4_period')), flat.ode4_period = model.ode4_period; endif
  % A constant feeding an enabled body does not give a clocked expression
  % an extra hit when the body activates between two clock ticks.
  types = {flat.blocks.type};
  fixed = strcmp (types, 'Constant');
  if (isfield (model, 'constant_input_ports'))
    for id = find (strcmp (types, 'External Input'))
      fixed(id) = any (flat.blocks(id).value == model.constant_input_ports);
    endfor
    flat.constant_inputs = find (fixed & strcmp (types, 'External Input'));
  endif
  % Propagate only through inherited, stateless operations. A clock,
  % Function or feedback loop must never become constant by assumption.
  if (any (strcmp (types, 'Conditional Subsystem')))
    inherited = ismember (types, {'Inport','Outport','Gain','Sum','Product', ...
                                  'Switch','Saturation','Dead Zone'}) ...
                & (flat.sample_times(:, 1)' == 0);
    pending = find (inherited);
    while (! isempty (pending))
      before = nnz (fixed);
      for id = pending
        sources = flat.edges(flat.edges(:, 3) == id, 1);
        fixed(id) = ! isempty (sources) && all (fixed(sources));
      endfor
      if (nnz (fixed) == before), break; endif
      pending = pending(! fixed(pending));
    endwhile
  endif
  for id = find (strcmp (types, 'Conditional Subsystem'))
    incoming = flat.edges(flat.edges(:, 3) == id, :);
    ports = incoming(fixed(incoming(:, 1)), 4);
    if (! isempty (ports)), flat.blocks(id).value.constant_input_ports = ports(:)'; endif
  endfor
  if (isfield (model, 'port_shapes')), flat.port_shapes = model.port_shapes; endif
endfunction

function [flat, signal_map, block_paths, interface_in, interface_out] = compile_level (model, prefix)
  flat.blocks = struct ("type", {}, "value", {}, "name", {}, "x", {}, "y", {});
  flat.edges = zeros (0, 4);
  flat.sample_times = zeros (0, 2);
  flat.major_holds = [];
  rates = ob_sample_times (model);
  signal_map = struct ("path", {}, "outputs", {});
  block_paths = {};
  inputs = outputs = cell (1, numel (model.blocks));
  conditional = unprotected = false (1, numel (model.blocks));
  interface_in = interface_out = [];
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    path = [prefix id];
    offset = numel (flat.blocks);
    options = struct ('mode', 'virtual');
    if (strcmp (block.type, 'Subsystem')), options = ob_execution_options (block.value); endif
    if (strcmp (block.type, 'Subsystem') && ! strcmp (options.mode, 'virtual'))
      conditional(id) = true;
      core = struct ('type', 'Conditional Subsystem', 'value', block.value, ...
                     'name', block.name, 'x', block.x, 'y', block.y);
      flat.blocks(end + 1) = core;
      flat.sample_times(end + 1, :) = rates(id, :);
      inputs{id} = offset + 1;
      outputs{id} = zeros (1, numel (options.initial_outputs));
      block_paths{end + 1} = [path 0];
      for port = 1:numel (outputs{id})
        proxy = struct ('type', 'Conditional Output', 'value', port, ...
                        'name', sprintf('Out%d',port), 'x', block.x, 'y', block.y);
        flat.blocks(end + 1) = proxy;
        flat.sample_times(end + 1, :) = [0 0];
        outputs{id}(port) = numel (flat.blocks);
        flat.edges(end + 1, :) = [offset+1 1 outputs{id}(port) 1];
        block_paths{end + 1} = [path 0 port];
      endfor
    elseif (strcmp (block.type, "Subsystem"))
      [child, child_map, child_paths, child_inports, child_outports] = ...
          compile_level (block.value, path);
      for k = 1:numel (child_map)
        child_map(k).outputs += offset;
      endfor
      child.edges(:, [1 3]) += offset;
      flat.major_holds = [flat.major_holds child.major_holds + offset];
      flat.blocks = [flat.blocks child.blocks];
      flat.edges = [flat.edges; child.edges];
      flat.sample_times = [flat.sample_times; child.sample_times];
      signal_map = [signal_map child_map];
      block_paths = [block_paths child_paths];
      unprotected(id) = isfield (block.value, 'unprotected_transfer') ...
                        && isequal (block.value.unprotected_transfer, true);
      inputs{id} = child_inports + offset;
      outputs{id} = child_outports + offset;
    elseif (strcmp (block.type, 'Function') && ob_function_output_count(block) > 1)
      count = ob_function_output_count (block);
      core = struct ('type', 'Multiple Function', 'value', count, ...
                     'name', block.name, 'x', block.x, 'y', block.y);
      flat.blocks(end + 1) = core;
      flat.sample_times(end + 1, :) = [0 0];
      inputs{id} = offset + 1;
      outputs{id} = zeros (1, count);
      block_paths{end + 1} = [path 0];
      for port = 1:count
        proxy = struct ('type', 'Function Output', 'value', port, ...
                        'name', sprintf('Output%d',port), 'x', block.x, 'y', block.y);
        flat.blocks(end + 1) = proxy;
        flat.sample_times(end + 1, :) = [0 0];
        outputs{id}(port) = numel (flat.blocks);
        flat.edges(end + 1, :) = [offset+1 1 outputs{id}(port) 1];
        block_paths{end + 1} = [path 0 port];
      endfor
    elseif (any (strcmp (block.type, {'Goto', 'From'})))
      % Local Goto/From tags resolve to direct edges below without adding runtime blocks.
      inputs{id} = [];
      outputs{id} = [];
    else
      leaf = struct ("type", block.type, "value", block.value, "name", block.name, ...
                     "x", block.x, "y", block.y);
      if (isempty (prefix) && strcmp (block.type, 'Inport'))
        leaf.type = 'External Input';
      elseif (strcmp (block.type, 'Inport') && isfield (model, 'port_shapes') ...
              && block.value <= numel (model.port_shapes) && ! isempty (model.port_shapes{block.value}))
        % Only flattened internal ports carry [number rows columns].
        leaf.value = [double(block.value) double(model.port_shapes{block.value})];
      endif
      flat.blocks(end + 1) = leaf;
      flat.sample_times(end + 1, :) = rates(id, :);
      inputs{id} = outputs{id} = offset + 1;
      block_paths{end + 1} = path;
      if (strcmp (block.type, "Inport")), interface_in(block.value) = offset + 1; endif
      if (strcmp (block.type, "Outport")), interface_out(block.value) = offset + 1; endif
    endif
    signal_map(end + 1) = struct ("path", path, "outputs", outputs{id});
  endfor
  edges = ob_edges (model);
  % Resolve local Goto -> From references directly to the originating writer.
  block_types = {model.blocks.type};
  goto_ids = find (strcmp (block_types, 'Goto'));
  from_ids = find (strcmp (block_types, 'From'));
  if (! isempty (goto_ids) || ! isempty (from_ids))
    goto_tags = {model.blocks(goto_ids).value};
    resolved_src = zeros (1, numel (model.blocks));
    resolved_port = ones (1, numel (model.blocks));
    for k = 1:numel (from_ids)
      fid = from_ids(k);
      visited = false (1, numel (model.blocks));
      cur = fid;
      while (strcmp (block_types{cur}, 'From'))
        if (visited(cur))
          error ('octave_blocks:AlgebraicLoop', ...
                 'ob_compile_model: algebraic loop through local Goto/From tag ''%s''', model.blocks(cur).value);
        endif
        visited(cur) = true;
        gidx = find (strcmp (goto_tags, model.blocks(cur).value), 1);
        gid = goto_ids(gidx);
        in_row = find (edges(:, 3) == gid, 1);
        if (isempty (in_row))
          resolved_src(fid) = 0;
          break;
        endif
        cur = edges(in_row, 1);
        cur_port = edges(in_row, 2);
        if (! strcmp (block_types{cur}, 'From'))
          resolved_src(fid) = cur;
          resolved_port(fid) = cur_port;
        endif
      endwhile
    endfor
    % Rewrite edges: drop edges feeding Goto and re-source edges from From.
    keep = true (rows (edges), 1);
    for k = 1:rows (edges)
      if (strcmp (block_types{edges(k, 3)}, 'Goto'))
        keep(k) = false;
      elseif (strcmp (block_types{edges(k, 1)}, 'From'))
        fid = edges(k, 1);
        if (resolved_src(fid) > 0)
          edges(k, 1) = resolved_src(fid);
          edges(k, 2) = resolved_port(fid);
        else
          keep(k) = false;
        endif
      endif
    endfor
    edges = edges(keep, :);
    % Map From/Goto signal_map entries to the resolved flat output when available.
    for k = 1:numel (from_ids)
      fid = from_ids(k);
      if (resolved_src(fid) > 0)
        outputs{fid} = outputs{resolved_src(fid)}(resolved_port(fid));
        for sm = 1:numel (signal_map)
          if (isequal (signal_map(sm).path, [prefix fid]))
            signal_map(sm).outputs = outputs{fid};
            break;
          endif
        endfor
      endif
    endfor
  endif
  if (any (unprotected))
    % Direct consumers: the data input (port 1) of an Integrator or Limited
    % Integrator, and arithmetic whose clock resolves to continuous. An
    % arithmetic block with an unresolved (NaN) input clock, for example a
    % Step, Sine Wave or Function input, keeps the 1.0 output-rate hold
    % (see ob_signal_clocks). A Limited Integrator reset port keeps it too.
    [clocks, arithmetic] = ob_signal_clocks (model, edges);
    integrators = ismember ({model.blocks.type}, {'Integrator', 'Limited Integrator'});
    major_consumer = integrators | (arithmetic & clocks(:,1)' == 0);
    buffers = zeros (1, numel (model.blocks));
  endif
  for k = 1:rows (edges)
    edge = edges(k, :);
    source = outputs{edge(1)}(edge(2));
    % Unprotected continuous-to-discrete transfers expose the sampled
    % output to sinks and inherited discrete math. Continuous consumers
    % share one major-step input, including sums with a continuous input.
    id = edge(1);
    if (unprotected(id) && major_consumer(edge(3)) && (! integrators(edge(3)) || edge(4) == 1))
      if (! buffers(id))
        child = model.blocks(id).value;
        if (! isequal ({child.blocks.type}, {'Inport', 'Rate Transition', 'Outport'}) ...
            || ! isequal (ob_edges (child), [1 1 2 1; 2 1 3 1]) ...
            || flat.sample_times(inputs{id}(1) + 1, 1) <= 0)
          error ('octave_blocks:UnprotectedTransfer', ['ob_compile_model: unprotected Rate Transition ' ...
                 'requires the original builder wiring and a positive output clock']);
        endif
        hold_id = numel (flat.blocks) + 1;
        flat.blocks(hold_id) = flat.blocks(inputs{id}(1) + 1);
        flat.blocks(hold_id).name = 'Major step hold';
        flat.sample_times(hold_id, :) = [0 0];
        flat.edges(end+1, :) = [inputs{id}(1) 1 hold_id 1];
        flat.major_holds(end+1) = hold_id;
        block_paths{hold_id} = [prefix id 0];
        buffers(id) = hold_id;
      endif
      source = buffers(id);
    endif
    if (conditional(edge(3)))
      target = inputs{edge(3)}; target_port = edge(4);
    elseif (strcmp (model.blocks(edge(3)).type, "Subsystem"))
      target = inputs{edge(3)}(edge(4)); target_port = 1;
    else
      target = inputs{edge(3)}; target_port = edge(4);
    endif
    flat.edges(end + 1, :) = [source 1 target target_port];
  endfor
endfunction
