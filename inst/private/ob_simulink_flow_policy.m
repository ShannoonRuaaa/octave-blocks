function [model, times, options, rows] = ob_simulink_flow_policy (model, times, options, crossings, require_continuity = false, check_controls = [])
  % Run-only settings. Preserve the requested output grid even when a
  % continuous reset needs additional accepted hits between its samples.
  rows = [];
  model.step_endpoint = any (strcmp (options.solver, {'rk4', 'ode1', 'ode2', 'ode3', 'ode5'}));
  if (model.step_endpoint)
    model.simulink_ode4 = true;
    if (numel (times) > 1), model.ode4_period = times(2) - times(1); endif
    return;
  endif
  if (! any (strcmp (options.solver, {'ode23','ode45'}))), return; endif
  types = {model.blocks.type};
  bound = (times(end) - times(1)) / 50;
  if (isfield (options, 'maxstep') && isfinite (options.maxstep)), bound = options.maxstep; endif
  if (strcmp (options.solver,'ode45') && any (strcmp (types, 'Transport Delay')) && ! ob_has_continuous (model))
    % Without a continuous state the fixed and variable solvers both
    % sample delay history at major hits, including the initial boundary.
    model.simulink_major_delay = true;
  endif
  % The command solver sees the initial history through the delay boundary.
  % An integrator may start at a different value on the right of that hit.
  if (! options.zero_crossings && numel (times) > 1 && ob_has_transport_delay (model) ...
      && ob_has_continuous (model))
    % Inspect the same virtual port mappings used by the runtime. Keep
    % the original hierarchy intact for signal logging and model paths.
    graph = model;
    if (any (strcmp (types,'Subsystem')) || ...
        (any (strcmp (types,'Inport')) && ! isfield (model,'major_holds')))
      graph = ob_compile_model (model);
    endif
    types = {graph.blocks.type};
    sampled = ismember (types, {'Unit Delay','Discrete Integrator','Rate Transition'});
    explicit = false (size (types));
    if (isfield (graph,'sample_times')), explicit = graph.sample_times(:,1)' > 0; endif
    % An inherited tick must not advance on every accepted solver step.
    conditional = ismember (types, {'Conditional Subsystem','Conditional Output'});
    guards = {};
    if (any (conditional))
      if (isempty (check_controls)), return; endif
      [valid, guards] = check_controls (model, ! strcmpi (crossings,'DisableAll'));
      if (! valid), return; endif
    endif
    % Clock and interpolated workspace inputs are continuous stage
    % sources. Delay history samples them only at accepted major hits.
    sources = ! require_continuity & ismember (types, {'Time','External Input'});
    for id = find (sources & strcmp (types,'External Input'))
      input = graph.inputs{graph.blocks(id).value};
      if (! isfield (input,'t') || ! strcmp (input.method,'linear') ...
          || any (diff (input.t) <= 0) || isfield (input,'zero_after'))
        return;
      endif
    endfor
    if (! all (sampled | conditional | sources | ismember (types, {'Constant','Integrator','Transport Delay','Function', ...
                                           'Gain','Sum','Product','Scope','Inport','Outport'})) ...
        || any ((sampled != explicit) & ! conditional) || (require_continuity && any (sampled)))
      return;
    endif
    edges = ob_edges (graph);
    pending = [];
    for id = find (strcmp (types, 'Transport Delay'))
      source = edges(edges(:,3) == id, 1);
      if (! isscalar (source)), return; endif
      if (! strcmp (types{source}, 'Integrator'))
        if (require_continuity), return; endif
        pending(end+1) = source;
        continue;
      endif
      p = ob_block_parameters (graph.blocks(id));
      initial = graph.blocks(source).value;
      % Delay history expands either scalar operand to the signal shape.
      if (! isscalar (p.initial) && ! isscalar (initial) ...
          && ! isequal (size (p.initial), size (initial))), return; endif
      if (require_continuity && ! isequal (p.initial, initial)), return; endif
    endfor
    % Arithmetic on continuous states is sampled before interpolation.
    % Every delay input is checked above. An upstream delay supplies its
    % current output from the previous history, just like a state source.
    seen = false (size (types));
    while (! isempty (pending))
      id = pending(end); pending(end) = [];
      if (seen(id)), continue; endif
      seen(id) = true;
      if (sampled(id) || conditional(id) || sources(id) ...
          || any (strcmp (types{id}, {'Integrator','Constant','Transport Delay'}))), continue; endif
      if (strcmp (types{id},'Function'))
        if (! any (strcmp (graph.blocks(id).name, {'times','rdivide'}))), return; endif
      elseif (! any (strcmp (types{id}, {'Gain','Sum','Product','Inport','Outport'})))
        return;
      endif
      pending = [pending edges(edges(:,3) == id, 1)'];
    endwhile
    model.simulink_delay45 = bound;
    if (! isempty (guards)), model.simulink_delay_guards = guards; endif
    return;
  endif
  if (! strcmp (options.solver,'ode45')), return; endif
  limited = find (strcmp (types, 'Limited Integrator'));
  if (isempty (limited)), return; endif
  % Only stateless Step expressions have known discontinuities. Never
  % turn extra samples into clock ticks or suppress a guard in a mixed
  % model. Other diagrams keep the existing execution/support checks.
  if (! all (ismember (types, {'Step','Constant','Sum','Gain','Integrator', ...
                               'Limited Integrator','Scope','Outport'})) ...
      || (isfield (model, 'sample_times') && any (model.sample_times(:,1) > 0)))
    return;
  endif
  edges = ob_edges (model);
  pending = edges(ismember (edges(:,3), limited) & edges(:,4) == 2, 1)';
  seen = false (size (types));
  while (! isempty (pending))
    id = pending(end); pending(end) = [];
    if (seen(id)), continue; endif
    seen(id) = true;
    if (! any (strcmp (types{id}, {'Step','Constant','Sum','Gain'}))), return; endif
    pending = [pending edges(edges(:,3) == id, 1)'];
  endwhile
  if (strcmpi (crossings, 'DisableAll'))
    % With event location off, level reset and release take effect on
    % accepted solver steps. Restrict this path to an isolated continuous
    % state and a state-independent reset expression.
    if (numel (limited) == 1 && ! any (strcmp (types, 'Integrator')) && numel (times) > 1)
      p = ob_block_parameters (model.blocks(limited));
      if (strcmp (p.reset, 'level') && all (isinf (p.lower(:))) && all (isinf (p.upper(:))))
        model.simulink_level45 = bound;
      endif
    endif
    return;
  endif
  options.zero_crossings = false;
  hits = [];
  for id = find (seen & strcmp (types, 'Step'))
    instant = model.blocks(id).value(1);
    if (instant > times(1) && instant < times(end)), hits(end+1) = instant; endif
  endfor
  if (! isempty (hits))
    requested = times(:)';
    times = unique ([requested hits]);
    [unused, rows] = ismember (requested, times);
  endif
endfunction
