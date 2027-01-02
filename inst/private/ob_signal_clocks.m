function [clocks, arithmetic] = ob_signal_clocks (model, edges, infer_transfer = false, clock_parent = [], boundary = [], merge_rates = [])
  % Resolve stateless paths within one diagram. A constant has no clock
  % constraint (Inf). NaN denotes missing, ambiguous or cyclic inputs.
  %
  % Only Clock (Time), Integrator and Limited Integrator outputs, and From
  % Workspace sources with SampleTime 0 (root Inports carrying WorkspaceRate
  % metadata), count as continuous ([0 0]) by default. The R2026b virtual
  % clock graph also seeds continuous Step sources through boundary and
  % treats Transport Delay as continuous even for a sampled input.
  % Other Steps, Sine Wave and Ramp, other root Inports and Function blocks stay
  % unresolved (NaN),
  % and so does every arithmetic block with such an input, unless the caller
  % marked a library function as Stateless. ob_compile_model
  % then keeps the 1.0 output-rate hold for that block; classifying more
  % sources as continuous would change results without recorded Simulink
  % traces (doc/MULTIRATE.md).
  n = numel (model.blocks);
  types = {model.blocks.type};
  clocks = NaN (n, 2);
  inherited = {'Gain', 'Sum', 'Product'};
  % Look through stateless library blocks only when resolving an opt-in
  % automatic transfer. The compiler uses the narrower arithmetic set to
  % decide which consumers see major steps rather than the sampled hold.
  if (infer_transfer)
    inherited = [inherited, {'Abs', 'Saturate', 'DeadZone', 'MinMax', 'Switch', 'MultiPortSwitch'}];
  endif
  arithmetic = ismember (types, {'Gain', 'Sum', 'Product'});
  state_nodes = false (1, n);
  continuous_step = zeros (1, n);
  floating = false (1, n);
  elementwise = stateless = false (1, n);
  if (! isempty (merge_rates))
    elementwise = strcmp (types, 'Function') & ismember ({model.blocks.name}, {'times','rdivide'});
    arithmetic |= elementwise;
  endif
  combine = elementwise | ismember (types, {'Sum', 'Product'});
  if (infer_transfer)
    % In flattened virtual bodies an Inport is a wired pass-through.
    % A root input is an External Input and has no incoming wire.
    arithmetic |= ismember (types, {'Inport','Outport','Scope','Saturation','Dead Zone','Switch'});
  endif
  explicit = zeros (n, 2);
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), explicit = model.sample_times; endif
  for id = 1:n
    block = model.blocks(id);
    if (explicit(id, 1) > 0)
      clocks(id,:) = explicit(id,:);
    elseif (any (strcmp (block.type, {'Time', 'Integrator', 'Limited Integrator'})) ...
            || (! isempty (merge_rates) && strcmp (block.type,'Transport Delay')))
      clocks(id,:) = [0 0];
    elseif (strcmp (block.type, 'Constant'))
      clocks(id,:) = [Inf 0];
    elseif (strcmp (block.type, 'Subsystem') && isfield (block.value, 'unprotected_transfer') ...
            && isequal (block.value.unprotected_transfer, true) && isfield (block.value, 'sample_times') ...
            && rows (block.value.sample_times) >= 2)
      clocks(id,:) = block.value.sample_times(2,:);
    endif
    if (isfield (block, 'simulink') && isstruct (block.simulink) && isscalar (block.simulink))
      meta = block.simulink;
      if (! isempty (merge_rates) && isfield (meta, 'InheritState') && meta.InheritState ...
          && explicit(id,1) == 0)
        arithmetic(id) = true;
        state_nodes(id) = true;
        if (isfield (meta, 'ContinuousInputStep')), continuous_step(id) = meta.ContinuousInputStep; endif
        if (isfield (meta, 'ConstantInputRate')), floating(id) = isinf (meta.ConstantInputRate(1)); endif
      endif
      if (! isempty (merge_rates) && isfield (meta, 'Stateless') && explicit(id,1) == 0)
        arithmetic(id) = combine(id) = stateless(id) = true;
      endif
      if (isfield (meta, 'TransferRate') && meta.TransferRate(1) > 0)
        clocks(id,:) = meta.TransferRate;
      elseif (isfield (meta, 'WorkspaceRate'))
        if (meta.WorkspaceRate(1) >= 0), clocks(id,:) = meta.WorkspaceRate;
        else clocks(id,:) = NaN; endif
      elseif (isfield (meta, 'Kind') && any (strcmp (meta.Kind, inherited)))
        arithmetic(id) = true;
        % Elementwise Product and signed Sum can be virtual library bodies.
        if (! isempty (merge_rates) && any (strcmp (meta.Kind, {'Sum','Product'})))
          combine(id) = true;
        endif
      endif
    endif
  endfor
  % Known clocks crossing a conditional boundary seed the same queue as
  % explicit rates. Unknown boundary clocks must remain unresolved.
  if (! isempty (boundary))
    known = ! isnan (boundary(:,1));
    clocks(known,:) = boundary(known,:);
  endif
  if (any (clock_parent))
    % Only the timing graph changes. The execution graph retains each
    % controller state's numerical input and feedback connections.
    inherited_states = find (clock_parent > 0);
    arithmetic(inherited_states) = true;
    rows_to_replace = find (clock_parent(edges(:,3)) > 0);
    edges(rows_to_replace,1) = clock_parent(edges(rows_to_replace,3))';
  endif
  if (! any (arithmetic)), return; endif
  [sources, consumers] = ob_c_adjacency (n, edges(:, [1 3]));
  % Process each edge once, regardless of block creation order.
  remaining = zeros (1, n);
  for id = find (arithmetic)
    % Abs uses a Function node with unbounded arity in the native format.
    % Its library contract is unary. Never infer through arbitrary Functions.
    [~, ~, remaining(id)] = ob_block_ports (model.blocks(id));
    if (strcmp (types{id}, 'Inport')), remaining(id) = 1; endif
    if (elementwise(id)), remaining(id) = 2; endif
    if (stateless(id)), remaining(id) = numel (sources{id}); endif
  endfor
  queue = zeros (1, n);
  ready = find (! isnan (clocks(:,1)));
  tail = numel (ready);
  queue(1:tail) = ready;
  head = 1;
  groups = {};
  next = 0;
  while (true)
    if (head > tail)
      % Drain all known clocks before inspecting cyclic dependencies.
      % Resume the same queue after each cycle so its downstream paths
      % can supply clocks to later cycles in topological order.
      if (next == 0)
        pending = arithmetic & isnan (clocks(:,1))';
        if (! any (pending & state_nodes)), break; endif
        [groups, membership] = feedback_groups (n, edges, pending, state_nodes);
        next = 1;
      endif
      if (next > numel (groups)), break; endif
      ids = groups{next};
      next += 1;
      rate = feedback_clock (ids, membership, sources, remaining, clocks, combine, merge_rates, floating);
      if (isempty (rate) && enters_continuously (ids, membership, sources, remaining, clocks))
        % Only the states in the loop run at the solver step. The other
        % blocks find their clocks from there.
        ids = ids(state_nodes(ids) & continuous_step(ids) > 0);
        clocks(ids,:) = [continuous_step(ids)(:), zeros(numel (ids), 1)];
        queue(tail+(1:numel (ids))) = ids;
        tail += numel (ids);
        if (head > tail), continue; endif
      elseif (isempty (rate)), continue;
      else
        clocks(ids,:) = repmat (rate, numel (ids), 1);
        queue(tail+(1:numel (ids))) = ids;
        tail += numel (ids);
      endif
    endif
    source = queue(head);
    head += 1;
    for id = consumers{source}'
      if (! arithmetic(id) || ! isnan (clocks(id,1))), continue; endif
      remaining(id) -= 1;
      if (remaining(id) != 0), continue; endif
      inputs = clocks(sources{id}, :);
      inputs = inputs(! isinf (inputs(:,1)), :);
      if (isempty (inputs))
        % The value of a constant hold never changes.
        if (state_nodes(id) && continuous_step(id) > 0 && isfield (model.blocks(id).simulink, 'ConstantInputRate'))
          clocks(id,:) = model.blocks(id).simulink.ConstantInputRate;
        else
          clocks(id,:) = [Inf 0];
        endif
      elseif (any (inputs(:,1) == 0))
        clocks(id,:) = [continuous_step(id) 0];
      elseif (all (all (inputs == inputs(1,:))))
        clocks(id,:) = inputs(1,:);
      elseif (! isempty (merge_rates) && combine(id))
        % Synchronous discrete arithmetic runs on the common sample grid.
        % Callers without a merge policy keep the single-rate rule.
        clocks(id,:) = merge_rates (inputs);
      else
        % Different discrete clocks: unresolved, so the output-rate hold.
        continue;
      endif
      tail += 1;
      queue(tail) = id;
    endfor
  endwhile
endfunction

function [groups, membership] = feedback_groups (n, edges, pending, state_nodes)
  % A structural diagonal makes dmperm's fine blocks the strongly
  % connected components. Source rows give upstream components first.
  links = edges(pending(edges(:,1)) & pending(edges(:,3)), [1 3]);
  graph = sparse (links(:,1), links(:,2), true, n, n) | speye (n);
  [order, ~, cuts] = dmperm (graph);
  groups = {};
  membership = zeros (1, n);
  for k = find (diff (cuts) > 1)
    ids = order(cuts(k):cuts(k+1)-1);
    if (any (state_nodes(ids)))
      groups{end+1} = ids;
      membership(ids) = k;
    endif
  endfor
endfunction

function yes = enters_continuously (ids, membership, sources, remaining, clocks)
  % Are all signals that enter a loop known, and is one of them continuous?
  yes = false;
  for id = ids
    src = sources{id};
    internal = membership(src) == membership(id);
    if (remaining(id) != sum (internal)), yes = false; return; endif
    yes = yes || any (clocks(src(! internal),1) == 0);
  endfor
endfunction

function rate = feedback_clock (ids, membership, sources, remaining, clocks, combine, merge_rates, floating)
  % Only a complete, externally clocked state loop can seed a rate.
  % Constants impose no constraint. Unconnected and unknown inputs
  % must not be mistaken for feedback from the same component.
  rate = [];
  anchors = zeros (numel (ids), 2);
  count = 0;
  for id = ids
    src = sources{id};
    internal = membership(src) == membership(id);
    if (remaining(id) != sum (internal)), return; endif
    inputs = clocks(src(! internal),:);
    inputs = inputs(! isinf (inputs(:,1)),:);
    if (isempty (inputs)), continue; endif
    if (any (! isfinite (inputs(:,1)) | inputs(:,1) <= 0)), return; endif
    if (! combine(id)), return; endif
    count += 1;
    anchors(count,:) = merge_rates (inputs);
  endfor
  if (! count)
    % A loop that only constants enter, such as a counter, has no clock of
    % its own. The caller gives its states the clock of what they feed.
    if (any (floating(ids))), rate = [Inf 0]; endif
    return;
  endif
  if (any (any (anchors(1:count,:) != anchors(1,:))))
    error ('ob_simulink:InconsistentSampleTimes', ...
           'Inconsistent sample times in inherited feedback. Combine the inputs before the loop or specify the state block sample time.');
  endif
  rate = anchors(1,:);
endfunction
