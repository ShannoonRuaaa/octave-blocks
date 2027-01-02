function model = ob_pid_controller (P = 1, I = 0, D = 0, N = 100, options = struct ())
% OB_PID_CONTROLLER  Build a Simulink-style continuous or discrete PID controller.
%   model = ob_pid_controller ()
%   model = ob_pid_controller (P, I, D)
%   model = ob_pid_controller (P, I, D, N, options)
%
%   Returns a virtual subsystem compatible with ob_run (rk4, ode45,
%   ode15s), zero-crossing detection, save/load, the Qt editor, and strict
%   C99 ob_codegen.
%
%   Parallel form (default):
%       u_unsat(s) = P*e + I*(1/s)*e + D*(N / (1 + N/s))*e
%   Ideal form (options.form = 'ideal'):
%       u_unsat(s) = P*(e + I*(1/s)*e + D*(N / (1 + N/s))*e)
%
%   OPTIONS fields (all optional):
%     form      : 'parallel' (default) or 'ideal'
%     domain    : 'continuous' (default) or 'discrete'
%     Ts        : positive discrete sample period (default 0.1 when discrete)
%                 or -1 to inherit the scheduler interval in R2026b mode
%     offset    : nonnegative discrete sample offset (default 0)
%     x0_i      : initial integrator state (default 0)
%     x0_d      : initial derivative filter state (default 0), for the
%                 other filter methods in the units of forward Euler
%     limits    : [] (unlimited, default) or [lower upper] output saturation
%     Kb        : back-calculation anti-windup gain (default 0; active when
%                 limits is nonempty and I != 0)
%     clamp     : true stops the integrator while the output exceeds the
%                 limits and the integrator input pushes it further out;
%                 Kb is then not used (default false)
%     keep_states : true keeps an integrator or filter whose gain is zero
%                 when its initial state is not, accepts vector initial
%                 states, and outputs zero before the first sample hit
%                 (default false)
%     integrator_method, filter_method : 'forward euler' (default), 'backward
%                 euler' or 'trapezoidal', for a discrete controller
%     use_filter: false uses the unfiltered backward difference of D*e in a
%                 discrete controller; x0_d is then the previous value of
%                 D*e/Ts and N is not used (default true)
%     external_reset : 'none' (default), 'rising', 'falling', 'either' or
%                 'level'; adds an Inport whose signal returns the states
%                 to their initial values
%     tracking  : true adds a last Inport TR and feeds Kt*(TR - u) to the
%                 integrator, so that u follows TR (default false)
%     Kt        : tracking gain (default 1)
%     two_dof   : false (default, 1 Inport: error e) or true (2 Inports:
%                 reference r on port 1, measurement y on port 2)
%     b         : proportional setpoint weight for 2-DOF (default 1)
%     c         : derivative setpoint weight for 2-DOF (default 1)
%
%   Inputs:
%     P        proportional gain (default 1)
%     I        integral gain (default 0, no integrator)
%     D        derivative gain (default 0, no derivative branch)
%     N        derivative filter coefficient (default 100; must be
%              positive when D != 0)
%     options  scalar struct with any of the OPTIONS fields above
%              (default struct (): parallel, continuous, unlimited, 1-DOF)
%   P, I, D, N and the numeric options are finite real scalars.  In the
%   discrete domain the integrator and filter states are Discrete
%   Integrator blocks and the output is sampled at [Ts offset].
%
%   Outputs:
%     model  virtual subsystem model (struct with fields blocks, edges,
%            execution and, when discrete, sample_times) for the value of a
%            Subsystem block: Inport 1 is e (or r and y on Inports 1 and 2
%            with two_dof), Outport 1 is the controller output u.
%
%   Example:
%     % PI control of the plant 1/(s + 1), unity feedback, unit setpoint
%     pid = ob_pid_controller (2, 1, 0);
%     plant = ob_transfer_function (1, [1 1]);
%     m.blocks = struct ('type', {'Step', 'Sum', 'Subsystem', ...
%                                 'Subsystem', 'Gain', 'Scope'}, ...
%                        'value', {[0 0 1], [], pid, plant, -1, []}, ...
%                        'name', {'r', 'e', 'PID', 'Plant', '-y', 'y'}, ...
%                        'x', {0.1, 0.25, 0.45, 0.65, 0.45, 0.9}, ...
%                        'y', {0.5, 0.5, 0.5, 0.5, 0.8, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1; 4 1 6 1; 4 1 5 1; 5 1 2 2];
%     result = ob_run (m, 0:0.1:10);
%     y = ob_scope_data (result, 6);   % settles at 1
%
%     % Forward Euler gives the derivative filter pole 1-N*Ts.
%     % For D != 0 use 0 < N*Ts < 2 (including inherited intervals).
%     % discrete PID with output limits and anti-windup
%     opts = struct ('domain', 'discrete', 'Ts', 0.05, ...
%                    'limits', [-1 1], 'Kb', 1);
%     pid = ob_pid_controller (2, 1, 0.1, 20, opts);
%
%   References:
%     https://www.mathworks.com/help/simulink/slref/discretepidcontroller.html
%     https://www.mathworks.com/help/simulink/slref/discretepidcontroller2dof.html

  if (nargin > 5)
    error ('ob_pid_controller: supply P[, I, D, N, options]');
  endif
  P = valid_scalar (P, 'P');
  I = valid_scalar (I, 'I');
  D = valid_scalar (D, 'D');
  N = valid_scalar (N, 'N');
  cfg = parse_pid_options (options);
  if (cfg.use_filter && D != 0 && N <= 0)
    error ('ob_pid_controller: derivative filter coefficient N must be positive when D != 0');
  endif

  if (strcmp (cfg.form, 'ideal'))
    Ki = P * I;
    Kd = P * D;
  else
    Ki = I;
    Kd = D;
  endif
  Kp = P;
  if (!all(isfinite([Ki Kd])))
    error ('ob_pid_controller: effective gains must remain finite');
  endif

  has_sat = ! isempty (cfg.limits);
  has_track = cfg.tracking && cfg.Kt != 0;
  has_i = (Ki != 0) || has_track ...
          || (cfg.keep_states && (any (cfg.x0_i(:) != 0) || (has_sat && cfg.Kb != 0 && ! cfg.clamp)));
  has_d = (Kd != 0) || (cfg.keep_states && any (cfg.x0_d(:) != 0));
  has_clamp = has_sat && has_i && cfg.clamp;
  has_aw = has_sat && has_i && (cfg.Kb != 0) && ! has_clamp;
  is_disc = strcmp (cfg.domain, 'discrete');
  has_reset = ! strcmp (cfg.external_reset, 'none');
  if (is_disc)
    % Time for which a state's present input already counts in its output.
    ahead_i = cfg.Ts * step_share (cfg.integrator_method);
    ahead_d = cfg.Ts * step_share (cfg.filter_method);
  else
    ahead_i = 0; ahead_d = 0;
  endif

  blocks = struct ('type', {}, 'value', {}, 'name', {}, 'x', {}, 'y', {});
  edges = zeros (0, 4);
  rates = zeros (0, 2);

  function id = add_block (type, value, name, x, y, rate)
    if (nargin < 6), rate = [0 0]; endif
    id = numel (blocks) + 1;
    blocks(id) = struct ('type', type, 'value', value, 'name', name, 'x', x, 'y', y);
    rates(id, :) = rate;
  endfunction

  function wire (src, dst, dst_port)
    if (nargin < 3), dst_port = 1; endif
    edges(end + 1, :) = [src 1 dst dst_port];
  endfunction

  function hit = reset_hit (rule)
    body = struct ('blocks', blocks, 'edges', edges, 'sample_times', rates);
    [body, hit] = ob_reset_hits (body, id_reset, cfg.external_reset, [cfg.Ts cfg.offset], rule);
    blocks = body.blocks; edges = body.edges; rates = body.sample_times;
  endfunction

  function [state, now] = add_state (x0, hit, name, x, y)
    % STATE holds the value of the last hit. NOW is the value to use at
    % this one, which is X0 at a reset.
    state = add_block ('Unit Delay', x0, name, x, y, [cfg.Ts cfg.offset]);
    now = state;
    if (isempty (hit)), return; endif
    value = add_block ('Constant', x0, 'Initial', x-.06, y-.08);
    % Both inputs of a Switch need the shape of the state.
    shape = add_block ('Gain', 0, 'State shape', x-.03, y-.04);
    wire (state, shape, 1);
    start = add_block ('Sum', [], 'Initial state', x, y-.08);
    wire (value, start, 1);
    wire (shape, start, 2);
    now = add_block ('Switch', .5, 'Reset state', x+.03, y);
    wire (start, now, 1);
    wire (hit, now, 2);
    wire (state, now, 3);
  endfunction

  function advance (state, now, slope)
    % The next value of a state from its present one.
    step = add_block ('Gain', cfg.Ts, 'Step', blocks(state).x-.06, blocks(state).y+.05);
    wire (slope, step, 1);
    next = add_block ('Sum', [], 'Next state', blocks(state).x-.03, blocks(state).y+.05);
    wire (now, next, 1);
    wire (step, next, 2);
    wire (next, state, 1);
  endfunction

  function total = add_branches (ids, name)
    total = ids(1);
    for k = 2:numel (ids)
      id_sum = add_block ('Sum', [], name, 0.62+0.08*(k-1), 0.50);
      wire (total, id_sum, 1);
      wire (ids(k), id_sum, 2);
      total = id_sum;
    endfor
  endfunction

  if (cfg.two_dof)
    id_r = add_block ('Inport', 1, 'r', 0.06, 0.70);
    id_y = add_block ('Inport', 2, 'y', 0.06, 0.30);
    id_neg_y = add_block ('Gain', -1, '-y', 0.14, 0.30);
    wire (id_y, id_neg_y, 1);

    % Error signal e = r - y (used by I branch)
    id_e = add_block ('Sum', [], 'e = r - y', 0.22, 0.50);
    wire (id_r, id_e, 1);
    wire (id_neg_y, id_e, 2);

    % Proportional input e_p = b*r - y
    if (cfg.b == 1)
      id_ep = id_e;
    else
      id_br = add_block ('Gain', cfg.b, 'b*r', 0.14, 0.80);
      wire (id_r, id_br, 1);
      id_ep = add_block ('Sum', [], 'b*r - y', 0.22, 0.80);
      wire (id_br, id_ep, 1);
      wire (id_neg_y, id_ep, 2);
    endif

    % Derivative input e_d = c*r - y
    if (cfg.c == 1)
      id_ed = id_e;
    else
      id_cr = add_block ('Gain', cfg.c, 'c*r', 0.14, 0.15);
      wire (id_r, id_cr, 1);
      id_ed = add_block ('Sum', [], 'c*r - y', 0.22, 0.15);
      wire (id_cr, id_ed, 1);
      wire (id_neg_y, id_ed, 2);
    endif
  else
    id_e = add_block ('Inport', 1, 'e', 0.08, 0.50);
    id_ep = id_e;
    id_ed = id_e;
  endif

  % Optional inputs: the reset signal, then the tracking signal
  ports = 1 + cfg.two_dof;
  hit_i = []; hit_d = [];
  if (has_reset)
    ports++;
    id_reset = add_block ('Inport', ports, 'Reset', 0.06, 0.92);
    if (is_disc && has_i), hit_i = reset_hit ('sign'); endif
    if (is_disc && has_d)
      % The forward Euler filter is an integrator; the others are delays.
      if (ahead_d != 0 || ! cfg.use_filter), hit_d = reset_hit ('edge');
      elseif (has_i), hit_d = hit_i;
      else hit_d = reset_hit ('sign'); endif
    endif
  endif
  if (cfg.tracking)
    ports++;
    id_tr = add_block ('Inport', ports, 'TR', 0.06, 0.97);
  endif

  branch_ids = [];

  % Proportional branch
  if (Kp != 0 || (! has_i && ! has_d))
    id_p = add_block ('Gain', Kp, 'P', 0.42, 0.80);
    wire (id_ep, id_p, 1);
    branch_ids(end + 1) = id_p;
  endif
  feedback_ids = branch_ids;

  % Integral branch (with optional tracking and back-calculation anti-windup)
  if (has_i)
    id_ki = add_block ('Gain', Ki, 'I', 0.34, 0.50);
    wire (id_e, id_ki, 1);
    if (is_disc && ! has_reset)
      id_int = add_block ('Discrete Integrator', cfg.x0_i, 'Integrator', 0.56, 0.50, [cfg.Ts cfg.offset]);
      id_int_now = id_int;
    elseif (is_disc)
      [id_int, id_int_now] = add_state (cfg.x0_i, hit_i, 'Integrator', 0.56, 0.50);
    elseif (has_reset)
      id_int = add_block ('Limited Integrator', resettable (cfg.x0_i, cfg.external_reset), 'Integrator', 0.56, 0.50);
      wire (id_reset, id_int, 2);
      id_int_now = id_int;
    else
      id_int = add_block ('Integrator', cfg.x0_i, 'Integrator', 0.56, 0.50);
      id_int_now = id_int;
    endif
    if (has_track)
      id_track_sum = add_block ('Sum', [], 'I + tracking', 0.38, 0.50);
      wire (id_ki, id_track_sum, 1);
      id_ki = id_track_sum;
    endif
    id_slope = id_ki;
    if (has_clamp)
      % The integrator input is zero while (excess * input) is positive.
      id_push = add_block ('Function', [], 'times', 0.40, 0.62);
      wire (id_ki, id_push, 1);
      id_push_neg = add_block ('Gain', -1, 'Clamping', 0.43, 0.62);
      wire (id_push, id_push_neg, 1);
      % Both choices get the shape of the test, which is as wide as the
      % states and can be wider than the input.
      id_zero = add_block ('Gain', 0, 'Clamped', 0.43, 0.42);
      wire (id_push, id_zero, 1);
      id_free = add_block ('Sum', [], 'Not clamped', 0.43, 0.50);
      wire (id_ki, id_free, 1);
      wire (id_zero, id_free, 2);
      id_slope = add_block ('Switch', 0, 'Clamp', 0.47, 0.50);
      wire (id_free, id_slope, 1);
      wire (id_push_neg, id_slope, 2);
      wire (id_zero, id_slope, 3);
    elseif (has_aw)
      id_slope = add_block ('Sum', [], 'I + AW', 0.45, 0.50);
      wire (id_ki, id_slope, 1);
    endif
    if (is_disc && has_reset), advance (id_int, id_int_now, id_slope);
    else wire (id_slope, id_int, 1); endif
    id_i_out = id_int_now;
    if (ahead_i != 0)
      id_ahead = add_block ('Gain', ahead_i, 'Present input', 0.52, 0.42);
      wire (id_slope, id_ahead, 1);
      id_i_out = add_block ('Sum', [], 'Integral', 0.59, 0.46);
      wire (id_int_now, id_i_out, 1);
      wire (id_ahead, id_i_out, 2);
      % The output depends on the integrator input, so the signals fed back
      % to that input use the integral at the last hit, before any reset.
      id_int_now = id_int;
    endif
    branch_ids(end + 1) = id_i_out;
    feedback_ids(end + 1) = id_int_now;
  endif

  if (has_d && cfg.use_filter)
    % Filtered derivative branch:
    %   d_out = N * (Kd * e_d - x_d),   dx_d/dt = d_out
    % When d_out advances x_d within the same hit, solving for d_out
    % divides N by 1 + N*ahead_d.
    id_kd = add_block ('Gain', Kd, 'D', 0.30, 0.20);
    wire (id_ed, id_kd, 1);
    x0_d = cfg.x0_d;
    slope = N / (1 + N * ahead_d);
    if (ahead_d != 0), x0_d = x0_d * cfg.Ts * slope; endif
    if (is_disc && ! has_reset)
      id_xd = add_block ('Discrete Integrator', x0_d, 'Filter State', 0.58, 0.12, [cfg.Ts cfg.offset]);
      id_xd_now = id_xd;
    elseif (is_disc)
      [id_xd, id_xd_now] = add_state (x0_d, hit_d, 'Filter State', 0.58, 0.12);
    elseif (has_reset)
      id_xd = add_block ('Limited Integrator', resettable (x0_d, cfg.external_reset), 'Filter State', 0.58, 0.12);
      wire (id_reset, id_xd, 2);
      id_xd_now = id_xd;
    else
      id_xd = add_block ('Integrator', x0_d, 'Filter State', 0.58, 0.12);
      id_xd_now = id_xd;
    endif
    id_neg_xd = add_block ('Gain', -1, '-x_d', 0.40, 0.12);
    wire (id_xd_now, id_neg_xd, 1);
    id_d_err = add_block ('Sum', [], 'D*e - x_d', 0.46, 0.20);
    wire (id_kd, id_d_err, 1);
    wire (id_neg_xd, id_d_err, 2);
    id_n = add_block ('Gain', slope, 'N', 0.58, 0.24);
    wire (id_d_err, id_n, 1);
    if (is_disc && has_reset), advance (id_xd, id_xd_now, id_n);
    else wire (id_n, id_xd, 1); endif
    branch_ids(end + 1) = id_n;
    feedback_ids(end + 1) = id_n;
    before_first = slope * x0_d;
  elseif (has_d)
    % Backward difference, with the last D*e/Ts as the state.
    id_kd = add_block ('Gain', Kd / cfg.Ts, 'D/Ts', 0.30, 0.20);
    wire (id_ed, id_kd, 1);
    [id_last, id_last_now] = add_state (cfg.x0_d, hit_d, 'Last D*e/Ts', 0.44, 0.12);
    wire (id_kd, id_last, 1);
    id_neg_last = add_block ('Gain', -1, '-last', 0.52, 0.12);
    wire (id_last_now, id_neg_last, 1);
    id_diff = add_block ('Sum', [], 'Difference', 0.58, 0.20);
    wire (id_kd, id_diff, 1);
    wire (id_neg_last, id_diff, 2);
    branch_ids(end + 1) = id_diff;
    feedback_ids(end + 1) = id_diff;
    before_first = cfg.x0_d;
  endif

  % Sum active branches
  id_unsat = add_branches (branch_ids, 'PID Sum');

  % Optional output saturation
  id_out_src = id_unsat;
  if (has_sat)
    id_sat = add_block ('Saturation', cfg.limits, 'Saturation', 0.82, 0.50);
    wire (id_unsat, id_sat, 1);
    id_out_src = id_sat;
  endif

  % Signals fed back to the integrator input
  id_fb = id_unsat;
  id_fb_sat = id_out_src;
  if (ahead_i != 0 && (has_clamp || has_aw || has_track))
    id_fb = add_branches (feedback_ids, 'Feedback Sum');
    id_fb_sat = id_fb;
    if (has_sat && (has_aw || has_track))
      id_fb_sat = add_block ('Saturation', cfg.limits, 'Feedback limit', 0.82, 0.62);
      wire (id_fb, id_fb_sat, 1);
    endif
  endif
  if (has_clamp)
    id_excess = add_block ('Dead Zone', cfg.limits, 'Excess', 0.72, 0.72);
    wire (id_fb, id_excess, 1);
    wire (id_excess, id_push, 2);
  endif
  if (has_aw)
    id_neg_unsat = add_block ('Gain', -1, '-u_unsat', 0.72, 0.72);
    wire (id_fb, id_neg_unsat, 1);
    id_aw_err = add_block ('Sum', [], 'u_sat - u_unsat', 0.82, 0.72);
    wire (id_fb_sat, id_aw_err, 1);
    wire (id_neg_unsat, id_aw_err, 2);
    id_kb = add_block ('Gain', cfg.Kb, 'Kb', 0.62, 0.72);
    wire (id_aw_err, id_kb, 1);
    wire (id_kb, id_slope, 2);
  endif
  if (has_track)
    id_neg_out = add_block ('Gain', -1, '-u', 0.72, 0.88);
    wire (id_fb_sat, id_neg_out, 1);
    id_track_err = add_block ('Sum', [], 'TR - u', 0.62, 0.90);
    wire (id_tr, id_track_err, 1);
    wire (id_neg_out, id_track_err, 2);
    id_kt = add_block ('Gain', cfg.Kt, 'Kt', 0.50, 0.90);
    wire (id_track_err, id_kt, 1);
    wire (id_kt, id_track_sum, 2);
  endif

  if (is_disc)
    initial = 0;
    if (! cfg.keep_states)
      if (has_i), initial = cfg.x0_i; endif
      if (has_d), initial -= before_first; endif
      if (has_sat), initial = min(max(initial,cfg.limits(1)),cfg.limits(2)); endif
    endif
    sampled = add_block ('Rate Transition', initial, 'Sampled output', 0.87, 0.50, [cfg.Ts cfg.offset]);
    wire (id_out_src, sampled, 1);
    id_out_src = sampled;
  endif
  id_out = add_block ('Outport', 1, 'u', 0.96, 0.50);
  wire (id_out_src, id_out, 1);

  model = struct ('blocks', blocks, 'edges', edges);
  if (is_disc)
    model.sample_times = rates;
  endif
  model.execution = struct ('mode', 'virtual');
endfunction

function value = valid_scalar (value, name)
  if (! isnumeric (value) || ! isreal (value) || ! isscalar (value) || ! isfinite (value))
    error ('ob_pid_controller: %s must be a finite real scalar', name);
  endif
  value = double (value);
endfunction

function value = valid_flag (value, name)
  if (! (islogical (value) || isnumeric (value)) || ! isscalar (value) ...
      || ! isreal (value) || ! any (value == [false true]))
    error ('ob_pid_controller: %s must be a scalar boolean', name);
  endif
  value = logical (value);
endfunction

function value = resettable (initial, reset)
  value = struct ('initial', initial, 'lower', -Inf, 'upper', Inf, 'reset', reset);
endfunction

function share = step_share (method)
  % The part of a step whose input is already in the output at its start.
  share = struct ('f', 0, 'b', 1, 't', .5).(method(1));
endfunction

function cfg = parse_pid_options (options)
  if (! isstruct (options) || ! isscalar (options))
    error ('ob_pid_controller: options must be a scalar struct');
  endif
  cfg = struct ('form', 'parallel', 'domain', 'continuous', 'Ts', 0.1, ...
                'offset', 0, 'x0_i', 0, 'x0_d', 0, 'limits', [], 'Kb', 0, ...
                'two_dof', false, 'b', 1, 'c', 1, 'clamp', false, 'keep_states', false, ...
                'integrator_method', 'forward euler', 'filter_method', 'forward euler', ...
                'use_filter', true, 'external_reset', 'none', 'tracking', false, 'Kt', 1);
  names = fieldnames (options);
  for k = 1:numel (names)
    key = names{k};
    if (! isfield (cfg, key))
      error ('ob_pid_controller: unknown option "%s"', key);
    endif
    cfg.(key) = options.(key);
  endfor
  if (! ischar (cfg.form) || ! any (strcmp (cfg.form, {'parallel', 'ideal'})))
    error ('ob_pid_controller: form must be "parallel" or "ideal"');
  endif
  if (! ischar (cfg.domain) || ! any (strcmp (cfg.domain, {'continuous', 'discrete'})))
    error ('ob_pid_controller: domain must be "continuous" or "discrete"');
  endif
  methods = {'forward euler', 'backward euler', 'trapezoidal'};
  for key = {'integrator_method', 'filter_method'}
    if (! ischar (cfg.(key{1})) || ! any (strcmp (cfg.(key{1}), methods)))
      error ('ob_pid_controller: %s must be "forward euler", "backward euler" or "trapezoidal"', key{1});
    endif
  endfor
  if (! ischar (cfg.external_reset) || ! any (strcmp (cfg.external_reset, {'none', 'rising', 'falling', 'either', 'level'})))
    error ('ob_pid_controller: external_reset must be "none", "rising", "falling", "either" or "level"');
  endif
  cfg.use_filter = valid_flag (cfg.use_filter, 'use_filter');
  cfg.tracking = valid_flag (cfg.tracking, 'tracking');
  cfg.Kt = valid_scalar (cfg.Kt, 'Kt');
  stepped = ! all (strcmp ({cfg.integrator_method, cfg.filter_method}, methods{1})) || ! cfg.use_filter;
  if (strcmp (cfg.domain, 'continuous') && stepped)
    error ('ob_pid_controller: integrator_method, filter_method and use_filter need the discrete domain');
  endif
  cfg.Ts = valid_scalar (cfg.Ts, 'Ts');
  cfg.offset = valid_scalar (cfg.offset, 'offset');
  if (strcmp (cfg.domain, 'discrete') && cfg.Ts == -1 && cfg.offset == 0 && ob_r2026b ())
    if (stepped || ! strcmp (cfg.external_reset, 'none'))
      error ('ob_pid_controller: external_reset, use_filter and methods other than forward euler need a positive Ts');
    endif
    cfg.Ts = 0;
  elseif (strcmp (cfg.domain, 'discrete') && (cfg.Ts <= 0 || cfg.offset < 0 || cfg.offset >= cfg.Ts))
    error ('ob_pid_controller: discrete Ts must be positive and 0 <= offset < Ts');
  endif
  cfg.clamp = valid_flag (cfg.clamp, 'clamp');
  cfg.keep_states = valid_flag (cfg.keep_states, 'keep_states');
  for key = {'x0_i', 'x0_d'}
    state = cfg.(key{1});
    if (! cfg.keep_states || isscalar (state)), cfg.(key{1}) = valid_scalar (state, key{1});
    elseif (! isnumeric (state) || ! isreal (state) || ! isvector (state) || any (! isfinite (state)))
      error ('ob_pid_controller: %s must be a finite real scalar or vector', key{1});
    endif
  endfor
  cfg.Kb = valid_scalar (cfg.Kb, 'Kb');
  cfg.b = valid_scalar (cfg.b, 'b');
  cfg.c = valid_scalar (cfg.c, 'c');
  cfg.two_dof = valid_flag (cfg.two_dof, 'two_dof');
  if (! isempty (cfg.limits))
    if (! isnumeric (cfg.limits) || ! isreal (cfg.limits) || numel (cfg.limits) != 2 ...
        || any (! isfinite (cfg.limits)) || cfg.limits(1) > cfg.limits(2))
      error ('ob_pid_controller: limits must be [lower upper] with lower <= upper');
    endif
    cfg.limits = double (cfg.limits(:)');
  endif
endfunction
