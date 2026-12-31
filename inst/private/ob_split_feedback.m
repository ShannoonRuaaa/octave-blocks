function model = ob_split_feedback (model, fixed_step)
  % MODEL = OB_SPLIT_FEEDBACK (MODEL, FIXED_STEP) makes feedback executable
  % when it leaves an enabled subsystem through an output that depends on
  % the fed-back input only through states.
  %
  % The runtimes and exporters execute a conditional body as one unit, after
  % all its inputs. Such a loop therefore has no valid order, although every
  % signal in it is well defined. The original subsystem is kept unchanged.
  % Beside it this adds, under the same control and clock:
  %   - one unit per output in the loop: the blocks from which the output is
  %     computed, with every state replaced by an input;
  %   - the states themselves, as ordinary blocks in the parent diagram;
  %   - one update unit, which computes the next value of each state.
  % The loop then passes only through the states in the parent diagram.
  %
  % The model is returned unchanged, so that ob_execution_order reports the
  % loop, if any loop remains, or if a body holds something whose timing
  % this rewrite does not reproduce. OB_JOIN_FEEDBACK is the inverse.
  units = loop_units (model);
  if (isempty (units)), return; endif
  candidate = model;
  for k = 1:numel (units)
    levels = units{k}.path(1:end-1);
    parent = ob_model_at (candidate, levels);
    [parent, done] = split_unit (parent, units{k}, fixed_step);
    if (! done), return; endif
    candidate = ob_set_model_at (candidate, levels, parent);
  endfor
  if (isempty (loop_units (candidate))), model = candidate; endif
endfunction

function units = loop_units (model)
  % Conditional subsystems inside direct dependency cycles, with the output
  % and input ports through which the cycles pass.
  units = {};
  if (! has_unit (model)), return; endif
  try
    [flat, ~, paths] = ob_compile_model (model, true);
  catch
    return;                       % An invalid model is reported when it runs.
  end_try_catch
  [links, looped] = ob_feedback_links (flat);
  for id = unique (links(:,3))'
    ports = links(links(:,3) == id,4);
    proxies = flat.edges(flat.edges(:,1) == id,3)';
    units{end+1} = struct ('path', paths{id}(1:end-1), 'inputs', unique (ports)', ...
                           'outputs', [flat.blocks(intersect (proxies, looped)).value]);
  endfor
endfunction

function yes = has_unit (model)
  yes = false;
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    mode = ob_execution_mode (model.blocks(id).value);
    yes = yes || ! strcmp (mode, 'virtual') || has_unit (model.blocks(id).value);
  endfor
endfunction

function [parent, done] = split_unit (parent, unit, fixed_step)
  done = false;
  id = unit.path(end);
  if (! isfield (parent.blocks, 'simulink') || ! isstruct (parent.blocks(id).simulink) || isempty (parent.blocks(id).simulink)), return; endif
  body = parent.blocks(id).value;
  options = ob_execution_options (body);
  count = sum (strcmp ({body.blocks.type}, 'Inport'));
  if (! strcmp (options.mode, 'enabled') || any (unit.inputs > count)), return; endif
  clocks = ob_sample_times (parent);
  context = struct ('rate', clocks(id,:), 'reset', strcmp (options.states, 'reset'), ...
                    'offsets', fixed_step && strcmp (options.control, 'sampled'), ...
                    'fixed_step', fixed_step, 'staged', clocks(id,1) == 0 && ob_has_continuous (body));
  try
    source = body_graph (body, context);
    states = [];
    readers = cell (1, numel (unit.outputs));
    for k = 1:numel (unit.outputs)
      readers{k} = read_output (source, context, unit.outputs(k));
      states = [states readers{k}.states];
    endfor
    if (is_action (parent.blocks(id)) ...
        && (any (isnan (parent.blocks(id).simulink.ActionRate)) || feeds_through (source, context, unit.inputs)))
      return;
    endif
    if (all (cellfun (@(reader) any (ismember (reader.inputs, unit.inputs)), readers)))
      done = true;                % Another unit must open the loop.
      return;
    endif
    if (isempty (states)), return; endif
    [update, states, held, initial] = update_unit (source, context, unique (states));
  catch err
    if (! strcmp (err.identifier, 'ob_split_feedback:Unsupported')), rethrow (err); endif
    return;
  end_try_catch
  % The mark finds the subsystem again on loading, also after a new name.
  parent.blocks(id).simulink.FeedbackUnit = id;
  first = numel (parent.blocks) + 1;
  edges = ob_edges (parent);
  controls = edges(edges(:,3) == id & edges(:,4) > count,:);
  inputs = edges(edges(:,3) == id,:);
  writer = first + numel (states);        % the update unit
  for k = 1:numel (states)
    [type, value, rate] = parent_state (source, context, states(k));
    [parent, clocks] = append (parent, clocks, type, value, sprintf ('Feedback state %d', k), rate);
    edges(end+1,:) = [writer k first+k-1 1];
  endfor
  execution = options;
  execution.outputs = held; execution.initial_outputs = initial;
  [parent, clocks, edges] = append_unit (parent, clocks, edges, update, execution, 'Feedback update', context, states, first, inputs, controls);
  policies = options.outputs;
  if (ischar (policies)), policies = repmat ({policies}, 1, numel (options.initial_outputs)); endif
  for k = 1:numel (unit.outputs)
    port = unit.outputs(k);
    execution = options;
    execution.outputs = policies{port}; execution.initial_outputs = options.initial_outputs(port);
    [parent, clocks, edges] = append_unit (parent, clocks, edges, readers{k}, execution, sprintf ('Feedback output %d', port), ...
                                           context, states, first, inputs, controls);
    % Consumers read the copy.
    copied = numel (parent.blocks);
    parent.blocks(copied).simulink.FeedbackOf = id;
    parent.blocks(copied).simulink.FeedbackPort = port;
    moved = edges(:,1) == id & edges(:,2) == port;
    edges(moved,1) = copied; edges(moved,2) = 1;
  endfor
  parent.edges = edges;
  parent.sample_times = clocks;
  done = true;
endfunction

function yes = is_action (block)
  yes = isfield (block, 'simulink') && isstruct (block.simulink) ...
        && isfield (block.simulink, 'ActionRate') && ! isfield (block.simulink, 'AtomicUnit');
endfunction

function yes = feeds_through (source, context, ports)
  % An action subsystem in a loop may have no direct path at all from its
  % fed-back inputs, also not to an output outside the loop.
  yes = false;
  for id = find (source.root & strcmp (source.types, 'Outport'))
    unit = read_output (source, context, source.flat.blocks(id).value);
    yes = yes || any (ismember (unit.inputs, ports));
  endfor
endfunction

function source = body_graph (body, context)
  % The flat body. Virtual subsystems hold no timing of their own.
  model = body;
  count = sum (strcmp ({body.blocks.type}, 'Inport'));
  model.inputs = repmat ({ob_input_signal(0, 0)}, 1, count);
  [flat, ~, paths] = ob_compile_model (model, true);
  source = struct ('flat', flat, 'paths', {paths}, 'types', {{flat.blocks.type}}, ...
                   'root', cellfun (@isscalar, paths), 'body', body, 'edges', ob_edges (flat));
  if (! isempty (flat.major_holds)), unsupported (); endif
  % Clocks inside a unit are observed only at the hits of the unit.
  rates = flat.sample_times;
  explicit = rates(rates(:,1) > 0,:);
  outer = context.rate;
  if (outer(1) > 0)
    ratio = explicit(:,1) / outer(1);
    if (any (abs (ratio - round (ratio)) > 1e-9 * ratio) || any (explicit(:,2) != outer(2))), unsupported (); endif
  elseif (! context.fixed_step && ! isempty (explicit) ...
          && any (ismember (source.types, {'Unit Delay', 'Discrete Integrator'}) & rates(:,1)' == 0))
    unsupported ();               % Inner clocks would also clock these states.
  endif
endfunction

function rate = state_rate (source, context, id)
  rate = source.flat.sample_times(id,:);
  if (rate(1) == 0 && ! strcmp (source.types{id}, 'Integrator')), rate = context.rate; endif
endfunction

function [type, value, rate] = parent_state (source, context, id)
  type = source.types{id};
  value = source.flat.blocks(id).value;
  rate = state_rate (source, context, id);
  if (context.reset && strcmp (type, 'Discrete Integrator') && rate(1) > 0), type = 'Unit Delay'; endif
endfunction

function unit = new_unit ()
  unit = struct ('body', struct ('blocks', struct ('type', {}, 'value', {}, 'name', {}, 'x', {}, 'y', {}, 'simulink', {}), ...
                                 'edges', zeros (0, 4), 'sample_times', zeros (0, 2)), ...
                 'done', containers.Map ('KeyType', 'double', 'ValueType', 'double'), ...
                 'first', containers.Map ('KeyType', 'char', 'ValueType', 'double'), ...
                 'feeds', zeros (0, 3), 'inputs', [], 'states', []);
endfunction

function [unit, id] = add (unit, type, value, name, sources = [], rate = [0 0], meta = [])
  id = numel (unit.body.blocks) + 1;
  unit.body.blocks(id).type = type;
  unit.body.blocks(id).value = value;
  unit.body.blocks(id).name = name;
  unit.body.blocks(id).x = .1;
  unit.body.blocks(id).y = .1;
  unit.body.blocks(id).simulink = meta;
  unit.body.sample_times(id,:) = rate;
  for k = 1:numel (sources), unit.body.edges(end+1,:) = [sources(k) 1 id k]; endfor
endfunction

function [unit, id] = input_port (unit, kind, number, name)
  port = rows (unit.feeds) + 1;
  [unit, id] = add (unit, 'Inport', port, name);
  unit.feeds(port,:) = [kind number id];
endfunction

function unit = read_output (source, context, port)
  id = find (source.root & strcmp (source.types, 'Outport') & cellfun (@(v) isequal (v, port), {source.flat.blocks.value}));
  [unit, value] = copy (new_unit (), source, context, id);
  [unit, ~] = add (unit, 'Outport', 1, 'Output', value);
endfunction

function [unit, all_states, held, initial] = update_unit (source, context, states)
  % The next value of every state that the outputs, or these values, read.
  unit = new_unit ();
  all_states = []; values = []; held = initial = {};
  while (true)
    pending = setdiff ([states unit.states], all_states);
    if (isempty (pending)), break; endif
    id = pending(1);
    all_states(end+1) = id;
    from = source.edges(source.edges(:,3) == id,1);
    [unit, value] = copy (unit, source, context, from);
    start = source.flat.blocks(id).value;
    rate = state_rate (source, context, id);
    policy = 'held';
    if (strcmp (source.types{id}, 'Integrator') || (strcmp (source.types{id}, 'Discrete Integrator') && ! (context.reset && rate(1) > 0)))
      % An inactive body does not integrate.
      policy = 'reset'; start = 0;
    else
      if (strcmp (source.types{id}, 'Discrete Integrator'))
        [unit, now] = copy (unit, source, context, id);
        [unit, step] = add (unit, 'Gain', rate(1), 'Period', value);
        [unit, value] = add (unit, 'Sum', [], 'Next', [now step]);
      endif
      if (! isequal (rate, context.rate)), [unit, value] = add (unit, 'Rate Transition', start, 'Sampled', value, rate); endif
    endif
    values(end+1) = value; held{end+1} = policy; initial{end+1} = start;
  endwhile
  for k = 1:numel (values), unit = add (unit, 'Outport', k, sprintf ('Next %d', k), values(k)); endfor
endfunction

function [unit, id] = copy (unit, source, context, node)
  % Copy the blocks that NODE depends on directly; states become inputs.
  if (isKey (unit.done, node))
    id = unit.done(node);
    if (id == 0), unsupported (); endif    % An algebraic loop in the body.
    return;
  endif
  unit.done(node) = 0;
  block = source.flat.blocks(node);
  from = sortrows (source.edges(source.edges(:,3) == node,:), 4)(:,1)';
  switch (block.type)
    case 'External Input'
      [unit, id] = input_port (unit, 1, block.value, sprintf ('In%d', block.value));
      unit.inputs(end+1) = block.value;
    case {'Inport', 'Outport', 'Scope'}
      [unit, id] = copy (unit, source, context, from);
    case {'Unit Delay', 'Discrete Integrator', 'Integrator'}
      [unit, id] = read_state (unit, source, context, node);
    case {'Constant', 'Time', 'Step', 'Gain', 'Sum', 'Product', 'Function', 'Saturation', 'Dead Zone', 'Switch', 'Rate Transition'}
      sources = zeros (1, numel (from));
      for k = 1:numel (from), [unit, sources(k)] = copy (unit, source, context, from(k)); endfor
      path = source.paths{node};
      original = ob_model_at (source.body, path(1:end-1)).blocks(path(end));
      meta = [];
      if (isfield (original, 'simulink')), meta = original.simulink; endif
      [unit, id] = add (unit, block.type, block.value, block.name, sources, source.flat.sample_times(node,:), meta);
    otherwise
      unsupported ();
  endswitch
  unit.done(node) = id;
endfunction

function [unit, id] = read_state (unit, source, context, node)
  start = source.flat.blocks(node).value;
  rate = state_rate (source, context, node);
  unit.states(end+1) = node;
  [unit, id] = input_port (unit, 2, node, sprintf ('State %d', node));
  if (strcmp (source.types{node}, 'Integrator'))
    if (context.rate(1) > 0), unsupported (); endif
    if (! context.reset), return; endif
    [unit, id] = offset_state (unit, context, start, id);
    return;
  endif
  if (context.reset && rate(1) == 0 && strcmp (source.types{node}, 'Discrete Integrator'))
    [unit, id] = offset_state (unit, context, start, id);
    return;
  endif
  if (! isequal (rate, context.rate))
    % A slower state changes only at its own hits, also after a pause.
    [unit, id] = add (unit, 'Rate Transition', start, 'Sampled', id, rate);
  endif
  if (context.reset)
    [unit, flag] = first_hit (unit, rate);
    [unit, constant] = add (unit, 'Constant', start, 'Initial');
    if (isscalar (start))
      [unit, zero] = add (unit, 'Gain', 0, 'Shape', id);
      [unit, constant] = add (unit, 'Sum', [], 'Initial', [constant zero]);
    endif
    [unit, id] = add (unit, 'Switch', .5, 'State', [constant flag id]);
  endif
endfunction

function [unit, id] = offset_state (unit, context, start, id)
  % The parent state is not reset. Subtract its value at the first hit
  % after each enable, which Rate Transition holds between solver stages.
  if (! context.offsets), unsupported (); endif
  [unit, seen] = add (unit, 'Rate Transition', start, 'Major', id);
  [unit, flag] = first_hit (unit, [0 0]);
  base = numel (unit.body.blocks) + 1;
  unit = add (unit, 'Switch', .5, 'Base');
  [unit, kept] = add (unit, 'Unit Delay', start, 'Kept', base);
  unit.body.edges = [unit.body.edges; seen 1 base 1; flag 1 base 2; kept 1 base 3];
  [unit, minus] = add (unit, 'Gain', -1, 'Minus', base);
  [unit, moved] = add (unit, 'Sum', [], 'Change', [id minus]);
  [unit, constant] = add (unit, 'Constant', start, 'Initial');
  [unit, id] = add (unit, 'Sum', [], 'State', [constant moved]);
endfunction

function [unit, id] = first_hit (unit, rate)
  % One at the first hit after an enable that resets states, then zero.
  key = sprintf ('%.17g ', rate);
  if (isKey (unit.first, key)), id = unit.first(key); return; endif
  [unit, zero] = add (unit, 'Constant', 0, 'Zero');
  [unit, id] = add (unit, 'Unit Delay', 1, 'First', zero, rate);
  unit.first(key) = id;
endfunction

function [parent, clocks, edges] = append_unit (parent, clocks, edges, unit, execution, name, context, states, first, inputs, controls)
  body = unit.body;
  if (context.rate(1) > 0)
    % An equal clock inside would evaluate the unit between its own hits.
    body.sample_times(all (body.sample_times == context.rate, 2),:) = 0;
  endif
  if (context.staged && ! ob_has_continuous (body))
    % Solver stages evaluate only bodies with a continuous state.
    [unit, zero] = add (unit, 'Constant', 0, 'Solver stages input');
    unit = add (unit, 'Integrator', 0, 'Solver stages', zero);
    body = unit.body;             % Only bodies without a clock have stages.
  endif
  if (all (cellfun ('isempty', {body.blocks.simulink}))), body.blocks = rmfield (body.blocks, 'simulink'); endif
  body.execution = execution;
  [parent, clocks] = append (parent, clocks, 'Subsystem', body, name, context.rate);
  id = numel (parent.blocks);
  for port = 1:rows (unit.feeds)
    if (unit.feeds(port,1) == 2)
      edges(end+1,:) = [first + find(states == unit.feeds(port,2)) - 1, 1, id, port];
    else
      wire = inputs(inputs(:,4) == unit.feeds(port,2),:);
      edges(end+1,:) = [wire(1,1:2) id port];
    endif
  endfor
  for k = 1:rows (controls), edges(end+1,:) = [controls(k,1:2), id, rows(unit.feeds)+k]; endfor
endfunction

function [parent, clocks] = append (parent, clocks, type, value, name, rate)
  id = numel (parent.blocks) + 1;
  parent.blocks(id).type = type;
  parent.blocks(id).value = value;
  parent.blocks(id).name = name;
  parent.blocks(id).x = 0;
  parent.blocks(id).y = 0;
  parent.blocks(id).simulink = struct ('BlockType', 'Hidden', 'MaskType', '', 'Kind', 'Hidden', 'Params', struct (), ...
                                       'FeedbackOf', [], 'FeedbackPort', 0);
  clocks(id,:) = rate;
endfunction

function unsupported ()
  error ('ob_split_feedback:Unsupported', 'ob_split_feedback: unsupported body');
endfunction
