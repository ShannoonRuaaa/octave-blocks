function body = ob_unroll_iterator (template, delay)
  % BODY = ob_unroll_iterator (TEMPLATE, DELAY)
  % One copy of the body of a For Iterator or While Iterator subsystem per
  % iteration. All iterations run at one instant, so a Unit Delay hands its
  % value to the next copy; only the value after the last iteration needs a
  % state between two executions of the subsystem. DELAY is the realized
  % Unit Delay block that holds it.
  %
  % The iterator block carries IteratorSpec: count, first (iteration number
  % of the first copy), while (a condition ends the loop), always (the first
  % iteration runs whenever the subsystem does), reset (ResetStates) and name.
  % The caller runs BODY only when the first iteration runs.
  [body, states] = unroll (template, true);
  inputs = sum (strcmp ({template.blocks.type}, 'Inport'));
  outputs = sum (strcmp ({template.blocks.type}, 'Outport'));
  types = {body.blocks.type};
  ports = find (strcmp (types, 'Inport'));
  numbers = [body.blocks(ports).value];    % before states replace the ports
  for k = 1:numel (states)
    source = ports(numbers == inputs + k);
    target = find (strcmp (types, 'Outport') & cellfun (@(v) isequal (v, outputs + k), {body.blocks.value}));
    state = delay;
    state.value = states(k).value;
    state.name = states(k).name;
    state.x = body.blocks(source).x;
    state.y = body.blocks(source).y;
    body.blocks(source).type = state.type;
    body.blocks(source).value = state.value;
    body.blocks(source).name = state.name;
    body.blocks(source).simulink = state.simulink;
    body.edges(body.edges(:,3) == target,3) = source;
  endfor
  % The state outputs are the last blocks of the body.
  body.blocks = body.blocks(1:end-numel (states));
  body.repeated.template = template;
endfunction

function [body, exposed] = unroll (template, root)
  % The loop as a function of its inputs and of the states at its start.
  % EXPOSED lists the states that outlive one execution; state K is Inport
  % P+K and Outport Q+K, where P and Q count the ports of the template.
  control = find (cellfun (@(meta) isstruct (meta) && isfield (meta, 'IteratorSpec'), {template.blocks.simulink}), 1);
  spec = template.blocks(control).simulink.IteratorSpec;
  edges = ob_edges (template);
  condition = edges(edges(:,3) == control & edges(:,4) == 1,1:2);
  start = [];
  if (spec.while && ! spec.always)
    % The IC input is a port of the subsystem.
    start = template.blocks(edges(edges(:,3) == control & edges(:,4) == 2,1)).value;
  endif
  template.edges = edges(edges(:,3) != control,:);
  [copy, states] = lift (template);
  inputs = sum (strcmp ({template.blocks.type}, 'Inport'));
  outputs = sum (strcmp ({template.blocks.type}, 'Outport'));
  count = max (1, spec.count);
  if (spec.while && count > 1)
    % The condition is the last output of each copy.
    copy = add_port (copy, 'Outport', outputs + numel (states) + 1, 'Continue', condition);
  endif
  copy.blocks(control).type = 'Constant';
  copy.blocks(control).simulink = [];
  copy = wire_tags (copy);
  % A nested loop that may not run at all holds its outputs itself.
  held = ! root && ! spec.always;
  fresh = reshape (spec.reset & ! [states.kept], 1, []);
  exposed = states(! fresh);
  if (held)
    for k = 1:outputs
      port = template.blocks(outport (template, k));
      exposed(end+1) = struct ('value', initial_output (port), 'name', port.name, 'kept', true);
    endfor
  endif
  if (! isempty (exposed)), [exposed.kept] = deal (true); endif

  B = @put;
  body = B ();
  names = cell (1, inputs);
  for id = find (strcmp ({template.blocks.type}, 'Inport')), names{template.blocks(id).value} = template.blocks(id).name; endfor
  source = zeros (inputs, 2);
  for k = 1:inputs
    [body, id] = B (body, 'Inport', k, names{k}, .05, k / (inputs + 1));
    source(k,:) = [id 1];
  endfor
  begin = zeros (numel (exposed), 2);
  for k = 1:numel (exposed)
    [body, id] = B (body, 'Inport', inputs + k, exposed(k).name, .05, .5);
    begin(k,:) = [id 1];
  endfor
  current = zeros (numel (states), 2);
  current(! fresh,:) = begin(1:sum (! fresh),:);
  for k = find (fresh)
    % This constant takes the width of the state.
    [body, id] = B (body, 'Constant', states(k).value, states(k).name, .1, .5);
    body.blocks(id).simulink = struct ('BlockType', 'Hidden', 'MaskType', '', 'Kind', 'Hidden', 'Params', struct ());
    current(k,:) = [id 1];
    starts(k) = id;
  endfor
  before = begin(sum (! fresh)+1:end,:);    % held outputs
  running = [];
  if (held)
    if (isempty (start) || spec.count == 0), [body, running] = B (body, 'Constant', double (spec.count > 0), 'Runs', .1, .1);
    else [body, running] = magnitude (body, source(start,:), spec.name); endif
  endif
  results = zeros (outputs, 2);
  for n = 1:count
    y = n / (count + 1);
    if (n > 1), former = signals; endif
    if (n == 2), [copy, control] = flatten (copy, control); endif
    copy.blocks(control).value = spec.first + n - 1;
    % The first copy keeps every block, so that a query finds it.
    shown = numel (template.blocks) * (n == 1);
    if (n == 1), body.repeated = struct ('offset', numel (body.blocks)); endif
    [body, signals] = inline (body, copy, [source; current], shown);
    if (n > 1 && spec.while)
      previous = running;
      [body, running] = magnitude (body, former(end,:), spec.name);
      if (! isempty (previous))
        % An iteration needs all conditions before it.
        [body, never] = B (body, 'Constant', 0, 'Ended', .4, y);
        [body, running] = choose (body, [running 1], previous, [never 1], 'Continue', y);
      endif
    endif
    old = {before, current};
    if (n > 1), old{1} = results; endif
    for k = 1:outputs
      results(k,:) = signals(k,:);
      if (! isempty (running)), [body, chosen] = choose (body, signals(k,:), running, old{1}(k,:), 'Output', y); results(k,:) = [chosen 1]; endif
    endfor
    for k = 1:numel (states)
      current(k,:) = signals(outputs+k,:);
      if (! isempty (running)), [body, chosen] = choose (body, signals(outputs+k,:), running, old{2}(k,:), 'State', y); current(k,:) = [chosen 1]; endif
    endfor
    if (n == 1)
      for k = find (fresh)
        [body, id] = B (body, 'Gain', 1, 'Next state', .7, y);
        body.edges(end+1,:) = [signals(outputs+k,:) id 1];
        body.blocks(starts(k)).simulink.StartOf = id;
        if (isequal (current(k,:), signals(outputs+k,:))), current(k,:) = [id 1]; endif
      endfor
    endif
  endfor
  for k = 1:outputs
    port = template.blocks(outport (template, k));
    [body, id] = B (body, 'Outport', k, port.name, .95, k / (outputs + 1));
    body.edges(end+1,:) = [results(k,:) id 1];
  endfor
  after = [current(! fresh,:); results(held(ones (1, outputs)),:)];
  for k = 1:numel (exposed)
    [body, id] = B (body, 'Outport', outputs + k, exposed(k).name, .95, .5);
    body.edges(end+1,:) = [after(k,:) id 1];
  endfor
endfunction

function model = wire_tags (model)
  % Goto and From blocks become wires: copies in one diagram cannot share
  % their tags.
  types = {model.blocks.type};
  for id = find (strcmp (types, 'From'))
    for tag = find (strcmp (types, 'Goto'))
      if (! isequal (model.blocks(tag).value, model.blocks(id).value)), continue; endif
      model.edges(end+1,:) = [tag 1 id 1];
      model.blocks(id).type = 'Gain'; model.blocks(id).value = 1; model.blocks(id).simulink = [];
      break;
    endfor
  endfor
  for id = find (strcmp (types, 'Goto')), model.blocks(id).type = 'Gain'; model.blocks(id).value = 1; model.blocks(id).simulink = []; endfor
endfunction

function [model, tracked] = flatten (model, tracked = [])
  % Replace virtual subsystems and library blocks by their contents: every
  % nested diagram is validated separately, which is slow in many copies.
  % TRACKED is a block number that is updated.
  gone = false (1, numel (model.blocks));
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    child = model.blocks(id).value;
    if (isfield (model.blocks(id).simulink, 'RouteSpec') ...
        || ! all (ismember (fieldnames (child), {'blocks', 'edges', 'execution', 'sample_times', 'repeated'})) ...
        || (isfield (child, 'sample_times') && any (child.sample_times(:))))
      continue;    % has no final widths yet
    endif
    into = model.edges(:,3) == id;
    count = sum (strcmp ({child.blocks.type}, 'Inport'));
    wires = sortrows (model.edges(into,:), 4);
    if (! isequal (wires(:,4), (1:count)')), continue; endif
    child.edges = ob_edges (child);
    if (! isfield (child.blocks, 'simulink')), child.blocks(1).simulink = []; endif
    meta = model.blocks(id).simulink;
    if (isstruct (meta) && ! strcmp (meta.BlockType, 'SubSystem'))
      % The functions of a library block still follow the clocks of their inputs.
      for k = find (strcmp ({child.blocks.type}, 'Function') & cellfun (@isempty, {child.blocks.simulink}))
        child.blocks(k).simulink = struct ('BlockType', 'Hidden', 'MaskType', '', 'Kind', 'Hidden', 'Params', struct ());
      endfor
    endif
    model.edges = model.edges(! into,:);
    [model, signals] = inline (model, flatten (wire_tags (child)), wires(:,1:2), 0);
    for k = 1:rows (signals)
      from = model.edges(:,1) == id & model.edges(:,2) == k;
      model.edges(from,1:2) = repmat (signals(k,:), sum (from), 1);
    endfor
    gone(id) = true;
  endfor
  if (! any (gone)), return; endif
  gone(end+1:numel (model.blocks)) = false;
  number = cumsum (! gone);
  model.blocks = model.blocks(! gone);
  model.edges(:,1) = number(model.edges(:,1));
  model.edges(:,3) = number(model.edges(:,3));
  if (isfield (model, 'sample_times')), model = rmfield (model, 'sample_times'); endif
  tracked = number(tracked);
endfunction

function [body, signals] = inline (body, copy, wires, shown)
  % Add the blocks of COPY to BODY. WIRES gives the sources of its Inports
  % and SIGNALS those of its Outports. The ports among the first SHOWN
  % blocks stay as unit gains; the others become wires.
  types = {copy.blocks.type};
  into = strcmp (types, 'Inport');
  out = strcmp (types, 'Outport');
  drop = into | out;
  drop(1:shown) = false;
  number = numel (body.blocks) + cumsum (! drop);
  edges = copy.edges;
  source = [number(edges(:,1))(:) edges(:,2)];
  for id = find (into)
    if (drop(id)), source(edges(:,1) == id,:) = repmat (wires(copy.blocks(id).value,:), sum (edges(:,1) == id), 1);
    else body.edges(end+1,:) = [wires(copy.blocks(id).value,:) number(id) 1]; endif
  endfor
  signals = zeros (sum (out), 2);
  for id = find (out)
    signals(copy.blocks(id).value,:) = source(edges(:,3) == id,:);
    if (! drop(id)), signals(copy.blocks(id).value,:) = [number(id) 1]; endif
  endfor
  keep = ! drop(edges(:,3));
  body.edges = [body.edges; source(keep,:) number(edges(keep,3))(:) edges(keep,4)];
  for id = find (drop | into | out), copy.blocks(id).type = 'Gain'; copy.blocks(id).value = 1; copy.blocks(id).simulink = []; endfor
  for id = find (! drop)
    block = copy.blocks(id);
    body.blocks(end+1) = struct ('type', block.type, 'value', {block.value}, 'name', block.name, ...
                                 'x', block.x, 'y', block.y, 'simulink', {block.simulink});
  endfor
endfunction

function [model, states] = lift (model)
  % Turn the states of a diagram into extra inputs (their values) and
  % outputs (their next values). Block numbers stay the same.
  states = struct ('value', {}, 'name', {}, 'kept', {});
  inputs = sum (strcmp ({model.blocks.type}, 'Inport'));
  outputs = sum (strcmp ({model.blocks.type}, 'Outport'));
  if (! isfield (model.blocks, 'simulink')), model.blocks(1).simulink = []; endif
  model.edges = ob_edges (model);
  controls = zeros (0, 3);    % [output block of a branch, its control]
  merges = zeros (1, 0);
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    switch (block.type)
      case 'Unit Delay'
        found = struct ('value', block.value, 'name', block.name, 'kept', false);
        next = model.edges(model.edges(:,3) == id,1:2);
        model.edges(model.edges(:,3) == id,:) = [];
        if (! isscalar (block.value))
          % A vector state also widens a scalar input.
          [model, zero] = append (model, 'Constant', zeros (size (block.value)), 'State width');
          [model, wide] = append (model, 'Sum', [], 'State width');
          model.edges = [model.edges; next wide 1; zero 1 wide 2];
          next = [wide 1];
        endif
        states(end+1) = found;
        model.blocks(id).type = 'Gain';
        model.blocks(id).value = 1;
        model.blocks(id).simulink = [];
        model = add_port (model, 'Outport', outputs + numel (states), block.name, next);
        [model, port] = append (model, 'Inport', inputs + numel (states), block.name);
        model.edges(end+1,:) = [port 1 id 1];
      case 'Rate Transition'
        % A Zero-Order Hold at the clock of the loop.
        model.blocks(id).type = 'Gain';
        model.blocks(id).value = 1;
        model.blocks(id).simulink = [];
      case 'Subsystem'
        child = block.value;
        ports = sum (strcmp ({child.blocks.type}, 'Inport'));
        results = sum (strcmp ({child.blocks.type}, 'Outport'));
        if (isfield (block.simulink, 'Kind') && strcmp (block.simulink.Kind, 'Merge'))
          merges(end+1) = id;
          continue;
        endif
        if (isfield (block.simulink, 'Kind') && any (strcmp (block.simulink.Kind, {'If', 'SwitchCase'})))
          model.blocks(id).simulink = [];    % its branches become plain blocks
        endif
        control = [];
        if (strcmp (ob_execution_mode (child), 'enabled'))
          % Its states and outputs change only while the control is positive.
          into = model.edges(:,3) == id & model.edges(:,4) == ports + 1;
          control = model.edges(into,1:2);
          model.edges = model.edges(! into,:);
          initial = ob_execution_options (child, false).initial_outputs;
          child.execution = struct ('mode', 'virtual');
          block.simulink = [];
          model.blocks(id).simulink = [];
        endif
        if (isfield (child.blocks, 'simulink') ...
            && any (cellfun (@(meta) isstruct (meta) && isfield (meta, 'IteratorSpec'), {child.blocks.simulink})))
          [child, found] = unroll (child, false);
        else
          [child, found] = lift (child);
        endif
        model.blocks(id).value = child;
        if (! isempty (control))
          for k = 1:results
            from = model.edges(:,1) == id & model.edges(:,2) == k;
            states(end+1) = struct ('value', initial{k}, 'name', [block.name ' output'], 'kept', true);
            [model, chosen] = hold (model, [id k], control, [inputs outputs] + numel (states), states(end).name);
            model.edges(from,1:2) = repmat ([chosen 1], sum (from), 1);
            controls(end+1,:) = [chosen control];
          endfor
          for k = 1:numel (found)
            states(end+1) = struct ('value', found(k).value, 'name', [block.name '/' found(k).name], 'kept', true);
            [model, chosen, port] = hold (model, [id, results + k], control, [inputs outputs] + numel (states), found(k).name);
            model.edges(end+1,:) = [port, 1, id, ports + k];
          endfor
          continue;
        endif
        if (isempty (found)), continue; endif
        if (isstruct (block.simulink))
          % The library block has no states of its own any more.
          clocks = intersect (fieldnames (block.simulink), {'InheritState', 'InheritInput', 'ContinuousInputStep', 'ConstantInputRate'});
          model.blocks(id).simulink = rmfield (block.simulink, clocks);
        endif
        for k = 1:numel (found)
          states(end+1) = found(k);
          states(end).name = [block.name '/' found(k).name];
          model = add_port (model, 'Outport', outputs + numel (states), found(k).name, [id, results + k]);
          [model, port] = append (model, 'Inport', inputs + numel (states), found(k).name);
          model.edges(end+1,:) = [port, 1, id, ports + k];
        endfor
    endswitch
  endfor
  for id = merges
    % The branch that ran last supplies the value.
    into = sortrows (model.edges(model.edges(:,3) == id,:), 4);
    model.edges = model.edges(model.edges(:,3) != id,:);
    states(end+1) = struct ('value', model.blocks(id).value.initial, 'name', model.blocks(id).name, 'kept', true);
    [model, port] = append (model, 'Inport', inputs + numel (states), states(end).name);
    chosen = [port 1];
    for k = 1:rows (into)
      [model, choice] = switch_between (model, into(k,1:2), controls(controls(:,1) == into(k,1),2:3), chosen);
      chosen = [choice 1];
    endfor
    model = add_port (model, 'Outport', outputs + numel (states), states(end).name, chosen);
    model.edges(end+1,:) = [chosen id 1];
    model.blocks(id).type = 'Gain'; model.blocks(id).value = 1; model.blocks(id).simulink = [];
  endfor
endfunction

function [model, chosen, port] = hold (model, source, control, numbers, name)
  % Keep the value of SOURCE from the last time that CONTROL was positive.
  [model, port] = append (model, 'Inport', numbers(1), name);
  [model, chosen] = switch_between (model, source, control, [port 1]);
  model = add_port (model, 'Outport', numbers(2), name, [chosen 1]);
endfunction

function [model, id] = switch_between (model, yes, control, no)
  [model, id] = append (model, 'Switch', realmin, 'Hold');
  model.blocks(id).simulink = struct ('BlockType', 'Hidden', 'MaskType', '', 'Kind', 'Hidden', 'Params', struct (), 'Holds', true);
  model.edges = [model.edges; yes id 1; control id 2; no id 3];
endfunction

function [model, id] = append (model, type, value, name)
  id = numel (model.blocks) + 1;
  model.blocks(id).type = type;
  model.blocks(id).value = value;
  model.blocks(id).name = name;
  model.blocks(id).x = .5;
  model.blocks(id).y = .95;
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), model.sample_times(id,:) = 0; endif
endfunction

function model = add_port (model, type, number, name, source)
  [model, id] = append (model, type, number, name);
  model.edges(end+1,:) = [source id 1];
endfunction

function id = outport (model, number)
  id = find (strcmp ({model.blocks.type}, 'Outport') & cellfun (@(v) isequal (v, number), {model.blocks.value}), 1);
endfunction

function value = initial_output (port)
  value = 0;
  if (isstruct (port.simulink) && isfield (port.simulink, 'InitialValue')), value = port.simulink.InitialValue; endif
endfunction

function [body, id] = magnitude (body, source, name)
  % Any nonzero condition counts as true. The width check needs the mark.
  [body, id] = put (body, 'Function', [], 'abs', .35, .1);
  body.blocks(id).simulink = struct ('BlockType', 'Hidden', 'MaskType', '', 'Kind', 'Hidden', 'Params', struct (), 'Condition', name);
  body.edges(end+1,:) = [source id 1];
endfunction

function [body, id] = choose (body, yes, condition, no, name, y)
  % The held value takes the width of the other one.
  [body, id] = put (body, 'Switch', realmin, name, .75, y);
  body.blocks(id).simulink = struct ('BlockType', 'Hidden', 'MaskType', '', 'Kind', 'Hidden', 'Params', struct (), 'Holds', true);
  body.edges = [body.edges; yes id 1; condition 1 id 2; no id 3];
endfunction

function [model, id] = put (model, type, value, name, x, y)
  if (nargin == 0)
    model = struct ('blocks', struct ('type', {}, 'value', {}, 'name', {}, 'x', {}, 'y', {}, 'simulink', {}), ...
                    'edges', zeros (0, 4), 'execution', struct ('mode', 'virtual'));
    return;
  endif
  id = numel (model.blocks) + 1;
  model.blocks(id) = struct ('type', type, 'value', {value}, 'name', name, 'x', x, 'y', y, 'simulink', []);
endfunction
