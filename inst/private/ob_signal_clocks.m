function [clocks, arithmetic] = ob_signal_clocks (model, edges, infer_transfer = false, clock_parent = [], boundary = [], merge_rates = [])
  % Resolve stateless paths within one diagram. A constant has no clock
  % constraint (Inf). NaN denotes missing, ambiguous or cyclic inputs.
  %
  % Only Clock (Time), Integrator and Limited Integrator outputs, and From
  % Workspace sources with SampleTime 0 (root Inports carrying WorkspaceRate
  % metadata), count as continuous ([0 0]). Step, Sine Wave and Ramp
  % (realized as subsystems), other root Inports and Function blocks stay
  % unresolved (NaN),
  % and so does every arithmetic block with such an input. ob_compile_model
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
  elementwise = false (1, n);
  if (! isempty (merge_rates))
    elementwise = strcmp (types, 'Function') & ismember ({model.blocks.name}, {'times','rdivide'});
    arithmetic |= elementwise;
  endif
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
    elseif (any (strcmp (block.type, {'Time', 'Integrator', 'Limited Integrator'})))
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
      if (! isempty (merge_rates) && isfield (meta, 'InheritDelay') && meta.InheritDelay ...
          && explicit(id,1) == 0)
        arithmetic(id) = true;
      endif
      if (isfield (meta, 'TransferRate') && meta.TransferRate(1) > 0)
        clocks(id,:) = meta.TransferRate;
      elseif (isfield (meta, 'WorkspaceRate'))
        if (meta.WorkspaceRate(1) >= 0), clocks(id,:) = meta.WorkspaceRate;
        else clocks(id,:) = NaN; endif
      elseif (isfield (meta, 'Kind') && any (strcmp (meta.Kind, inherited)))
        arithmetic(id) = true;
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
  endfor
  queue = zeros (1, n);
  ready = find (! isnan (clocks(:,1)));
  tail = numel (ready);
  queue(1:tail) = ready;
  head = 1;
  while (head <= tail)
    source = queue(head);
    head += 1;
    for id = consumers{source}'
      if (! arithmetic(id)), continue; endif
      remaining(id) -= 1;
      if (remaining(id) != 0), continue; endif
      inputs = clocks(sources{id}, :);
      inputs = inputs(! isinf (inputs(:,1)), :);
      if (isempty (inputs))
        clocks(id,:) = [Inf 0];
      elseif (any (inputs(:,1) == 0))
        clocks(id,:) = [0 0];
      elseif (all (all (inputs == inputs(1,:))))
        clocks(id,:) = inputs(1,:);
      elseif (! isempty (merge_rates) && all (inputs(:,2) == 0) ...
              && (elementwise(id) || any (strcmp (types{id}, {'Sum','Product'}))))
        % Synchronous discrete arithmetic runs on the common sample grid.
        % Rate Transition auto inference keeps its stricter single-rate rule.
        clocks(id,:) = [merge_rates(inputs(:,1)') 0];
      else
        % Different discrete clocks: unresolved, so the output-rate hold.
        continue;
      endif
      tail += 1;
      queue(tail) = id;
    endfor
  endwhile
endfunction
