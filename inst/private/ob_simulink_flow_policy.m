function [model, times, options, rows] = ob_simulink_flow_policy (model, times, options, crossings, require_continuity = false)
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
  if (any (strcmp (types, 'Transport Delay')) && any (strcmp (types, 'Integrator')) ...
      && all (ismember (types, {'Constant','Integrator','Transport Delay','Function', ...
                                'Gain','Sum','Product','Scope','Outport'})) ...
      && ! options.zero_crossings && numel (times) > 1)
    edges = ob_edges (model);
    for id = find (strcmp (types, 'Transport Delay'))
      source = edges(edges(:,3) == id, 1);
      p = ob_block_parameters (model.blocks(id));
      if (! isscalar (source) || ! strcmp (types{source}, 'Integrator')), return; endif
      initial = model.blocks(source).value;
      % Delay history expands either scalar operand to the signal shape.
      if (! isscalar (p.initial) && ! isscalar (initial) ...
          && ! isequal (size (p.initial), size (initial))), return; endif
      if (require_continuity && ! isequal (p.initial, initial)), return; endif
    endfor
    model.simulink_delay45 = bound;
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
