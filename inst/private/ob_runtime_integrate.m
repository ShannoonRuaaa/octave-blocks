function [states, accepted, events, memory, reached, dispatch_flow, prep_out] = ob_runtime_integrate (model, edges, order, ids, states, start_time, end_time, options, memory = struct (), plan = 'lookup', initial0 = [], prep = [])
  % INITIAL0, when given, is the evaluation at start_time with these states
  % (plan program, left_limit false, no flow); fixed-step RK4 uses it as the
  % first segment's first stage instead of evaluating it again.
  % PREP_OUT (7th output) holds the values below that depend only on the
  % plan, model, edges, order and ids (delays, ids, routes, limits, flat,
  % flat_ids, program), or [] after an early return.  A later call with the
  % same plan (10th input), model, edges, order and ids, without zero
  % crossings, may pass it back as PREP to skip recomputing them (ob_run's
  % single-hit steps; see ob_runtime_engine advance).  The routes read no
  % state there: such a plan has no conditional bodies, so every ids entry
  % is a top-level integrator.  Everything that reads states or the time
  % span still runs on every call, in the same order.
  prep_out = [];
  accepted = 0;
  if (nargout > 2)
    % Callers taking only states and steps skip building the event outputs.
    dispatch_flow = struct ();
    reached = end_time;
    events = struct ('time', {}, 'path', {}, 'type', {}, 'channel', {}, ...
                    'side', {}, 'direction', {}, 'boundary', {});
  endif
  if (isstruct (prep))
    % The caller's PREP from an earlier call with this plan, model, edges,
    % order and ids and without zero crossings: no early return then.
    event_mode = false;
    delays = prep.delays; ids = prep.ids;
  else
    event_mode = isfield (options, 'zero_crossings') && options.zero_crossings;
    % A prepared plan (ob_prepare_runtime_model) supplies trusted index lists;
    % older caches use the validated category lookups.  Callers that already
    % looked it up pass it in place of 'lookup'.
    if (ischar (plan)), plan = runtime_plan (model); endif
    if (isempty (plan)), delays = ob_runtime_type_ids (model, 'delay_ids', 'Transport Delay');
    else delays = plan.delay_blocks; endif
    if (isempty (ids) && ! event_mode && isempty (delays) && ! isfield (memory,'mesh_bound'))
      states = refresh_endpoint (model, edges, order, states, end_time, plan);
      return;
    endif
    if (! iscell (ids)), ids = num2cell (reshape (ids, 1, [])); endif
  endif
  boundaries = [start_time end_time];
  if (isempty (plan) || ! isempty (plan.boundary_blocks))
    boundaries = [boundaries enabled_boundaries(model, states, start_time, end_time)];
  endif
  % R2026b automatic ode45 output samples ordinary workspace tables at
  % solver stages. A table knot alone does not force an accepted step.
  if (!isempty(model.inputs) && ! isfield (memory, 'mesh_bound'))
    % Gather every input signal's interior knots, in port order, by binary
    % search.  The time tables are nondecreasing (ob_input_signal and
    % ob_model_inputs normalize them; ob_conditional_inputs uses a scalar t),
    % and lookup returns the last index with t(i) <= y, so t(lo:hi) is
    % exactly the run with start_time < t < end_time.
    all_knots = cell (1, numel (model.inputs));
    for port = 1:numel (model.inputs)
      t = model.inputs{port}.t;
      lo = lookup (t, start_time) + 1;      % first index with t > start_time
      hi = lookup (t, end_time);            % last index with t <= end_time
      while (hi >= lo && t(hi) == end_time), hi -= 1; endwhile
      all_knots{port} = t(lo:hi)';
    endfor
    boundaries = [boundaries all_knots{:}];
    % On this private copy, start the outgoing flow at the right limit.
    % Accepted outputs and clock hits still read the exact final sample.
    for port = 1:numel (model.inputs)
      if (isfield (model.inputs{port}, 'repeat_step'))
        signal = model.inputs{port};
        step = signal.repeat_step;
        first = signal.t(1);
        lo = max (numel (signal.t), floor ((start_time - first) / step));
        hi = ceil ((end_time - first) / step);
        if (! isfinite (hi) || hi > flintmax () - 1 || hi - lo > 1e6)
          error ('ob_run: repeating input exceeds clock precision or 1e6 segments per integration interval');
        endif
        knots = first + (lo:hi) * step;
        boundaries = [boundaries knots(knots > start_time & knots < end_time)];
      endif
      if (isfield (model.inputs{port}, 'zero_after') && model.inputs{port}.t(end) <= end_time)
        model.inputs{port}.flow_read = true;
      endif
    endfor
  endif
  % unique () of an already increasing pair is the pair itself.
  if (numel (boundaries) != 2 || ! (boundaries(1) < boundaries(2)))
    boundaries = unique (boundaries);
  endif
  if (event_mode)
    [states, accepted, events, memory, reached, dispatch_flow] = ob_integrate_events (model, edges, order, ids, states, boundaries, options, memory);
    states = refresh_endpoint (model, edges, order, states, reached, plan);
    return;
  endif
  fixed = any (strcmp (options.solver, {'rk4', 'ode1', 'ode2', 'ode3', 'ode5'}));
  bound = Inf;
  if (! isempty (ids) && fixed), bound = double (options.maxstep); endif
  % The command solver controls retries across delay boundaries. Its
  % single-step mesh uses accepted history even for sub-step delays.
  if (! isempty (delays) && ! isfield (memory,'single_step'))
    boundaries = delay_boundaries (model, states, delays, boundaries, plan, bound);
  elseif (isfinite (bound) && end_time - start_time > bound)
    boundaries = ob_rk4_boundaries (boundaries, bound);
  endif
  if (isstruct (prep))
    routes = prep.routes; limits = prep.limits;
    flat = prep.flat; flat_ids = prep.flat_ids;
    program = prep.program;
  else
    % The active graph is fixed throughout these smooth segments. Resolve each
    % derivative's source once, before solver stages change only numeric states.
    [routes, limits] = derivative_routes (model, edges, ids, states, plan);
    % Flat integrators without limits take a lighter path: same arithmetic in
    % the same order, with scalar double states packed into vectors (element-
    % wise IEEE operations give identical bits) and fewer interpreted calls.
    flat = all (cellfun ('numel', ids) == 1) && all (cellfun ('isempty', limits));
    if (flat), flat_ids = [ids{:}]; endif
    % Solver stages evaluate through the plan's program when it has one.
    program = runtime_program (plan, order);
    if (nargout >= 7)
      prep_ids = zeros (1, 0);
      if (flat), prep_ids = flat_ids; endif
      prep_out = struct ('delays', {delays}, 'ids', {ids}, 'routes', {routes}, ...
                         'limits', {limits}, 'flat', flat, 'flat_ids', {prep_ids}, ...
                         'program', {program});
    endif
  endif
  for segment = 1:numel (boundaries)-1
    begin = boundaries(segment); finish = boundaries(segment + 1);
    h = finish - begin;
    initial = [];
    shared = [];
    if (segment == 1), initial = initial0; endif
    if (segment > 1 && ! isempty (delays))
      % An interior boundary is not an accepted hit, so only its left limit
      % has been recorded.  Record the right limit too: a discontinuity there
      % (a Step between output times, a delayed jump) is then stored as a
      % jump, not smeared over the next segment or turned into a near-vertical
      % slope by the first adaptive interior point.
      initial = evaluate (model, edges, order, program, plan, begin, states, false);
      states = record_delays (model, delays, states, initial, begin, 'right', plan);
    endif
    if (isempty (ids) && ! isfield (memory,'mesh_bound'))
      % Only delay histories advance; no state is integrated.
    elseif (! fixed)
      [states, count, times, solution, memory] = adaptive_segment (model, edges, order, ids, routes, limits, ...
                                                                   states, begin, finish, options, program, plan, memory);
      accepted += count;
      if (! isempty (delays) && numel (times) > 2)
        % Accepted interior solver points refine the delayed signal history.
        % Flat scalar double states unpack directly, as adaptive_rhs does.
        direct = flat && ! isempty (scalar_row (states(flat_ids)));
        for point = 2:numel (times)-1
          if (times(point) <= begin || times(point) >= finish || times(point) == times(point+1)), continue; endif
          if (direct)
            sample = states; sample(flat_ids) = num2cell (solution(point, :));
          else
            sample = clamp_states (unpack_states (solution(point, :)', states, ids), ids, limits);
          endif
          evaluated = evaluate (model, edges, order, program, plan, times(point), sample, false);
          states = record_delays (model, delays, states, evaluated, times(point), 'right', plan);
        endfor
      endif
      if ((isfield (memory,'guard_ids') || isfield (memory,'single_step')) && times(end) < finish)
        reached = times(end);
        states = refresh_endpoint (model, edges, order, states, reached, plan);
        return;
      endif
    % The condition below is scalar_row (states(flat_ids)) inlined, with the
    % same tests in the same short-circuit order (flat_ids is nonempty here,
    % since the isempty (ids) branch comes first).  It also assigns values,
    % the integrator states, and packed, their scalar double state row.
    elseif (flat && ! isempty (program) && all (cellfun ('isclass', (values = states(flat_ids)), 'double')) ...
            && all (cellfun ('prodofsize', values) == 1) && ! issparse (packed = [values{:}]) && isreal (packed))
      accepted += 1;
      if (isfield (model, 'simulink_ode3') && model.simulink_ode3)
        [states, shared] = packed_fixed_step ('ode3', model, program, plan.parameters, states, flat_ids, routes, packed, ...
                                              initial, begin, finish, h);
      elseif (strcmp (options.solver, 'rk4'))
        % shared is the step's endpoint evaluation, at finish with left_limit
        % true; the left-limit record below reuses its Transport Delay outputs.
        [states, shared] = packed_rk4 (model, program, plan.parameters, states, flat_ids, routes, packed, ...
                                       initial, begin, finish, h);
      elseif (strcmp (options.solver, 'ode5'))
        [states, shared] = packed_ode5 (model, program, plan.parameters, states, flat_ids, routes, packed, ...
                                        initial, begin, finish, h);
      else
        [states, shared] = packed_fixed_step (options.solver, model, program, plan.parameters, states, flat_ids, routes, packed, ...
                                              initial, begin, finish, h);
      endif
    elseif (strcmp (options.solver, 'ode1'))
      % Fixed-step explicit Euler (1 stage).
      accepted += 1;
      step_limits = fixed_limits (model, states, ids, limits);
      if (isempty (initial)), initial = evaluate (model, edges, order, program, plan, begin, states, false); endif
      k1 = derivatives (initial, ids, routes, step_limits);
      for j = 1:numel (ids)
        value = get_state (states, ids{j});
        value += h * k1{j};
        states = put_state (states, ids{j}, value);
      endfor
      states = clamp_states (states, ids, limits);
    elseif (strcmp (options.solver, 'ode2'))
      % Fixed-step Heun (2 stages).
      accepted += 1;
      step_limits = fixed_limits (model, states, ids, limits);
      if (isempty (initial)), initial = evaluate (model, edges, order, program, plan, begin, states, false); endif
      k1 = derivatives (initial, ids, routes, step_limits);
      stage = set_integrator_states (states, ids, k1, h);
      endpoint = evaluate (model, edges, order, program, plan, finish, stage, true);
      k2 = derivatives (endpoint, ids, routes, step_limits);
      for j = 1:numel (ids)
        value = get_state (states, ids{j});
        value += h / 2 * (k1{j} + k2{j});
        states = put_state (states, ids{j}, value);
      endfor
      states = clamp_states (states, ids, limits);
    elseif (strcmp (options.solver, 'ode3') || (isfield (model, 'simulink_ode3') && model.simulink_ode3))
      % Fixed-step Bogacki-Shampine (3 stages; also Simulink FixedStepAuto).
      % Use the third-order weights only. No embedded estimate or endpoint stage.
      accepted += 1;
      step_limits = fixed_limits (model, states, ids, limits);
      if (isempty (initial)), initial = evaluate (model, edges, order, program, plan, begin, states, false); endif
      k1 = derivatives (initial, ids, routes, step_limits);
      stage = set_integrator_states (states, ids, k1, h / 2);
      middle = evaluate (model, edges, order, program, plan, begin + h / 2, stage, false);
      k2 = derivatives (middle, ids, routes, step_limits);
      stage = set_integrator_states (states, ids, k2, 3 * h / 4);
      middle = evaluate (model, edges, order, program, plan, begin + 3 * h / 4, stage, false);
      k3 = derivatives (middle, ids, routes, step_limits);
      for j = 1:numel (ids)
        value = get_state (states, ids{j});
        value += h * (2*k1{j} + 3*k2{j} + 4*k3{j}) / 9;
        states = put_state (states, ids{j}, value);
      endfor
      states = clamp_states (states, ids, limits);
    elseif (strcmp (options.solver, 'ode5'))
      % Fixed-step Dormand-Prince (6 stages, 5th-order weights).
      accepted += 1;
      step_limits = fixed_limits (model, states, ids, limits);
      if (isempty (initial)), initial = evaluate (model, edges, order, program, plan, begin, states, false); endif
      k1 = derivatives (initial, ids, routes, step_limits);
      stage = set_integrator_states (states, ids, k1, h / 5);
      middle = evaluate (model, edges, order, program, plan, begin + h / 5, stage, false);
      k2 = derivatives (middle, ids, routes, step_limits);
      stage = states;
      for j = 1:numel (ids)
        stage = put_state (stage, ids{j}, get_state (states, ids{j}) + h * (3/40 * k1{j} + 9/40 * k2{j}));
      endfor
      middle = evaluate (model, edges, order, program, plan, begin + 3 * h / 10, stage, false);
      k3 = derivatives (middle, ids, routes, step_limits);
      stage = states;
      for j = 1:numel (ids)
        stage = put_state (stage, ids{j}, get_state (states, ids{j}) + h * (44/45 * k1{j} - 56/15 * k2{j} + 32/9 * k3{j}));
      endfor
      middle = evaluate (model, edges, order, program, plan, begin + 4 * h / 5, stage, false);
      k4 = derivatives (middle, ids, routes, step_limits);
      stage = states;
      for j = 1:numel (ids)
        stage = put_state (stage, ids{j}, get_state (states, ids{j}) + h * (19372/6561 * k1{j} - 25360/2187 * k2{j} + 64448/6561 * k3{j} - 212/729 * k4{j}));
      endfor
      middle = evaluate (model, edges, order, program, plan, begin + 8 * h / 9, stage, false);
      k5 = derivatives (middle, ids, routes, step_limits);
      stage = states;
      for j = 1:numel (ids)
        stage = put_state (stage, ids{j}, get_state (states, ids{j}) + h * (9017/3168 * k1{j} - 355/33 * k2{j} + 46732/5247 * k3{j} + 49/176 * k4{j} - 5103/18656 * k5{j}));
      endfor
      endpoint = evaluate (model, edges, order, program, plan, finish, stage, true);
      k6 = derivatives (endpoint, ids, routes, step_limits);
      for j = 1:numel (ids)
        value = get_state (states, ids{j});
        value += h * (35/384 * k1{j} + 500/1113 * k3{j} + 125/192 * k4{j} - 2187/6784 * k5{j} + 11/84 * k6{j});
        states = put_state (states, ids{j}, value);
      endfor
      states = clamp_states (states, ids, limits);
    elseif (flat)
      accepted += 1;
      if (isempty (initial)), initial = evaluate (model, edges, order, program, plan, begin, states, false); endif
      packed = scalar_row (states(flat_ids));
      % With scalar states every stage's integrator outputs are scalars too.
      scalar = ! isempty (packed);
      [k1, v1] = flat_derivatives (initial, flat_ids, routes, scalar);
      stage = flat_stage (states, flat_ids, packed, k1, v1, h / 2);
      middle = evaluate (model, edges, order, program, plan, begin + h / 2, stage, false);
      [k2, v2] = flat_derivatives (middle, flat_ids, routes, scalar);
      stage = flat_stage (states, flat_ids, packed, k2, v2, h / 2);
      middle = evaluate (model, edges, order, program, plan, begin + h / 2, stage, false);
      [k3, v3] = flat_derivatives (middle, flat_ids, routes, scalar);
      stage = flat_stage (states, flat_ids, packed, k3, v3, h);
      endpoint = evaluate (model, edges, order, program, plan, finish, stage, true);
      [k4, v4] = flat_derivatives (endpoint, flat_ids, routes, scalar);
      if (! isempty (packed) && ! isempty (v1) && ! isempty (v2) && ! isempty (v3) && ! isempty (v4))
        states(flat_ids) = num2cell (packed + h / 6 * (v1 + 2*v2 + 2*v3 + v4));
      else
        for j = 1:numel (flat_ids)
          value = states{flat_ids(j)};
          value += h / 6 * (k1{j} + 2*k2{j} + 2*k3{j} + k4{j});
          states{flat_ids(j)} = value;
        endfor
      endif
    else
      accepted += 1;
      % Fixed steps decide saturation from the step's initial state, so a
      % step that reaches a bound lands on it rather than stopping short.
      if (isfield (model, 'simulink_ode4') && model.simulink_ode4)
        % derivatives reads each stage's clipped output instead of freezing
        % the saturation mask at the start of the step.
        step_limits = limits;
        % Preserve the fixed solver's period through floating-point grid
        % subtraction. A one-ulp change can flip an exact stage limit.
        if (isfield (model, 'ode4_period') && ...
            abs (h - model.ode4_period) <= 8 * eps * max (abs (begin), abs (finish)))
          h = model.ode4_period;
        endif
      else
        step_limits = saturation_at (states, ids, limits);
      endif
      % The right-limit record above cannot change any output at 'begin'
      % (delays read history before it), so its evaluation is the first stage.
      if (isempty (initial)), initial = evaluate (model, edges, order, program, plan, begin, states, false); endif
      k1 = derivatives (initial, ids, routes, step_limits);
      stage = set_integrator_states (states, ids, k1, h / 2);
      middle = evaluate (model, edges, order, program, plan, begin + h / 2, stage, false);
      k2 = derivatives (middle, ids, routes, step_limits);
      stage = set_integrator_states (states, ids, k2, h / 2);
      middle = evaluate (model, edges, order, program, plan, begin + h / 2, stage, false);
      k3 = derivatives (middle, ids, routes, step_limits);
      stage = set_integrator_states (states, ids, k3, h);
      endpoint = evaluate (model, edges, order, program, plan, finish, stage, true);
      k4 = derivatives (endpoint, ids, routes, step_limits);
      for j = 1:numel (ids)
        value = get_state (states, ids{j});
        value += h / 6 * (k1{j} + 2*k2{j} + 2*k3{j} + k4{j});
        states = put_state (states, ids{j}, value);
      endfor
      states = clamp_states (states, ids, limits);
    endif
    if (! isempty (delays))
      % Record the left limit at the segment end; an accepted hit at this
      % time records the right limit, which preserves input discontinuities.
      % After a packed step, states differs from the endpoint's stage only
      % at the integrator ids (scalar doubles, never Transport Delay
      % histories), and the time and left limit are the same, so the
      % endpoint's delay outputs are the values ob_delay_output would return.
      if (isempty (shared))
        evaluated = evaluate (model, edges, order, program, plan, finish, states, true);
      else
        evaluated = ob_program_eval (program, plan.parameters, model, finish, states, true, [], shared);
      endif
      states = record_delays (model, delays, states, evaluated, finish, 'left', plan);
    endif
  endfor
  if (isempty (plan) || plan.conditional)
    states = refresh_endpoint (model, edges, order, states, end_time, plan);
  endif
endfunction

function plan = runtime_plan (model)
  plan = [];
  if (isfield (model, 'runtime_info'))
    info = model.runtime_info;
    if (isfield (info, 'plan') && isscalar (info) && isfield (info, 'kind') ...
        && strcmp (info.kind, 'octave-blocks-runtime-info-v1'))
      plan = info.plan;
    endif
  endif
endfunction

function program = runtime_program (plan, order)
  % The trusted plan's evaluation program, as ob_runtime_eval uses it
  % (built for the context's order, which every caller passes).
  program = [];
  if (! isempty (plan) && isfield (plan, 'program')), program = plan.program; endif
endfunction

function current = evaluate (model, edges, order, program, plan, time, states, left_limit)
  % ob_runtime_eval (model, edges, order, time, states, left_limit), through
  % the program when there is one (the same values, fewer interpreted steps).
  if (isempty (program))
    current = ob_runtime_eval (model, edges, order, time, states, left_limit);
  else
    current = ob_program_eval (program, plan.parameters, model, time, states, left_limit, []);
  endif
endfunction

function row = scalar_row (values)
  % Row of the values when every one is a full real double scalar, else [].
  row = [];
  if (all (cellfun ('isclass', values, 'double')) && all (cellfun ('prodofsize', values) == 1))
    row = [values{:}];
    if (issparse (row) || ! isreal (row)), row = []; endif
  endif
endfunction

function [states, endpoint] = packed_rk4 (model, program, parameters, states, ids, routes, packed, initial, begin, finish, h)
  % The flat RK4 branch for scalar double states and a prepared program,
  % in one call: the same stage times, stage states and arithmetic, with the
  % evaluations made through ob_program_eval and flat_derivatives' fast
  % check inlined.  A stage whose derivatives are not all finite real full
  % double scalars takes flat_derivatives and flat_stage themselves, which
  % report the same first error or continue with the cell arithmetic.
  % ENDPOINT is the last stage's evaluation (at FINISH, left limit true).
  % The k3 evaluation reuses k2's Transport Delay outputs: the same time
  % expression and left limit, and its stage differs from k2's only at the
  % integrator ids, so every delay history is the same.
  if (isempty (initial))
    initial = ob_program_eval (program, parameters, model, begin, states, false, []);
  endif
  k1 = initial(routes);
  v1 = [];
  if (all (cellfun ('isclass', k1, 'double')) && all (cellfun ('prodofsize', k1) == 1))
    v1 = [k1{:}];
    if (issparse (v1) || ! isreal (v1) || ! all (isfinite (v1))), v1 = []; endif
  endif
  if (isempty (v1))
    [k1, v1] = flat_derivatives (initial, ids, routes, true);
    stage = flat_stage (states, ids, packed, k1, v1, h / 2);
  else
    stage = states; stage(ids) = num2cell (packed + h / 2 * v1);
  endif
  middle = ob_program_eval (program, parameters, model, begin + h / 2, stage, false, []);
  k2 = middle(routes);
  v2 = [];
  if (all (cellfun ('isclass', k2, 'double')) && all (cellfun ('prodofsize', k2) == 1))
    v2 = [k2{:}];
    if (issparse (v2) || ! isreal (v2) || ! all (isfinite (v2))), v2 = []; endif
  endif
  if (isempty (v2))
    [k2, v2] = flat_derivatives (middle, ids, routes, true);
    stage = flat_stage (states, ids, packed, k2, v2, h / 2);
  else
    stage = states; stage(ids) = num2cell (packed + h / 2 * v2);
  endif
  middle = ob_program_eval (program, parameters, model, begin + h / 2, stage, false, [], middle);
  k3 = middle(routes);
  v3 = [];
  if (all (cellfun ('isclass', k3, 'double')) && all (cellfun ('prodofsize', k3) == 1))
    v3 = [k3{:}];
    if (issparse (v3) || ! isreal (v3) || ! all (isfinite (v3))), v3 = []; endif
  endif
  if (isempty (v3))
    [k3, v3] = flat_derivatives (middle, ids, routes, true);
    stage = flat_stage (states, ids, packed, k3, v3, h);
  else
    stage = states; stage(ids) = num2cell (packed + h * v3);
  endif
  endpoint = ob_program_eval (program, parameters, model, finish, stage, true, []);
  k4 = endpoint(routes);
  v4 = [];
  if (all (cellfun ('isclass', k4, 'double')) && all (cellfun ('prodofsize', k4) == 1))
    v4 = [k4{:}];
    if (issparse (v4) || ! isreal (v4) || ! all (isfinite (v4))), v4 = []; endif
  endif
  if (isempty (v4)), [k4, v4] = flat_derivatives (endpoint, ids, routes, true); endif
  if (! isempty (v1) && ! isempty (v2) && ! isempty (v3) && ! isempty (v4))
    states(ids) = num2cell (packed + h / 6 * (v1 + 2*v2 + 2*v3 + v4));
  else
    for j = 1:numel (ids)
      value = states{ids(j)};
      value += h / 6 * (k1{j} + 2*k2{j} + 2*k3{j} + k4{j});
      states{ids(j)} = value;
    endfor
  endif
endfunction

function [states, endpoint] = packed_fixed_step (solver, model, program, parameters, states, ids, routes, packed, initial, begin, finish, h)
  % Packed scalar-double fast path for flat fixed-step ode1, ode2, and ode3
  % with a prepared program (same stage times, arithmetic, and error checks
  % as the generic fixed-step branches).  ENDPOINT is returned for solvers
  % whose final stage evaluates at FINISH with left_limit true (ode2) so
  % Transport Delay recording can reuse its delay outputs.
  endpoint = [];
  if (isempty (initial))
    initial = ob_program_eval (program, parameters, model, begin, states, false, []);
  endif
  [k1, v1] = flat_derivatives (initial, ids, routes, true);
  if (strcmp (solver, 'ode1'))
    if (! isempty (v1))
      states(ids) = num2cell (packed + h * v1);
    else
      for j = 1:numel (ids)
        states{ids(j)} += h * k1{j};
      endfor
    endif
  elseif (strcmp (solver, 'ode2'))
    stage = flat_stage (states, ids, packed, k1, v1, h);
    endpoint = ob_program_eval (program, parameters, model, finish, stage, true, []);
    [k2, v2] = flat_derivatives (endpoint, ids, routes, true);
    if (! isempty (v1) && ! isempty (v2))
      states(ids) = num2cell (packed + h / 2 * (v1 + v2));
    else
      for j = 1:numel (ids)
        states{ids(j)} += h / 2 * (k1{j} + k2{j});
      endfor
    endif
  else
    stage = flat_stage (states, ids, packed, k1, v1, h / 2);
    middle = ob_program_eval (program, parameters, model, begin + h / 2, stage, false, []);
    [k2, v2] = flat_derivatives (middle, ids, routes, true);
    stage = flat_stage (states, ids, packed, k2, v2, 3 * h / 4);
    middle = ob_program_eval (program, parameters, model, begin + 3 * h / 4, stage, false, []);
    [k3, v3] = flat_derivatives (middle, ids, routes, true);
    if (! isempty (v1) && ! isempty (v2) && ! isempty (v3))
      states(ids) = num2cell (packed + h * (2*v1 + 3*v2 + 4*v3) / 9);
    else
      for j = 1:numel (ids)
        states{ids(j)} += h * (2*k1{j} + 3*k2{j} + 4*k3{j}) / 9;
      endfor
    endif
  endif
endfunction

function [states, endpoint] = packed_ode5 (model, program, parameters, states, ids, routes, packed, initial, begin, finish, h)
  % Packed scalar-double fast path for flat fixed-step ode5 (Dormand-Prince
  % 5th-order, 6 stages) with a prepared program.
  if (isempty (initial))
    initial = ob_program_eval (program, parameters, model, begin, states, false, []);
  endif
  [k1, v1] = flat_derivatives (initial, ids, routes, true);
  stage = flat_stage (states, ids, packed, k1, v1, h / 5);
  middle = ob_program_eval (program, parameters, model, begin + h / 5, stage, false, []);
  [k2, v2] = flat_derivatives (middle, ids, routes, true);
  if (! isempty (v1) && ! isempty (v2))
    stage = states; stage(ids) = num2cell (packed + h * (3/40 * v1 + 9/40 * v2));
  else
    stage = states;
    for j = 1:numel (ids)
      stage{ids(j)} = states{ids(j)} + h * (3/40 * k1{j} + 9/40 * k2{j});
    endfor
  endif
  middle = ob_program_eval (program, parameters, model, begin + 3 * h / 10, stage, false, []);
  [k3, v3] = flat_derivatives (middle, ids, routes, true);
  if (! isempty (v1) && ! isempty (v2) && ! isempty (v3))
    stage = states; stage(ids) = num2cell (packed + h * (44/45 * v1 - 56/15 * v2 + 32/9 * v3));
  else
    stage = states;
    for j = 1:numel (ids)
      stage{ids(j)} = states{ids(j)} + h * (44/45 * k1{j} - 56/15 * k2{j} + 32/9 * k3{j});
    endfor
  endif
  middle = ob_program_eval (program, parameters, model, begin + 4 * h / 5, stage, false, []);
  [k4, v4] = flat_derivatives (middle, ids, routes, true);
  if (! isempty (v1) && ! isempty (v2) && ! isempty (v3) && ! isempty (v4))
    stage = states; stage(ids) = num2cell (packed + h * (19372/6561 * v1 - 25360/2187 * v2 + 64448/6561 * v3 - 212/729 * v4));
  else
    stage = states;
    for j = 1:numel (ids)
      stage{ids(j)} = states{ids(j)} + h * (19372/6561 * k1{j} - 25360/2187 * k2{j} + 64448/6561 * k3{j} - 212/729 * k4{j});
    endfor
  endif
  middle = ob_program_eval (program, parameters, model, begin + 8 * h / 9, stage, false, []);
  [k5, v5] = flat_derivatives (middle, ids, routes, true);
  if (! isempty (v1) && ! isempty (v2) && ! isempty (v3) && ! isempty (v4) && ! isempty (v5))
    stage = states; stage(ids) = num2cell (packed + h * (9017/3168 * v1 - 355/33 * v2 + 46732/5247 * v3 + 49/176 * v4 - 5103/18656 * v5));
  else
    stage = states;
    for j = 1:numel (ids)
      stage{ids(j)} = states{ids(j)} + h * (9017/3168 * k1{j} - 355/33 * k2{j} + 46732/5247 * k3{j} + 49/176 * k4{j} - 5103/18656 * k5{j});
    endfor
  endif
  endpoint = ob_program_eval (program, parameters, model, finish, stage, true, []);
  [k6, v6] = flat_derivatives (endpoint, ids, routes, true);
  if (! isempty (v1) && ! isempty (v3) && ! isempty (v4) && ! isempty (v5) && ! isempty (v6))
    states(ids) = num2cell (packed + h * (35/384 * v1 + 500/1113 * v3 + 125/192 * v4 - 2187/6784 * v5 + 11/84 * v6));
  else
    for j = 1:numel (ids)
      states{ids(j)} += h * (35/384 * k1{j} + 500/1113 * k3{j} + 125/192 * k4{j} - 2187/6784 * k5{j} + 11/84 * k6{j});
    endfor
  endif
endfunction

function [k, row] = flat_derivatives (current, ids, routes, scalar)
  % Derivatives of flat, unlimited integrators.  row packs them when all are
  % finite full real double scalars and every state is scalar (the caller's
  % scalar flag, or a check here); otherwise the per-integrator checks run
  % and report the first failure, as derivatives () does.
  k = current(routes);
  % scalar_row (k), inlined: this runs at every solver stage.
  if ((scalar || all (cellfun ('prodofsize', current(ids)) == 1)) ...
      && all (cellfun ('isclass', k, 'double')) && all (cellfun ('prodofsize', k) == 1))
    row = [k{:}];
    if (! issparse (row) && isreal (row) && all (isfinite (row))), return; endif
  endif
  row = [];
  for j = 1:numel (ids)
    value = k{j};
    if (! isnumeric (value) || ! isreal (value) ...
        || ! size_equal (value, current{ids(j)}) ...
        || any (! isfinite (value(:))))
      error ("ob_run: Integrator block %s derivative must be finite, real, and match its state shape", ...
             strtrim (sprintf ('%d ', ids(j))));
    endif
  endfor
endfunction

function stage = flat_stage (states, ids, packed, k, row, scale)
  stage = states;
  if (! isempty (packed) && ! isempty (row))
    stage(ids) = num2cell (packed + scale * row);
  else
    for j = 1:numel (ids)
      stage{ids(j)} = states{ids(j)} + scale * k{j};
    endfor
  endif
endfunction

function boundaries = delay_boundaries (model, states, delays, boundaries, plan, bound)
  % Delayed discontinuities become segment boundaries, and no segment is
  % longer than the shortest delay.  Solver stages then read only recorded
  % history: time - delay never passes the segment's start.
  begin = boundaries(1); finish = boundaries(end);
  shortest = bound;
  added = false;
  for id = delays
    if (isempty (plan)), params = ob_runtime_parameters (model, id);
    else
      params = plan.parameters{id};
      if (! isstruct (params)), params = ob_block_parameters (model.blocks(id)); endif
    endif
    % A major-step delay uses extrapolation when the delay is shorter
    % than a hit interval. Native models retain delay-bounded subdivision.
    if ((isfield (model, 'simulink_ode4') && model.simulink_ode4) || isfield (model, 'simulink_major_delay')), continue; endif
    shortest = min (shortest, params.delay);
    jumps = ob_transport_delay('jumps', params, states{id}, begin, finish, boundaries);
    added = added || ! isempty (jumps);
    boundaries = [boundaries jumps];
  endfor
  % The incoming boundaries are already sorted and unique.
  if (added), boundaries = unique (boundaries); endif
  chunks = cell (1, numel (boundaries));
  chunks{1} = boundaries(1);
  for k = 2:numel (boundaries)
    gap = boundaries(k) - boundaries(k-1);
    pieces = ceil (gap / shortest * (1 - 4*eps));
    if (pieces > 1)
      if (pieces > 1e6)
        error ('ob_run: Transport Delay of %.17g needs more than 1e6 segments per output interval', shortest);
      endif
      chunks{k} = [boundaries(k-1) + (1:pieces-1) * (gap / pieces), boundaries(k)];
    else
      chunks{k} = boundaries(k);
    endif
  endfor
  boundaries = [chunks{:}];
endfunction

function states = record_delays (model, delays, states, current, time, side, plan)
  if (! isempty (plan))
    % The trusted plan's own source map and parameters, as
    % ob_runtime_parameters would return them.
    for id = delays
      source = plan.sources{id};
      require_inputs (source, 1, 'Transport Delay');
      params = plan.parameters{id};
      if (! isstruct (params)), params = ob_block_parameters (model.blocks(id)); endif
      states{id} = ob_transport_delay ('record', params, states{id}, time, current{source}, side, id);
    endfor
    return;
  endif
  if (isfield (model, 'runtime_info') && isfield (model.runtime_info, 'sources'))
    sources = model.runtime_info.sources;
  else
    sources = [];
  endif
  for id = delays
    if (iscell (sources)), source = sources{id};
    else
      ordered = sortrows (ob_edges (model), [3 4]);
      source = ordered(ordered(:, 3) == id, 1);
    endif
    require_inputs (source, 1, 'Transport Delay');
    params = ob_runtime_parameters (model, id);
    states{id} = ob_transport_delay ('record', params, states{id}, time, current{source}, side, id);
  endfor
endfunction

function limits = fixed_limits (model, states, ids, limits)
  % The R2026b fixed-step policy checks limits at each stage. Native
  % models freeze the saturation mask at the beginning of each step.
  if (! (isfield (model,'simulink_ode4') && model.simulink_ode4))
    limits = saturation_at (states, ids, limits);
  endif
endfunction

function limits = saturation_at (states, ids, limits)
  for j = 1:numel (ids)
    if (isempty (limits{j})), continue; endif
    value = get_state (states, ids{j});
    limits{j}.at_upper = value >= limits{j}.upper;
    limits{j}.at_lower = value <= limits{j}.lower;
  endfor
endfunction

function states = clamp_states (states, ids, limits)
  for j = 1:numel (ids)
    if (isempty (limits{j})), continue; endif
    value = get_state (states, ids{j});
    states = put_state (states, ids{j}, min (max (value, limits{j}.lower), limits{j}.upper));
  endfor
endfunction

function states = refresh_endpoint (model, edges, order, states, end_time, plan)
  % Preserve the left-limit child snapshot before a major hit can disable it.
  % Ordinary flat models need no additional evaluation after the solver stages.
  if (isempty (plan)), ids = category_ids(model,'conditional_ids',{'Conditional Subsystem'});
  else ids = plan.conditional_blocks; endif
  for id = ids
    descriptor = ob_runtime_execution (model,id);
    if (states{id}.initialized && states{id}.was_enabled ...
        && descriptor.needs_flow)
      [unused, states] = ob_runtime_eval (model, edges, order, end_time, states, true);
      break;
    endif
  endfor
endfunction

function [routes, limits] = derivative_routes (model, edges, ids, states, plan)
  routes = zeros (1, numel(ids));
  limits = cell (1, numel(ids));
  if (! isempty (plan) && all (cellfun ('numel', ids) == 1))
    % Flat Integrators (no Limited Integrator) with one input each: routes
    % are their sources, read from the plan's own trusted source map.
    flat_ids = [ids{:}];
    if (! any (plan.codes(flat_ids) == 19))
      sources = plan.sources(flat_ids);
      if (all (cellfun ('numel', sources) == 1))
        routes(:) = [sources{:}];
        return;
      endif
    endif
  endif
  % Top-level paths share one cache check rather than one per integrator.
  top_sources = has_sources (model);
  for j = 1:numel(ids)
    path = ids{j};
    if (numel (path) == 1)
      id = path; local_model = model;
      if (top_sources), sources = model.runtime_info.sources{id};
      else sources = edges(edges(:,2)==id,1); endif
      if (isempty (plan)), limited = strcmp (model.blocks(id).type, 'Limited Integrator');
      else limited = plan.codes(id) == 19; endif
    else
      local_model = model; local_edges = edges; local_states = states;
      for core = path(1:end-1)
        child = local_states{core}.child;
        local_model = child.model; local_edges = child.edges; local_states = child.states;
      endfor
      id = path(end);
      if (has_sources(local_model))
        sources = local_model.runtime_info.sources{id};
      else
        sources = local_edges(local_edges(:,2)==id,1);
      endif
      limited = strcmp (local_model.blocks(id).type, 'Limited Integrator');
    endif
    if (limited)
      params = ob_runtime_parameters (local_model, id);
      has_reset = ! strcmp (params.reset, 'none');
      require_inputs (sources, 1 + has_reset, 'Limited Integrator');
      % Both level modes hold the state while the reset signal is nonzero.
      limits{j} = struct ('lower', params.lower, 'upper', params.upper, ...
                          'level', any (strcmp (params.reset, {'level', 'level hold'})), 'reset', 0);
      if (has_reset), limits{j}.reset = sources(2); endif
    else
      require_inputs (sources, 1, 'Integrator');
    endif
    routes(j) = sources(1);
  endfor
endfunction

function k = derivatives (current, integrators, routes, limits)
  k = cell (1, numel (integrators));
  for j = 1:numel (integrators)
    path = integrators{j};
    local_current = current;
    for core = path(1:end-1)
      child = local_current{core}.child;
      local_current = child.current;
    endfor
    id = path(end);
    k{j} = local_current{routes(j)};
    if (! isnumeric (k{j}) || ! isreal (k{j}) ...
        || ! size_equal (k{j}, local_current{id}) ...
        || any (! isfinite (k{j}(:))))
      error ("ob_run: Integrator block %s derivative must be finite, real, and match its state shape", ...
             strtrim (sprintf ('%d ', path)));
    endif
    limit = limits{j};
    if (! isempty (limit))
      % A saturated state stops integrating outward; inward motion resumes
      % immediately.  A nonzero level reset holds the state.
      if (isfield (limit, 'at_upper'))
        at_upper = limit.at_upper; at_lower = limit.at_lower;
      else
        output = local_current{id};
        at_upper = output >= limit.upper; at_lower = output <= limit.lower;
      endif
      outward = (at_upper & k{j} > 0) | (at_lower & k{j} < 0);
      k{j}(outward) = 0;
      if (limit.level)
        signal = local_current{limit.reset};
        if (! isnumeric (signal) || ! isreal (signal) || ! isscalar (signal) || ! isfinite (signal))
          error ('ob_run: Limited Integrator block %s reset must be a finite real scalar', ...
                 strtrim (sprintf ('%d ', path)));
        endif
        if (signal != 0), k{j}(:) = 0; endif
      endif
    endif
  endfor
endfunction

function [states, accepted, times, solution, memory] = adaptive_segment (model, edges, order, ids, routes, limits, states, start_time, end_time, options, program, plan, memory)
  initial = pack_states (states, ids);
  maxstep = min (options.maxstep, end_time - start_time);
  packed_ids = num2cell (1:numel(ids));
  % Flat, unlimited integrators with scalar double states unpack and pack
  % solver vectors directly; the values are the same as the general path's.
  flat_ids = [];
  if (all (cellfun ('numel', ids) == 1) && all (cellfun ('isempty', limits)) ...
      && ! isempty (scalar_row (states([ids{:}]))))
    flat_ids = [ids{:}];
  endif
  left_boundary = end_time;
  mesh = isfield (memory, 'mesh_bound');
  stiff_mesh = mesh && strcmp (options.solver,'ode15s');
  flow_model = model;
  if (stiff_mesh)
    % Keep the final sample at its timestamp, then start the outgoing
    % flow at zero. The scheduler already split the interval there.
    for port = 1:numel (model.inputs)
      signal = model.inputs{port};
      if (isfield (signal,'zero_after') && start_time >= signal.t(end))
        flow_model.inputs{port}.flow_read = true;
      endif
    endfor
  endif
  if (mesh && ! stiff_mesh && ! isempty (model.inputs))
    % Evaluate workspace tables at the trial stage, including the final
    % timestamp. Periodic holds still commit only at scheduler hits.
    left_boundary = Inf;
  endif
  rhs = @(time, y) adaptive_rhs (time, y, flow_model, edges, order, ids, routes, limits, packed_ids, states, left_boundary, flat_ids, program, plan);
  if (mesh)
    if (isempty (ids))
      % A disabled plant can leave no active states. Advance the adaptive
      % clock with zero slope, without committing any dormant child state.
      initial = 0;
      rhs = @(time, y) 0;
    endif
    maxstep = min (maxstep,memory.mesh_bound);
  endif
  if (mesh && ! stiff_mesh)
    if (isempty (plan) || plan.conditional)
      if (isfield (memory,'single_step') && (! isfield (memory,'paths') || ! isequal (memory.paths, ids)))
        memory = delay_scales (memory, ids, states, initial, options);
      elseif (isfield (memory,'paths') && ! isequal (memory.paths, ids))
        % The packed vector can change length or refer to a different body.
        % Keep the proposed step but rebuild the error weights for this set.
        memory.adaptive.scale = max (abs (initial), options.abstol / options.reltol);
      endif
      memory.paths = ids;
    endif
    watching = isfield (memory,'guard_ids') && ! isempty (memory.guard_ids);
    delayed_body = isfield (memory,'single_step') && (isempty (plan) || plan.conditional);
    if (delayed_body)
      % Commit error weights from the post-hit state. A reset can replace
      % the candidate endpoint before the next step begins.
      committed_scale = max (memory.adaptive.scale, abs (initial));
      memory.adaptive.scale = committed_scale;
    endif
    if (watching)
      guards = memory.guard_ids;
      memory.adaptive.guard = @(t,y) control_signs (model, edges, order, program, plan, ...
                                                     t, states, ids, y, guards);
      memory.adaptive.turns = guard_turns (model, plan, order, states, ids, guards);
    endif
    [times, solution, memory.adaptive] = ob_dormand_prince (rhs, start_time, end_time, initial, ...
      options.reltol, options.abstol, memory.mesh_bound, [], memory.adaptive, options.solver);
    if (delayed_body), memory.adaptive.scale = committed_scale; endif
    if (isfield (memory,'single_step')), end_time = times(end); endif
    if (watching)
      memory.adaptive = rmfield (memory.adaptive, {'guard','turns'});
      if (memory.adaptive.crossed), end_time = times(end); endif
    endif
  elseif (isfield (model, 'simulink_level45'))
    control = struct ();
    if (isfield (memory, 'adaptive')), control = memory.adaptive; endif
    params = ob_runtime_parameters (model, ids{1});
    control.initial = params.initial(:);
    control.gate = @(t) level_gate (model, edges, order, states, t, limits{1}.reset);
    [times, solution, control] = ob_dormand_prince (rhs, start_time, end_time, initial, ...
      options.reltol, options.abstol, min (maxstep, model.simulink_level45), [], control);
    memory.adaptive = rmfield (control, {'gate', 'initial'});
  elseif (isfield (model, 'simulink_delay45'))
    % Persist step-size control in the first delay's run-local history.
    id = find (strcmp ({model.blocks.type}, 'Transport Delay'), 1);
    control = struct ();
    if (isfield (states{id}, 'control')), control = states{id}.control; endif
    % Land on the requested hit even if rounding leaves a tiny remainder.
    % Otherwise that remainder seeds the next trial and alters history.
    control.align_hits = true;
    [times, solution, control] = ob_dormand_prince (rhs, start_time, end_time, initial, ...
      options.reltol, options.abstol, min (maxstep, model.simulink_delay45), [], control, options.solver);
    states{id}.control = control;
  elseif (lean_ode45 (options, maxstep))
    [times, solution] = ob_dormand_prince (rhs, start_time, end_time, initial, ...
                                           options.reltol, options.abstol, maxstep, [], [], options.solver);
  else
    settings = ob_ode_settings ("RelTol", options.reltol, "AbsTol", options.abstol, ...
                                "MaxStep", maxstep, "Refine", 1);
    if (strcmp (options.solver, "ode15s"))
      ob_ode15s_available (true);
      settings = ob_ode_settings (settings, "InitialSlope", rhs(start_time, initial));
    endif
    % IDA rejects endpoints separated by only a few ulps at a large
    % origin. Keep the solver, the physical RHS times and the jump intact.
    duration = end_time - start_time;
    if (stiff_mesh && isfield (memory,'guard_ids') && ! isempty (memory.guard_ids))
      guards = memory.guard_ids;
      guard = @(t,y) control_signs (model, edges, order, program, plan, ...
                                    t, states, ids, y, guards);
      turns = guard_turns (model, plan, order, states, ids, guards);
      [times, solution, crossed] = ob_stiff_crossing (rhs, start_time, end_time, ...
                                                    initial, settings, guard, turns);
      if (crossed), end_time = times(end); endif
    elseif (strcmp (options.solver, "ode15s") ...
        && duration <= 1024 * eps (1) * max (abs ([start_time end_time])))
      [elapsed, solution] = ode15s (@(s,y) rhs (start_time + s, y), [0 duration], initial, settings);
      times = start_time + elapsed;
    else
      [times, solution] = feval (options.solver, rhs, [start_time end_time], initial, settings);
    endif
  endif
  endpoint_tolerance = 8 * eps (1) * max ([realmin() abs(start_time) abs(end_time)]);
  if (numel (times) < 2 || ! isfinite (times(end)) || times(end) <= start_time ...
      || abs (times(end) - end_time) > endpoint_tolerance ...
      || any (! isfinite (solution(end, :))))
    error ("ob_run: %s failed to reach time %.17g with finite states", options.solver, end_time);
  endif
  if (mesh)
    % IDA can return repeated times after translating very short spans.
    points = find (times > start_time & times < end_time & [diff(times) > 0; true]);
    memory.times = times(points);
    memory.values = cell (numel (points), numel (states));
    for j = 1:numel (points)
      frame = unpack_states (solution(points(j),:)', states, ids);
      memory.values(j,:) = evaluate (model, edges, order, program, plan, memory.times(j), frame, false);
    endfor
  endif
  states = clamp_states (unpack_states (solution(end, :)', states, ids), ids, limits);
  accepted = numel (times) - 1;
endfunction

function callback = guard_turns (model, plan, order, states, ids, groups)
  callbacks = {};
  for group = groups
    f = local_turns (model, plan, order, states, ids, group);
    if (! isempty (f)), callbacks{end+1} = f; endif
  endfor
  callback = [];
  if (numel (callbacks) == 1)
    callback = callbacks{1};
  elseif (! isempty (callbacks))
    callback = @(t,h,x,d) merged_turns (callbacks,t,h,x,d);
  endif
endfunction

function turns = merged_turns (callbacks,t,h,x,d)
  turns = [];
  for f = callbacks
    turns = [turns f{1}(t,h,x,d)];
  endfor
  % A 0-by-1 array would run the solver's column loop once with z=[].
  turns = reshape (unique (turns), 1, []);
endfunction

function callback = local_turns (model, plan, order, states, ids, group)
  % Extract only the scalar arithmetic feeding the watched ports. The
  % active state vector can be repacked when a subsystem changes mode.
  callback = [];
  if (isempty (plan)), return; endif
  % Build a read-only graph for this control and its ancestors. Each
  % child input aliases the parent wire, not the single-row sample
  % stored in the child runtime at the previous major hit.
  blocks = model.blocks; sources = plan.sources; frame = states;
  bases = 0;
  for core = group.prefix
    inputs = sources{bases(end)+core};
    child = frame{core}.child;
    layout = runtime_plan (child.model);
    if (isempty (layout)), return; endif
    base = numel (blocks); bases(end+1) = base;
    blocks = [blocks child.model.blocks];
    order = [order(:)' base+child.order(:)'];
    for j = 1:numel (child.model.blocks)
      if (strcmp (blocks(base+j).type,'External Input'))
        blocks(base+j).type = 'Inport';
        sources{base+j} = inputs(blocks(base+j).value);
      else
        sources{base+j} = base+layout.sources{j};
      endif
    endfor
    frame = child.states;
  endfor
  guards = bases(end)+group.ids;
  needed = false (1,numel (blocks)); needed(guards) = true;
  tables = [];
  slots = zeros (size (needed)); offset = 0;
  for path = ids
    width = numel (get_state (states,path{1}));
    depth = numel (path{1});
    if (width == 1 && depth <= numel (bases) ...
        && all (path{1}(1:end-1) == group.prefix(1:depth-1)))
      slots(bases(depth)+path{1}(end)) = offset+1;
    endif
    offset += width;
  endfor
  for id = fliplr (order(:)')
    if (! needed(id)), continue; endif
    block = blocks(id);
    switch block.type
      case 'Integrator'
        if (! slots(id)), return; endif
      case 'Time'
        continue;
      case 'External Input'
        tables(end+1) = id;
        blocks(id).value = model.inputs{block.value};
      case 'Transport Delay'
        % Watch the committed history, including the initial-output jump.
        if (id > numel (states) || columns (states{id}.u) != 1), return; endif
        params = ob_runtime_parameters (model,id);
        tables(end+1) = id;
        blocks(id).value = struct ('method','delay','params',params, ...
          'history',states{id},'t',states{id}.t);
      case 'Constant'
        if (! isscalar (block.value)), return; endif
      case {'Gain','Product','Sum','Inport','Outport','Function'}
        if (strcmp (block.type,'Gain') && ! isscalar (block.value)), return; endif
        if (strcmp (block.type,'Function') && ! strcmp (block.name,'times')), return; endif
        needed(sources{id}) = true;
      otherwise
        return;
    endswitch
  endfor
  steps = order(needed(order));
  callback = @(t,h,x,d) ob_guard_turns (blocks, sources, steps, slots, guards, tables, t,h,x,d);
endfunction

function signs = control_signs (model, edges, order, program, plan, t, states, ids, y, guards)
  frame = unpack_states (y, states, ids);
  values = evaluate (model, edges, order, program, plan, t, frame, false);
  signs = [];
  for group = guards
    local = values;
    for core = group.prefix
      local = local{core}.child.current;
    endfor
    signs = [signs sign([local{group.ids}])];
  endfor
endfunction

function yes = level_gate (model, edges, order, states, t, source)
  current = ob_runtime_eval (model, edges, order, t, states);
  yes = current{source} != 0;
endfunction

function yes = lean_ode45 (options, maxstep)
  % ob_dormand_prince (Octave 11.3's ode45 algorithm, which C export also
  % uses) runs for double tolerances and step bounds on every Octave
  % version; other classes keep ode45's own validation and arithmetic.
  yes = any (strcmp (options.solver, {"ode45", "ode23"})) && isa (options.reltol, "double") ...
        && isa (options.abstol, "double") && isa (maxstep, "double");
endfunction

function value = adaptive_rhs (time, y, model, edges, order, ids, routes, limits, packed_ids, template, end_time, flat_ids, program, plan)
  if (isempty (flat_ids))
    states = unpack_states (y, template, ids);
  else
    states = template;
    states(flat_ids) = num2cell (y);
  endif
  % Adaptive step accumulation can overshoot its requested endpoint by an ulp.
  % Keep every such stage on the left side of this segment's discontinuity.
  left_limit = time >= end_time;
  if (left_limit), time = end_time; endif
  % At a shifted clock hit the command solver sees the committed right
  % sample, even in an endpoint stage. The original history boundary
  % still uses InitialOutput, as handled by ob_delay_output.
  if (left_limit && isfield (model,'simulink_delay45')), left_limit = false; endif
  % evaluate (), inlined: this runs at every adaptive stage.
  if (isempty (program))
    current = ob_runtime_eval (model, edges, order, time, states, left_limit);
  else
    current = ob_program_eval (program, plan.parameters, model, time, states, left_limit, []);
  endif
  if (isempty (flat_ids))
    k = derivatives (current, ids, routes, limits);
  else
    [k, row] = flat_derivatives (current, flat_ids, routes, true);
    if (! isempty (row)), value = row.'; return; endif
  endif
  value = pack_states (k, packed_ids);
endfunction

function memory = delay_scales (memory, ids, states, initial, options)
  % A gate changes the packed vector. Keep error scales by full state
  % path so a sleeping subsystem cannot shift another state's weights.
  if (! isfield (memory,'paths'))
    memory.saved_scales = struct ();
  else
    offset = 0;
    for k = 1:numel (memory.paths)
      key = sprintf ('x%d_',memory.paths{k});
      width = memory.widths(k);
      memory.saved_scales.(key) = memory.adaptive.scale(offset+(1:width));
      offset += width;
    endfor
  endif
  memory.widths = zeros (size (ids));
  scale = max (abs (initial), options.abstol / options.reltol);
  offset = 0;
  for k = 1:numel (ids)
    key = sprintf ('x%d_',ids{k});
    width = numel (get_state (states,ids{k}));
    memory.widths(k) = width;
    if (isfield (memory.saved_scales,key) && numel (memory.saved_scales.(key)) == width)
      range = offset+(1:width);
      scale(range) = max (scale(range), memory.saved_scales.(key));
    endif
    offset += width;
  endfor
  memory.adaptive.scale = scale;
endfunction

function y = pack_states (states, ids)
  % Flat scalar paths (models without nested continuous subsystems) read the
  % states directly; full double scalars concatenate without conversion.
  if (all (cellfun ('numel', ids) == 1))
    values = states([ids{:}]);
    if (all (cellfun ('isclass', values, 'double')) && all (cellfun ('prodofsize', values) == 1))
      y = [values{:}].';
      return;
    endif
    parts = cellfun (@(s) double(s(:)), values, 'UniformOutput', false);
  else
    parts = cell (numel(ids), 1);
    for j = 1:numel(ids)
      value = get_state (states, ids{j});
      parts{j} = double(value(:));
    endfor
  endif
  y = vertcat (parts{:});
endfunction

function states = unpack_states (y, states, ids)
  offset = 0;
  for path = ids
    value = get_state (states, path{1}); count = numel (value);
    value = reshape (y(offset + (1:count)), size (value));
    states = put_state (states, path{1}, value);
    offset += count;
  endfor
endfunction

function next = set_integrator_states (states, ids, k, scale)
  next = states;
  for j = 1:numel (ids)
    next = put_state (next, ids{j}, get_state (states, ids{j}) + scale * k{j});
  endfor
endfunction

function value = get_state (states, path)
  if (numel (path) == 1), value = states{path(1)};
  else value = get_state (states{path(1)}.child.states, path(2:end)); endif
endfunction

function states = put_state (states, path, value)
  if (numel (path) == 1), states{path(1)} = value;
  else
    states{path(1)}.child.states = put_state (states{path(1)}.child.states, path(2:end), value);
  endif
endfunction

function boundaries = enabled_boundaries (model, states, begin, finish)
  boundaries = [];
  plan = runtime_plan (model);
  if (isempty (plan)), ids = category_ids(model,'boundary_ids',{'Step','Conditional Subsystem'});
  else ids = plan.boundary_blocks; endif
  for id = ids
    block = model.blocks(id);
    if (strcmp (block.type, 'Step'))
      if (isfield (model, 'simulink_level45')), continue; endif
      % A fixed-step Simulink solver samples an off-grid Step at its
      % RK stages. Preserve the native subdivision in conditional graphs.
      if (isfield (model, 'simulink_ode4') && model.simulink_ode4 ...
          && ! any (ismember ({model.blocks.type}, {'Conditional Subsystem', 'Multiple Function'})))
        continue;
      endif
      event = block.value(1);
      if (event > begin && event < finish), boundaries(end + 1) = event; endif
    elseif (strcmp (block.type, 'Conditional Subsystem'))
      state = states{id};
      descriptor = ob_runtime_execution (model,id);
      options = descriptor.options;
      if (state.initialized && state.was_enabled && (strcmp (options.mode, 'enabled') || ob_is_resettable_mode (options.mode)))
        boundaries = [boundaries enabled_boundaries(state.child.model, state.child.states, begin, finish)];
      endif
    endif
  endfor
endfunction

function yes = has_sources (model)
  yes = isfield(model,'runtime_info') && isstruct(model.runtime_info) && isscalar(model.runtime_info) ...
        && all(isfield(model.runtime_info,{'kind','sources'})) ...
        && ischar(model.runtime_info.kind) && strcmp(model.runtime_info.kind,'octave-blocks-runtime-info-v1') ...
        && iscell(model.runtime_info.sources) && numel(model.runtime_info.sources)==numel(model.blocks);
endfunction

function ids = category_ids (model, field, types)
  if (isfield(model,'runtime_info'))
    info = model.runtime_info;
    if (isstruct(info) && isscalar(info) && all(isfield(info,{'kind',field})) ...
        && ischar(info.kind) && strcmp(info.kind,'octave-blocks-runtime-info-v1'))
      candidate = info.(field);
      if (isnumeric(candidate) && isreal(candidate) && ndims(candidate)==2 && rows(candidate)==1 ...
          && all(isfinite(candidate)) && all(candidate==fix(candidate)) ...
          && all(candidate>=1 & candidate<=numel(model.blocks)) && all(diff(candidate)>0))
        ids = candidate; return;
      endif
    endif
  endif
  ids = reshape (find (ismember({model.blocks.type},types)), 1, []);
endfunction

function require_inputs (inputs, count, type)
  if (numel (inputs) != count)
    error ("ob_run: %s needs %d input(s); got %d", type, count, numel (inputs));
  endif
endfunction
