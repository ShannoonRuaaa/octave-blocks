function model = ob_resolve_buses (model)
  % MODEL = OB_RESOLVE_BUSES (MODEL) replaces each line that carries a
  % virtual bus by one line for each signal in the bus. No runtime, exporter
  % or clock rule then needs to know about buses: every signal keeps its own
  % width and sample time.
  %
  % Bus Creator and Bus Selector blocks become virtual subsystems that only
  % connect ports. A virtual bus that crosses a subsystem boundary gets one
  % port for each signal. The block that had the single port carries the
  % first signal, and hidden blocks at the end of the diagram carry the
  % others, so public block numbers do not change. A block that passes a bus
  % on, such as a Unit Delay, is copied for each signal in the same way.
  %
  % Every other block reads a bus as a vector with all its signals. A hidden
  % Vector Concatenate block makes this vector.
  %
  % Every block whose ports were renumbered records the old number of each
  % port in simulink.BusPorts. restore_buses in ob_simulink.m is the inverse.
  if (! has_bus_block (model)), return; endif
  % TREES holds the structure and WIDTHS the number of signals of each
  % output port that was visited, as a mark of 0 while it is being computed.
  context = struct ('root', model, 'trees', containers.Map (), 'widths', containers.Map ());
  model = expand_diagram (context, model, []);
endfunction

function yes = has_bus_block (model)
  yes = false;
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    block = model.blocks(id);
    yes = any (strcmp (kind_of (block), {'BusCreator', 'BusSelector'})) || needs_bus (block) ...
          || (is_open (block) && has_bus_block (block.value));
    if (yes), return; endif
  endfor
endfunction

function kind = kind_of (block)
  kind = '';
  if (isfield (block, 'simulink') && isstruct (block.simulink) && isfield (block.simulink, 'Kind')), kind = block.simulink.Kind; endif
endfunction

function yes = needs_bus (block)
  % A Signal Conversion that is asked for a virtual bus.
  yes = strcmp (kind_of (block), 'SignalConversion') && strcmp (block.simulink.Params.ConversionOutput, 'Virtual bus');
endfunction

function yes = passes_bus (block)
  % A block whose output has the same elements as its data inputs. One whose
  % initial condition is a vector works on a vector instead.
  yes = false;
  kind = kind_of (block);
  switch (kind)
    case {'ZeroOrderHold', 'ManualSwitch', 'Switch', 'Merge'}, yes = true;
    case {'UnitDelay', 'Memory', 'Delay', 'RateTransition'}, yes = state_size (block) <= 1 && ob_block_ports (block) == 1;
    case 'SignalSpecification', yes = strcmp (strtrim (block.simulink.Params.Dimensions), '-1');
    case 'MultiPortSwitch', yes = ob_block_ports (block) > 2;
  endswitch
endfunction

function count = state_size (block)
  % The largest number of elements that a block stores as initial values.
  count = 0;
  if (isstruct (block.value) && isfield (block.value, 'single_channel')), count = Inf; return; endif
  if (strcmp (block.type, 'Subsystem'))
    for inner = block.value.blocks, count = max (count, state_size (inner)); endfor
  elseif (any (strcmp (block.type, {'Unit Delay', 'Rate Transition'})))
    count = numel (block.value);
  endif
endfunction

function ports = data_ports (block)
  % The inputs of a block that passes a bus on, without its control input.
  ports = 1:ob_block_ports (block);
  if (strcmp (kind_of (block), 'Switch')), ports = [1 3];
  elseif (strcmp (kind_of (block), 'MultiPortSwitch')), ports(1) = []; endif
endfunction

function yes = is_open (block)
  % A subsystem of the user, not the body of a library block.
  yes = strcmp (block.type, 'Subsystem') && any (strcmp (kind_of (block), {'', 'SubSystem'}));
endfunction

function name = shown_name (block)
  name = block.name;
  if (isfield (block, 'simulink') && isstruct (block.simulink) && isfield (block.simulink, 'DisplayName')), name = block.simulink.DisplayName; endif
endfunction

function name = full_name (context, path, id)
  names = {};
  model = context.root;
  for level = [path id]
    names{end+1} = shown_name (model.blocks(level));
    if (strcmp (model.blocks(level).type, 'Subsystem')), model = model.blocks(level).value; endif
  endfor
  name = strjoin (names, '/');
endfunction

%% ---------------------------------------------------------------- structure

function source = wire_into (context, path, id, port)
  % The output port [PATH ID PORT] that drives an input port, or [].
  edges = ob_edges (ob_model_at (context.root, path));
  row = find (edges(:,3) == id & edges(:,4) == port, 1);
  source = [];
  if (! isempty (row)), source = [path edges(row,1:2)]; endif
endfunction

function source = pass_through (context, source, convert = true)
  % Follow an output port back through the ports of subsystems and Goto and
  % From blocks, and with CONVERT through Signal Conversion blocks. They all
  % carry a bus unchanged.
  for step = 1:10000
    if (isempty (source)), return; endif
    path = source(1:end-2); id = source(end-1);
    diagram = ob_model_at (context.root, path);
    block = diagram.blocks(id);
    if (strcmp (block.type, 'Inport') && ! isempty (path))
      source = wire_into (context, path(1:end-1), path(end), block.value);
    elseif (strcmp (block.type, 'From'))
      target = find (strcmp ({diagram.blocks.type}, 'Goto') & cellfun (@(tag) isequal (tag, block.value), {diagram.blocks.value}), 1);
      if (isempty (target)), source = []; else source = wire_into (context, path, target, 1); endif
    elseif (is_open (block))
      target = find (strcmp ({block.value.blocks.type}, 'Outport') & cellfun (@(port) isequal (port, source(end)), {block.value.blocks.value}), 1);
      if (isempty (target)), source = []; else source = wire_into (context, [path id], target, 1); endif
    elseif (convert && strcmp (kind_of (block), 'SignalConversion'))
      source = wire_into (context, path, id, 1);
    else
      return;
    endif
  endfor
  error ('octave_blocks:AlgebraicLoop', 'A line of %s leads back to itself', full_name (context, path, id));
endfunction

function tree = bus_of (context, source)
  % The bus at an output port: NAMES of its elements and SOURCES, the output
  % ports that supply them. [] for an ordinary signal.
  tree = [];
  source = pass_through (context, source);
  if (isempty (source)), return; endif
  path = source(1:end-2); id = source(end-1); port = source(end);
  block = ob_model_at (context.root, path).blocks(id);
  kind = kind_of (block);
  key = sprintf ('%d ', source);
  if (passes_bus (block))
    if (! isKey (context.trees, key)), context.trees(key) = passed_bus (context, source); endif
    tree = context.trees(key);
    return;
  endif
  if (! any (strcmp (kind, {'BusCreator', 'BusSelector'}))), return; endif
  if (isKey (context.trees, key))
    tree = context.trees(key);
    if (isequal (tree, 0))
      error ('octave_blocks:AlgebraicLoop', 'The bus of %s contains itself', full_name (context, path, id));
    endif
    return;
  endif
  context.trees(key) = 0;
  if (strcmp (kind, 'BusCreator'))
    tree = struct ('names', {element_names(context, path, id)}, 'sources', {cell(1, ob_block_ports (block))});
    for k = 1:numel (tree.names), tree.sources{k} = wire_into (context, path, id, k); endfor
  else
    items = block.value.bus_outputs;
    tree = selected_bus (context, path, id);
    if (numel (items) == 1 || ! block.value.output_as_bus)
      % A single element leaves as it is, also when a bus is asked for.
      tree = bus_of (context, tree.sources{port});
    endif
  endif
  context.trees(key) = tree;
endfunction

function tree = passed_bus (context, source)
  % The bus that leaves a block which passes one on. Follow all data inputs
  % back: every signal found there must be a bus with the same elements.
  % Otherwise the block works on vectors and TREE is [].
  tree = names = [];
  seen = {};
  waiting = {source};
  while (! isempty (waiting))
    source = waiting{1};
    waiting(1) = [];
    if (! isempty (source)), source = pass_through (context, source); endif
    if (isempty (source)), tree = []; return; endif
    key = sprintf ('%d ', source);
    if (any (strcmp (seen, key))), continue; endif
    seen{end+1} = key;
    path = source(1:end-2); id = source(end-1);
    block = ob_model_at (context.root, path).blocks(id);
    if (passes_bus (block))
      for port = data_ports (block), waiting{end+1} = wire_into (context, path, id, port); endfor
      continue;
    endif
    found = bus_of (context, source);
    if (isempty (found)), tree = []; return; endif
    if (isempty (tree)), tree = found; first = source; continue; endif
    if (isempty (names)), width_of (context, first); names = signal_names (context, first); endif
    width_of (context, source);     % also reports a bus that contains itself
    if (! isequal (names, signal_names (context, source))), tree = []; return; endif
  endwhile
endfunction

function tree = selected_bus (context, path, id)
  % The elements that a Bus Selector selects, as a bus. Repeated names stay.
  items = ob_model_at (context.root, path).blocks(id).value.bus_outputs;
  input = selector_input (context, path, id);
  tree = struct ('names', {cellfun(@(item) last_part (item), items, 'UniformOutput', false)}, 'sources', {cell(1, numel (items))});
  for k = 1:numel (items), tree.sources{k} = find_element (context, input, items{k}, full_name (context, path, id)); endfor
endfunction

function input = selector_input (context, path, id)
  source = wire_into (context, path, id, 1);
  input = bus_of (context, source);
  if (isempty (input))
    % The single element that another Bus Selector gives as a bus has a name.
    source = pass_through (context, source, false);
    if (! isempty (source))
      block = ob_model_at (context.root, source(1:end-2)).blocks(source(end-1));
      if (strcmp (kind_of (block), 'BusSelector') && block.value.output_as_bus), input = selected_bus (context, source(1:end-2), source(end-1)); endif
    endif
  endif
  if (isempty (input))
    error ('ob_simulink:BusExpected', 'The input of Bus Selector %s is not a bus', full_name (context, path, id));
  endif
endfunction

function name = last_part (item)
  name = regexp (item, '[^.]*$', 'match', 'once');
endfunction

function [source, first] = find_element (context, tree, item, label)
  % The output port that supplies element ITEM ('a' or 'a.b') of a bus, and
  % the position of its first signal among the signals of the bus.
  first = 1;
  parts = strsplit (item, '.', 'CollapseDelimiters', false);
  for k = 1:numel (parts)
    found = [];
    if (! isempty (tree)), found = find (strcmp (tree.names, parts{k}), 1); endif
    if (isempty (found))
      names = 'no elements';
      if (! isempty (tree)), names = strjoin (tree.names, ', '); endif
      error ('ob_simulink:BusElementNotFound', 'Bus Selector %s selects ''%s'', which is not in its input bus: %s has %s', label, item, ...
             {'the bus', ['''' strjoin(parts(1:k-1), '.') '''']}{1 + (k > 1)}, names);
    endif
    for before = 1:found - 1, first += width_of (context, tree.sources{before}); endfor
    source = tree.sources{found};
    tree = bus_of (context, source);
  endfor
endfunction

function count = width_of (context, source)
  % The number of signals that an output port carries.
  count = 1;
  tree = bus_of (context, source);
  if (isempty (tree)), return; endif
  key = sprintf ('%d ', pass_through (context, source));
  if (isKey (context.widths, key))
    count = context.widths(key);
    if (count == 0)
      error ('octave_blocks:AlgebraicLoop', 'The bus of %s contains itself', full_name (context, source(1:end-2), source(end-1)));
    endif
    return;
  endif
  context.widths(key) = 0;
  count = sum (cellfun (@(part) width_of (context, part), tree.sources));
  context.widths(key) = count;
endfunction

function names = signal_names (context, source)
  % A dotted name for each signal of a bus.
  names = {};
  tree = bus_of (context, source);
  if (isempty (tree)), return; endif
  for k = 1:numel (tree.names)
    inner = signal_names (context, tree.sources{k});
    if (isempty (inner)), names{end+1} = tree.names{k};
    else names = [names strcat([tree.names{k} '.'], inner)]; endif
  endfor
endfunction

%% ---------------------------------------------------------------- names

function names = element_names (context, path, id)
  % Each element has the name of the line at its input, or a default one.
  block = ob_model_at (context.root, path).blocks(id);
  names = cell (1, ob_block_ports (block));
  wanted = block.value.bus_inputs;
  for k = 1:numel (names)
    names{k} = line_name (context, wire_into (context, path, id, k));
    if (! isempty (wanted) && ! strcmp (names{k}, wanted{k}))
      error ('ob_simulink:BusNameMismatch', 'Input %d of Bus Creator %s has the name ''%s''; its Inputs parameter requires ''%s''', ...
             k, full_name (context, path, id), names{k}, wanted{k});
    endif
    if (isempty (names{k})), names{k} = sprintf ('signal%d', k); endif
  endfor
  % A dot and a comma separate names in OutputSignals.
  names = strrep (strrep (names, '.', ':'), ',', ';');
  if (numel (unique (names)) < numel (names))
    for k = 1:numel (names), names{k} = sprintf ('%s (signal %d)', names{k}, k); endfor
  endif
endfunction

function name = line_name (context, source)
  % The name given to the line at an output port, or the one that reaches
  % it through blocks that pass a name on.
  name = '';
  for step = 1:10000
    if (isempty (source)), return; endif
    path = source(1:end-2); id = source(end-1); port = source(end);
    diagram = ob_model_at (context.root, path);
    block = diagram.blocks(id);
    if (strcmp (kind_of (block), 'BusSelector') && ! block.value.output_as_bus)
      name = last_part (block.value.bus_outputs{port});
      return;
    endif
    if (isfield (block, 'signal_names') && numel (block.signal_names) >= port && ! isempty (block.signal_names{port}))
      name = block.signal_names{port};
      if (isempty (regexp (name, '^<.*>$', 'once'))), return; endif
      name = '';
    endif
    if (strcmp (kind_of (block), 'SignalSpecification'))
      source = wire_into (context, path, id, 1);
    elseif (strcmp (block.type, 'Inport') && ! isempty (path))
      source = wire_into (context, path(1:end-1), path(end), block.value);
    elseif (strcmp (block.type, 'From'))
      target = find (strcmp ({diagram.blocks.type}, 'Goto') & cellfun (@(tag) isequal (tag, block.value), {diagram.blocks.value}), 1);
      if (isempty (target)), return; endif
      source = wire_into (context, path, target, 1);
    elseif (is_open (block))
      target = find (strcmp ({block.value.blocks.type}, 'Outport') & cellfun (@(k) isequal (k, port), {block.value.blocks.value}), 1);
      if (isempty (target)), return; endif
      source = wire_into (context, [path id], target, 1);
    else
      return;
    endif
  endfor
endfunction

%% ---------------------------------------------------------------- expansion

function diagram = expand_diagram (context, diagram, path)
  original = diagram;
  count = numel (original.blocks);
  edges = ob_edges (original);
  into = outof = cell (1, count);    % the number of signals at each port
  carriers = num2cell (1:count);     % the blocks that carry the signals of a block
  joined = cell (1, count);          % the input ports that read a bus as a vector
  for id = 1:count
    block = original.blocks(id);
    kind = kind_of (block);
    lines = edges(edges(:,3) == id,:);
    [inputs, outputs] = ob_block_ports (block);
    if (isinf (inputs)), inputs = max ([0; lines(:,4)]); endif
    into{id} = ones (1, inputs);
    outof{id} = ones (1, outputs);
    joined{id} = buses = false (1, inputs);
    bus = false;
    for line = lines'
      source = [path line(1:2)'];
      if (isempty (bus_of (context, source))), continue; endif
      bus = true;
      buses(line(4)) = true;
      into{id}(line(4)) = width_of (context, source);
    endfor
    if (any (strcmp (kind, {'BusCreator', 'BusSelector'})) || (bus && strcmp (kind, 'SignalConversion')))
      for port = 1:outputs, outof{id}(port) = width_of (context, [path id port]); endfor
      links = 1:sum (into{id});
      if (strcmp (kind, 'BusSelector')), links = selected_signals (context, path, id); endif
      diagram.blocks(id).value = connections (sum (into{id}), links);
      diagram.blocks(id).simulink.BusBlock = kind;
      diagram.blocks(id).simulink.Kind = 'SubSystem';
      changed = true;
    elseif (is_open (block))
      if (bus), check_boundary (context, path, id); endif
      for port = 1:outputs
        if (isempty (bus_of (context, [path id port]))), continue; endif
        check_boundary (context, path, id);
        outof{id}(port) = width_of (context, [path id port]);
      endfor
      diagram.blocks(id).value = expand_diagram (context, block.value, [path id]);
      changed = any ([into{id} outof{id}] > 1);
      if (changed && isempty (kind))
        diagram.blocks(id).simulink = struct ('BlockType', 'SubSystem', 'MaskType', '', 'Kind', 'SubSystem', 'Params', struct ());
      endif
    elseif (any (strcmp (block.type, {'Inport', 'From'})))
      changed = false;
      outof{id} = width_of (context, [path id 1]);
      if (outof{id} > 1), [diagram, carriers{id}] = add_carriers (diagram, id, signal_names (context, [path id 1])); endif
    elseif (any (strcmp (block.type, {'Goto', 'Outport'})) && ! (isempty (path) && strcmp (block.type, 'Outport')) ...
            || any (strcmp (kind, {'Terminator', 'StopSimulation'})))
      changed = false;
      if (into{id} > 1), [diagram, carriers{id}] = add_carriers (diagram, id, signal_names (context, wire_into (context, path, id, 1))); endif
    else
      changed = false;
      if (needs_bus (block) && ! isempty (lines))
        error ('ob_simulink:BusExpected', 'The input of Signal Conversion %s is not a bus; set ConversionOutput to Signal copy', full_name (context, path, id));
      elseif (passes_bus (block) && ! isempty (bus_of (context, [path id 1])))
        control = setdiff (1:inputs, data_ports (block));
        if (any (into{id}(control) > 1)), refuse_bus (context, path, id, kind); endif
        names = signal_names (context, [path id 1]);
        outof{id} = numel (names);
        [diagram, carriers{id}] = add_carriers (diagram, id, names);
      elseif (bus)
        if (! takes_vector (block, kind, into{id})), refuse_bus (context, path, id, kind); endif
        if (any (strcmp (kind, {'ToWorkspace', 'Outport'})))
          diagram.blocks(id).simulink.BusSignals = signal_names (context, wire_into (context, path, id, 1));
        endif
        joined{id} = buses;
        into{id}(:) = 1;
      endif
    endif
    if (changed)
      diagram.blocks(id).simulink.BusPorts = struct ('in', repelem (1:numel (into{id}), into{id}), 'out', repelem (1:numel (outof{id}), outof{id}));
    endif
  endfor
  diagram.edges = zeros (0, 4);
  vectors = zeros (0, 3);            % [block, port, vector block] of each bus that is read as a vector
  for line = edges'
    signals = width_of (context, [path line(1:2)']);
    from = [repmat(line(1), signals, 1), sum(outof{line(1)}(1:line(2)-1)) + (1:signals)'];
    if (numel (carriers{line(1)}) > 1), from = [carriers{line(1)}(:), repmat(line(2), signals, 1)]; endif
    copies = numel (carriers{line(3)});
    if (joined{line(3)}(line(4)) && signals > 1)
      row = find (vectors(:,1) == line(1) & vectors(:,2) == line(2), 1);
      if (isempty (row))
        [diagram, vector] = join_signals (diagram, line(1), from);
        row = rows (vectors) + 1;
        vectors(row,:) = [line(1:2)' vector];
      endif
      from = [vectors(row,3) 1];
      signals = 1;
    elseif (signals == 1 && copies > 1)
      % One control input for the copies of a block that passes a bus on.
      [diagram, scalar] = check_scalar (diagram, line(3), from);
      from = repmat ([scalar 1], copies, 1);
    endif
    to = [repmat(line(3), signals, 1), sum(into{line(3)}(1:line(4)-1)) + (1:signals)'];
    if (copies > 1), to = [carriers{line(3)}(:), repmat(line(4), copies, 1)]; endif
    diagram.edges = [diagram.edges; from to];
  endfor
  if (! isempty (path)), diagram = number_ports (diagram, original, into, outof, carriers); endif
endfunction

function links = selected_signals (context, path, id)
  % The signals of the input bus that the outputs of a Bus Selector carry.
  block = ob_model_at (context.root, path).blocks(id);
  input = selector_input (context, path, id);
  links = [];
  for item = block.value.bus_outputs
    [source, first] = find_element (context, input, item{1}, full_name (context, path, id));
    links = [links, first - 1 + (1:width_of (context, source))];
  endfor
endfunction

function body = connections (inputs, links)
  % A virtual subsystem whose output K is input LINKS(K).
  body = ob_builder_block ();
  for k = 1:inputs
    body = ob_builder_block (body, 'Inport', k, sprintf ('u%d', k), .1, 1 - k / (inputs + 1));
  endfor
  for k = 1:numel (links)
    body = ob_builder_block (body, 'Outport', k, sprintf ('y%d', k), .9, 1 - k / (numel (links) + 1), links(k));
  endfor
endfunction

function [diagram, ids] = add_carriers (diagram, id, names)
  % Hidden copies of port, Goto, From or sink block ID for the other signals.
  ids = id;
  for k = 2:numel (names)
    last = numel (diagram.blocks) + 1;
    diagram.blocks(last) = diagram.blocks(id);
    diagram.blocks(last).name = sprintf ('%s %s', shown_name (diagram.blocks(id)), names{k});
    if (ischar (diagram.blocks(id).value)), diagram.blocks(last).value = sprintf ('%s signal %d', diagram.blocks(id).value, k); endif
    if (isempty (kind_of (diagram.blocks(id))))
      diagram.blocks(last).simulink = struct ('BlockType', 'Hidden', 'MaskType', '', 'Kind', 'Hidden', 'Params', struct ());
    endif
    diagram.blocks(last).simulink.Hidden = true;
    diagram.blocks(last).simulink.CarrierOf = id;
    if (isfield (diagram, 'sample_times') && ! isempty (diagram.sample_times)), diagram.sample_times(last,:) = diagram.sample_times(id,:); endif
    ids(k) = last;
  endfor
endfunction

function [diagram, id] = join_signals (diagram, source, signals)
  % A hidden block that makes one vector of SIGNALS, [block port] rows.
  count = rows (signals);
  body = ob_mux (count);
  body.signal_spec = struct ('kind', 'concatenate', 'dimension', 0, 'bus', true);
  meta = struct ('BlockType', 'Concatenate', 'MaskType', '', 'Kind', 'VectorConcatenate', ...
                 'Params', struct ('NumInputs', sprintf ('%d', count), 'Mode', 'Vector', 'ConcatenateDimension', '1', 'Widths', '[]'), ...
                 'SignalHelper', true);
  [diagram, id] = add_helper (diagram, source, body, 'as a vector', meta);
  diagram.edges = [diagram.edges; signals, repmat(id, count, 1), (1:count)'];
endfunction

function [diagram, id] = check_scalar (diagram, target, signal)
  % A hidden connection that allows a scalar only.
  body = connections (1, 1);
  body.port_shapes = {[1 1]};
  meta = struct ('BlockType', 'Hidden', 'MaskType', '', 'Kind', 'Hidden', 'Params', struct (), 'SignalHelper', true);
  [diagram, id] = add_helper (diagram, target, body, 'control', meta);
  diagram.edges = [diagram.edges; signal id 1];
endfunction

function [diagram, id] = add_helper (diagram, near, body, label, meta)
  % remove_signal_helpers in ob_simulink.m takes this block out again.
  id = numel (diagram.blocks) + 1;
  diagram.blocks(id).type = 'Subsystem';
  diagram.blocks(id).value = body;
  diagram.blocks(id).name = sprintf ('%s %s', shown_name (diagram.blocks(near)), label);
  diagram.blocks(id).x = diagram.blocks(near).x;
  diagram.blocks(id).y = diagram.blocks(near).y;
  diagram.blocks(id).simulink = meta;
  if (isfield (diagram, 'sample_times') && ! isempty (diagram.sample_times)), diagram.sample_times(id,:) = 0; endif
endfunction

function yes = takes_vector (block, kind, signals)
  % Whether block KIND reads a bus as a vector. SIGNALS has the number of
  % signals at each input.
  wide = signals > 1;
  switch (kind)
    case {'', 'If', 'SwitchCase', 'HitCross', 'CombinatorialLogic', 'UnitDelayEnabled', 'UnitDelayResettable', 'PWM', ...
          'ForIterator', 'WhileIterator'}
      yes = false;
    case {'StateSpace', 'TransferFcn', 'ZeroPole', 'DiscreteStateSpace', 'DiscreteZeroPole', 'CoulombViscousFriction', 'TappedDelay'}
      yes = ! any (wide);            % scalar input only
    case 'IndexVector', yes = ! wide(1);
    case {'DeadZoneDynamic', 'SaturationDynamic'}, yes = sum (wide) < 2;
    case {'Delay', 'RateTransition'}, yes = numel (signals) == 1;
    case 'SignalSpecification', yes = false;
    otherwise, yes = true;
  endswitch
endfunction

function diagram = number_ports (diagram, original, into, outof, carriers)
  % Number the ports of a subsystem by signal, in the order of its old ports.
  for kind = {'Inport', 'Outport'}
    ids = find (strcmp ({original.blocks.type}, kind{1}));
    signals = cellfun (@numel, carriers(ids));
    if (all (signals == 1)), continue; endif
    [~, order] = sort ([original.blocks(ids).value]);
    signals = signals(order);
    first = cumsum ([0 signals]);
    for k = 1:numel (ids)
      numbers = first(k) + (1:signals(k));
      [diagram.blocks(carriers{ids(order(k))}).value] = num2cell (numbers){:};
    endfor
    repeated = repelem (1:numel (ids), signals);
    if (strcmp (kind{1}, 'Inport') && isfield (diagram, 'port_shapes'))
      shapes = cell (1, numel (ids));
      shapes(1:numel (diagram.port_shapes)) = diagram.port_shapes;
      diagram.port_shapes = shapes(repeated);
    elseif (strcmp (kind{1}, 'Outport') && isfield (diagram, 'execution'))
      for field = {'initial_outputs', 'outputs'}
        if (isfield (diagram.execution, field{1}) && iscell (diagram.execution.(field{1})) && numel (diagram.execution.(field{1})) == numel (ids))
          diagram.execution.(field{1}) = diagram.execution.(field{1})(repeated);
        endif
      endfor
    endif
  endfor
endfunction

function check_boundary (context, path, id)
  % The ports of a For Each subsystem take signals apart.
  block = ob_model_at (context.root, path).blocks(id);
  for inner = block.value.blocks
    if (strcmp (kind_of (inner), 'ForEach'))
      error ('ob_simulink:UnsupportedFeature', 'A bus cannot enter or leave the For Each subsystem %s; select its elements first', ...
             full_name (context, path, id));
    endif
  endfor
endfunction

function refuse_bus (context, path, id, kind)
  if (isempty (kind)), kind = ob_model_at (context.root, path).blocks(id).type; endif
  error ('ob_simulink:BusInput', 'A bus enters %s, but a %s block with these settings cannot use one; add a Bus Selector before it', ...
         full_name (context, path, id), kind);
endfunction
