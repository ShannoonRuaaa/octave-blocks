function test_ob_vector_blocks ()
  % Library blocks with vector and matrix signals and vector parameters. Each
  % expected value comes from a formula in this file, not from either product.
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  previous = '';
  warnings = warning ();
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
    warning ('off', 'all');
  end
  restore = onCleanup (@() finish_test (octave, previous, warnings));
  check_sampled (octave);
  check_steps (octave);
  check_elements (octave);
  check_tables (octave);
  check_switches (octave);
  check_reductions (octave);
  check_sources (octave);
  check_solver (octave);
  check_refusals (octave);
  check_clocks (octave);
  if octave, check_native (); end
  disp ('Vector blocks passed');
end

function [t, u] = data ()
  % The input of most checks: u = K*t + B, one column per element.
  t = (0:8).'/4; K = [1 -2 3]; B = [-.3 1.2 -2];
  u = t * K + repmat (B, numel (t), 1);
end

function check_sampled (octave)
  % Blocks that remember the last sample, element by element.
  list = cell (0, 5);
  [t, u] = data ();
  D = 'simulink/Discrete/'; L = 'simulink/Logic and Bit Operations/';
  first = [.5 -1 2]; last = [first; u(1:end-1,:)]; zero = [0 0 0; u(1:end-1,:)];
  rest = zeros (numel (t), 3); lead = rest; y = first; x = first;
  for k = 1:numel (t)
    y = .6 * y + .4 * u(k,:); rest(k,:) = y;
    x = .6 * x + u(k,:) - .3 * zero(k,:); lead(k,:) = x;
  end
  poles = [.2 .5 .9]; each = rest; y = [0 0 0];
  for k = 1:numel (t), y = poles .* y + (1 - poles) .* u(k,:); each(k,:) = y; end
  p = @(x) double (x);
  cases = {
    [D 'Difference'], {'ICPrevInput', '[.5 -1 2]'}, u - last
    [D 'Discrete Derivative'], {'gainval', '2', 'ICPrevScaledInput', '[.5 -1 2]'}, 8 * u - [first; 8 * u(1:end-1,:)]
    [D 'Transfer Fcn First Order'], {'PoleZ', '.6', 'ICPrevOutput', '[.5 -1 2]'}, rest
    [D 'Transfer Fcn First Order'], {'PoleZ', '[.2 .5 .9]'}, each
    [D 'Transfer Fcn Lead or Lag'], {'PoleZ', '.6', 'ZeroZ', '.3', 'ICPrevOutput', '[.5 -1 2]'}, lead
    [D 'Transfer Fcn Real Zero'], {'ZeroZ', '[.1 .2 .3]', 'ICPrevInput', '[.5 -1 2]'}, u - last .* repmat([.1 .2 .3], numel(t), 1)
    [L 'Detect Change'], {'vinit', '[-.3 0 0]'}, p(u ~= [-.3 0 0; u(1:end-1,:)])
    [L 'Detect Increase'], {}, p(u > zero)
    [L 'Detect Decrease'], {}, p(u < zero)
    [L 'Detect Rise Positive'], {}, p(u > 0 & ~(zero > 0))
    [L 'Detect Rise Nonnegative'], {}, p(u >= 0 & ~([-1 -1 -1; u(1:end-1,:)] >= 0))
    [L 'Detect Fall Negative'], {}, p(u < 0 & ~(zero < 0))
    [L 'Detect Fall Nonpositive'], {}, p(u <= 0 & ~([1 1 1; u(1:end-1,:)] <= 0))};
  for k = 1:size (cases, 1)
    list(end+1,:) = {cases{k,1}, cases{k,2}, {u}, cases{k,3}, k < 7};
  end
  % The states of a Tapped Delay have one initial value each.
  s = u(:,1); hold = zeros (numel (t), 3); z = [7; 8; 9; s];
  for k = 1:numel (t), hold(k,:) = z(k:k+2).'; end
  list(end+1,:) = {[D 'Tapped Delay'], {'NumDelays', '3', 'vinit', '[7 8 9]'}, {s}, hold, true};
  list(end+1,:) = {[D 'Tapped Delay'], {'NumDelays', '3', 'vinit', '[7 8 9]', 'includeCurrent', 'on'}, {s}, [hold s], false};
  run_cases (octave, list);
end

function check_steps (octave)
  % Blocks that follow the steps of the solver.
  list = cell (0, 5);
  [t, u] = data ();
  C = 'simulink/Discontinuities/';
  slope = [0 0 0; diff(u) / .25];
  list(end+1,:) = {'simulink/Continuous/Derivative', {}, {u}, slope, true};
  % A sampled input: the first step starts from InitialCondition.
  limited = u; y = [0 0 0]; rise = [.5 9 1]; fall = [-1 -.5 -2];
  for k = 1:numel (t)
    y = y + min (max (u(k,:) - y, fall / 4), rise / 4); limited(k,:) = y;
  end
  list(end+1,:) = {[C 'Rate Limiter'], {'RisingSlewLimit', '[.5 9 1]', 'FallingSlewLimit', '[-1 -.5 -2]'}, {u}, limited, true};
  width = [.5 1 2]; y = [0 0 0]; play = u;
  for k = 1:numel (t)
    y = max (min (y, u(k,:) + width / 2), u(k,:) - width / 2); play(k,:) = y;
  end
  list(end+1,:) = {[C 'Backlash'], {'BacklashWidth', '[.5 1 2]'}, {u}, play, true};
  on = [1 0 2]; off = [0 -1 1]; state = [0 0 0]; relay = u;
  for k = 1:numel (t)
    state(u(k,:) >= on) = 1; state(u(k,:) <= off) = 0;
    relay(k,:) = state .* [5 6 7] - (1 - state);
  end
  list(end+1,:) = {[C 'Relay'], {'OnSwitchValue', '[1 0 2]', 'OffSwitchValue', '[0 -1 1]', 'OnOutputValue', '[5 6 7]', 'OffOutputValue', '-1'}, {u}, relay, true};
  % dx/dt stops where x is at a limit, and stays there while u pushes outward.
  top = [.2 .4 .6]; x = [0 0 0]; v = [1 1 1]; force = repmat ([1 2 -3], numel (t), 1); force(5:end,:) = -force(5:end,:);
  place = zeros (numel (t), 3); speed = place;
  for k = 1:numel (t)
    x = min (max (x, -1), top);
    v((x == top & v > 0) | (x == -1 & v < 0)) = 0;
    place(k,:) = x; speed(k,:) = v;
    push = force(k,:); push((x == top & v == 0 & push > 0) | (x == -1 & v == 0 & push < 0)) = 0;
    x = x + .25 * v + .25 ^ 2 / 2 * push; v = v + .25 * push;
  end
  list(end+1,:) = {'simulink/Continuous/Integrator, Second-Order Limited', {'ICDXDT', '1', 'UpperLimitX', '[.2 .4 .6]', 'LowerLimitX', '-1', 'UpperLimitDXDT', '99', 'LowerLimitDXDT', '-99'}, {force}, {place, speed}, false};
  run_cases (octave, list);
end

function check_elements (octave)
  % Each element has its own parameter; a parameter also widens a scalar.
  list = cell (0, 5);
  [t, u] = data ();
  C = 'simulink/Discontinuities/'; M = 'simulink/Math Operations/'; L = 'simulink/Logic and Bit Operations/';
  n = numel (t); full = @(x) repmat (x, n, 1);
  low = [-1 -.5 -2]; high = [.2 .4 1]; s = u(:,1); wide = [s s s];
  cases = {
    [C 'Saturation'], {'LowerLimit', '[-1 -.5 -2]', 'UpperLimit', '[.2 .4 1]'}, {u}, min(max(u, full(low)), full(high))
    [C 'Dead Zone'], {'LowerValue', '[-1 -.5 -2]', 'UpperValue', '[.2 .4 1]'}, {u}, max(u - full(high), 0) + min(u - full(low), 0)
    [C 'Dead Zone'], {'LowerValue', '-1', 'UpperValue', '[.2 .4 1]'}, {s}, max(wide - full(high), 0) + min(wide + 1, 0)
    [C 'Wrap To Zero'], {'Threshold', '[.2 .4 1]'}, {u}, u .* (u <= full([.2 .4 1]))
    [C 'Wrap To Zero'], {'Threshold', '[.2 .4 1]'}, {s}, wide .* (wide <= full([.2 .4 1]))
    [C 'Quantizer'], {'QuantizationInterval', '[.3 .7 1.1]'}, {u}, full([.3 .7 1.1]) .* round(u ./ full([.3 .7 1.1]))
    [C 'Coulomb & Viscous Friction'], {'offset', '[1 2 3]', 'gain', '2'}, {u}, sign(u) .* (2 * abs(u) + full([1 2 3]))
    [L 'Shift Arithmetic'], {'BitShiftNumber', '[1 -2 3]', 'BitShiftDirection', 'Bidirectional'}, {u}, u .* full([.5 4 .125])
    [L 'Shift Arithmetic'], {'BitShiftNumber', '2', 'BitShiftDirection', 'Left', 'BinPtShiftNumber', '1'}, {u}, 8 * u
    [L 'Interval Test'], {'lowlimit', '[-1 -.5 -2]', 'uplimit', '[.2 .4 1]'}, {u}, double(u >= full(low) & u <= full(high))
    [L 'Interval Test'], {}, {u}, double(abs(u) <= .5)
    [M 'Polynomial'], {'coefs', '[2 -1 3]'}, {u}, 2 * u.^2 - u + 3
    [M 'Bias'], {'Bias', '[1 2 3]'}, {s}, wide + full([1 2 3])
    [M 'Sine Wave Function'], {'Amplitude', '[1 2 3]', 'Frequency', '2', 'Phase', '[0 .5 1]', 'Bias', '-1'}, {u}, full([1 2 3]) .* sin(2 * u + full([0 .5 1])) - 1
    [M 'Assignment'], {'Indices', '2'}, {u, s}, [u(:,1) s u(:,3)]};
  for k = 1:size (cases, 1)
    list(end+1,:) = {cases{k,1}, cases{k,2}, cases{k,3}, cases{k,4}, any(k == [2 6 8 14 15])};
  end
  run_cases (octave, list);
end

function check_tables (octave)
  % Lookup tables pair the elements of their inputs.
  list = cell (0, 5);
  [t, u] = data ();
  T = 'simulink/Lookup Tables/'; n = numel (t);
  v = .5 * u + 1;
  table = [1 2 4; 0 3 5; 7 1 6]; x = [-1 0 2]; y = [-2 1 3];
  for method = {'Clip', 'Linear'}
    clip = strcmp (method{1}, 'Clip');
    expected = zeros (n, 3); single = expected; index = expected; fraction = expected;
    for k = 1:n
      for j = 1:3
        [a, f] = locate (x, u(k,j), clip); [b, g] = locate (y, v(k,j), clip);
        pair = (1 - f) * table(a,[b b+1]) + f * table(a+1,[b b+1]);
        expected(k,j) = (1 - g) * pair(1) + g * pair(2);
        single(k,j) = (1 - f) * table(a,1) + f * table(a+1,1);
        index(k,j) = a - 1; fraction(k,j) = f;
      end
    end
    extrapolation = {'ExtrapMethod', method{1}};
    both = [{'BreakpointsForDimension1', '[-1 0 2]', 'BreakpointsForDimension2', '[-2 1 3]', 'Table', '[1 2 4;0 3 5;7 1 6]'}, extrapolation];
    list(end+1,:) = {[T '2-D Lookup Table'], both, {u, v}, expected, clip};
    list(end+1,:) = {[T '1-D Lookup Table'], [{'BreakpointsForDimension1', '[-1 0 2]', 'Table', '[1 0 7]'}, extrapolation], {u}, single, false};
    list(end+1,:) = {[T 'Prelookup'], [{'BreakpointsData', '[-1 0 2]'}, extrapolation], {u}, {index, fraction}, ~clip};
    list(end+1,:) = {[T 'Interpolation Using Prelookup'], [{'NumberOfTableDimensions', '1', 'Table', '[1 0 7]'}, extrapolation], {index, fraction}, single, clip};
  end
  % Two dimensions are the default of the last one.
  k = [0 1 0; 1 0 1; repmat([1 1 0], n-2, 1)]; f = repmat ([.25 .5 .75], n, 1);
  expected = zeros (n, 3);
  for i = 1:n
    for j = 1:3
      a = k(i,j) + 1; part = table(a:a+1,a:a+1); w = [1-f(i,j); f(i,j)];
      expected(i,j) = w.' * part * w;
    end
  end
  list(end+1,:) = {[T 'Interpolation Using Prelookup'], {'Table', '[1 2 4;0 3 5;7 1 6]'}, {k, f, k, f}, expected, true};
  run_cases (octave, list);
end

function [at, fraction] = locate (points, value, clip)
  if clip, value = min (max (value, points(1)), points(end)); end
  at = max (1, min (numel (points) - 1, sum (value >= points)));
  fraction = (value - points(at)) / (points(at+1) - points(at));
end

function check_switches (octave)
  % A vector control selects each element on its own.
  list = cell (0, 5);
  [t, u] = data ();
  R = 'simulink/Signal Routing/'; n = numel (t);
  s = u(:,1); wide = [s s s]; pick = repmat ([1 2 3], n, 1); pick(4:end,1) = 3;
  list(end+1,:) = {[R 'Switch'], {'Threshold', '0'}, {s, u, -s}, wide .* (2 * (u >= 0) - 1), true};
  list(end+1,:) = {[R 'Switch'], {'Threshold', '[0 1 -1]'}, {u, s, -u}, u .* (2 * (wide >= repmat([0 1 -1], n, 1)) - 1), false};
  expected = u .* (pick == 1) + wide .* (pick == 2) - u .* (pick == 3);
  list(end+1,:) = {[R 'Multiport Switch'], {}, {pick, u, s, -u}, expected, true};
  % With one data port the control selects an element of it.
  chosen = s; index = mod ((0:n-1).', 3);
  for k = 1:n, chosen(k) = u(k,index(k)+1); end
  list(end+1,:) = {[R 'Multiport Switch'], {'Inputs', '1'}, {index + 1, u}, chosen, true};
  list(end+1,:) = {[R 'Index Vector'], {}, {index, u}, chosen, true};
  list(end+1,:) = {[R 'Index Vector'], {'Inputs', '2'}, {min(index,1), u, -u}, u .* repmat(1 - 2 * min(index, 1), 1, 3), false};
  % A Mux and a Demux with one port pass a vector on.
  list(end+1,:) = {[R 'Mux'], {'Inputs', '1'}, {u}, u, false};
  list(end+1,:) = {[R 'Demux'], {'Outputs', '1'}, {u}, u, false};
  run_cases (octave, list);
end

function check_reductions (octave)
  list = cell (0, 5);
  [t, u] = data ();
  M = 'simulink/Math Operations/';
  total = sum (u, 2); all_of = prod (u, 2); other = u(:,[3 1 2]) + .37;
  % A reset gives the initial value without the input of that step.
  reset = double ((0:numel (t) - 1).' == 4); running = u; y = [-1 0 1];
  for k = 1:numel (t)
    y = max (y, u(k,:));
    if reset(k), y = [-1 0 1]; end
    running(k,:) = y;
  end
  cases = {
    [M 'Sum'], {'Inputs', '+'}, {u}, total
    [M 'Sum'], {'Inputs', '-'}, {u}, -total
    [M 'Sum of Elements'], {}, {u}, total
    [M 'Product'], {'Inputs', '*'}, {u}, all_of
    [M 'Product'], {'Inputs', '/'}, {u}, 1 ./ all_of
    [M 'Product of Elements'], {}, {u}, all_of
    [M 'Product'], {'Inputs', '/*'}, {u, 2 * u + 9}, (2 * u + 9) ./ u
    [M 'MinMax'], {'Inputs', '1', 'Function', 'max'}, {u}, max(u, [], 2)
    [M 'Dot Product'], {}, {u, other}, sum(u .* other, 2)
    [M 'Math Function'], {'Operator', 'rem'}, {u, other}, rem(u, other)
    [M 'Math Function'], {'Operator', 'hypot'}, {u, other}, sqrt(u .^ 2 + other .^ 2)
    [M 'Trigonometric Function'], {'Operator', 'atan2'}, {u, other}, atan2(u, other)
    [M 'MinMax Running Resettable'], {'Function', 'max', 'vinit', '[-1 0 1]'}, {u, reset}, running
    'simulink/User-Defined Functions/Fcn', {'Expr', 'sin(u)'}, {u}, sin(u(:,1))};
  for k = 1:size (cases, 1)
    list(end+1,:) = {cases{k,1}, cases{k,2}, cases{k,3}, cases{k,4}, any(k == [2 5 7])};
  end
  assert (numel (t) == size (u, 1));
  run_cases (octave, list);
end

function check_sources (octave)
  list = cell (0, 5);
  t = (0:8).'/4; n = numel (t); S = 'simulink/Sources/';
  each = @(x) repmat (x, n, 1); wide = repmat (t, 1, 3);
  cases = {
    [S 'Step'], {'Time', '[.5 1 1.5]', 'InitialValue', '[1 2 3]', 'FinalValue', '-1', 'SampleTime', '0'}, each([1 2 3]) .* (wide < each([.5 1 1.5])) - (wide >= each([.5 1 1.5]))
    [S 'Ramp'], {'slope', '[1 2 3]', 'start', '[0 1 .5]', 'InitialOutput', '.5'}, each([1 2 3]) .* max(wide - each([0 1 .5]), 0) + .5
    [S 'Sine Wave'], {'Amplitude', '[1 2 3]', 'Phase', '[.1;.2;.3]', 'Frequency', '2'}, each([1 2 3]) .* sin(2 * wide + each([.1 .2 .3]))
    [S 'Pulse Generator'], {'Amplitude', '[1 2 3]', 'Period', '[1 2 1]', 'PulseWidth', '50'}, each([1 2 3]) .* (mod(wide, each([1 2 1])) < each([.5 1 .5]))
    [S 'Signal Generator'], {'Amplitude', '[1 2 3]', 'Frequency', '2', 'Units', 'rad/sec'}, each([1 2 3]) .* sin(2 * wide)};
  for k = 1:size (cases, 1), list(end+1,:) = {cases{k,1}, cases{k,2}, {}, cases{k,3}, any(k == [1 2 4])}; end
  run_cases (octave, list);
end

function check_solver (octave)
  % Between two steps of ode4, a Derivative and a Rate Limiter start from the
  % last step. The Integrator behind them sees the values of all stages.
  h = .25; t = (0:8).'*h; n = numel (t);
  f = @(x) [sin(3*x) cos(2*x)];
  slopes = zeros (n, 2); limited = slopes; played = slopes; areas = zeros (n, 6);
  y = f (0); z = max (min ([0 0], f (0) + .2), f (0) - .2); previous = f (0);
  for k = 1:n
    now = f (t(k));
    if k > 1, slopes(k,:) = (now - previous) / h; y = y + min (max (now - y, -h), h); end
    z = max (min (z, now + .2), now - .2);
    limited(k,:) = y; played(k,:) = z; previous = now;
    if k == n, break; end
    middle = f (t(k) + h / 2); next = f (t(k) + h);
    limit = @(u, d) y + min (max (u - y, -d), d);
    play = @(u) max (min (z, u + .2), u - .2);
    first = [slopes(k,:) y z];
    half = [(middle - now) / (h / 2), limit(middle, h / 2), play(middle)];
    last = [(next - now) / h, limit(next, h), play(next)];
    areas(k+1,:) = areas(k,:) + h / 6 * (first + 4 * half + last);
  end
  name = new_model ();
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Sine Wave', [name '/Input'], 'Frequency', '[3 2]', 'Phase', '[0 pi/2]');
  add_block ('simulink/Continuous/Derivative', [name '/Slope']);
  add_block ('simulink/Discontinuities/Rate Limiter', [name '/Limit']);
  add_block ('simulink/Discontinuities/Backlash', [name '/Play'], 'BacklashWidth', '.4');
  blocks = {'Slope', 'Limit', 'Play'};
  for k = 1:3
    add_block ('simulink/Continuous/Integrator', sprintf ('%s/Area%d', name, k));
    add_line (name, 'Input/1', [blocks{k} '/1']); add_line (name, [blocks{k} '/1'], sprintf ('Area%d/1', k));
  end
  sources = [blocks {'Area1', 'Area2', 'Area3'}];
  for k = 1:6
    add_block ('simulink/Sinks/Out1', sprintf ('%s/Out%d', name, k)); add_line (name, [sources{k} '/1'], sprintf ('Out%d/1', k));
  end
  check_run (name, t, [slopes limited played areas], octave, true);
  if ~octave, return; end
  % Other solvers choose their own steps, which cannot be repeated.
  set_param (name, 'Solver', 'ode45');
  check_error (@() sim (name), octave, 'ob_simulink:UnsupportedFeature');
end

function check_refusals (octave)
  % A row parameter does not fit a column, and sizes must agree.
  C = 'simulink/Discontinuities/'; L = 'simulink/Logic and Bit Operations/'; M = 'simulink/Math Operations/'; R = 'simulink/Signal Routing/';
  bad = 'ob_simulink:InvalidParameter';
  cases = {
    [C 'Wrap To Zero'], {'Threshold', '[1 2 3]'}, {'[1;2;3]'}
    [C 'Dead Zone'], {'UpperValue', '[1 2 3]'}, {'[1;2;3]'}
    [C 'Saturation'], {'UpperLimit', '[1 2 3]'}, {'[1 2;3 4]'}
    [C 'Relay'], {'OnOutputValue', '[1 2 3]'}, {'[1;2;3]'}
    [C 'Rate Limiter'], {'RisingSlewLimit', '[1 2 3]'}, {'[1;2;3]'}
    [L 'Shift Arithmetic'], {'BitShiftNumber', '[1 2]'}, {'[1 2 3]'}
    [M 'Gain'], {'Gain', '[1 2 3]'}, {'[1;2;3]'}
    'simulink/Discrete/Unit Delay', {'InitialCondition', '[1 2 3]'}, {'[1;2;3]'}
    'simulink/Discrete/Tapped Delay', {}, {'[1 2 3]'}
    [M 'Assignment'], {'Indices', '4'}, {'[1 2 3]', '1'}
    [M 'Assignment'], {}, {'[1 2;3 4]', '1'}
    [R 'Switch'], {}, {'[1 2 3]', '1', '[1 2]'}
    [R 'Mux'], {}, {'[1 2;3 4]', '1'}
    'simulink/Lookup Tables/2-D Lookup Table', {}, {'[1 2 3]', '[1 2]'}
    'simulink/User-Defined Functions/Fcn', {'Expr', 'sin(u)'}, {'[1 2;3 4]'}};
  for k = 1:size (cases, 1)
    identifier = bad;
    if k == 13, identifier = 'ob_simulink:RoutingShape'; elseif k == 11, identifier = 'ob_simulink:UnsupportedFeature'; end
    check_error (@() run_constants (octave, cases{k,:}), octave, identifier);
  end
end

function check_clocks (octave)
  % Simulink gives one rate to a block that it has as one piece. A masked
  % library block also shows the rates of the blocks inside it.
  cases = {
    'simulink/Discrete/Memory', {}, {[.25 0], [.25 0]}
    'simulink/Logic and Bit Operations/Compare To Constant', {}, {[0 0; Inf 0], [.5 0; Inf 0]}
    'simulink/Logic and Bit Operations/Compare To Zero', {}, {[0 0; Inf Inf], [.5 0; Inf Inf]}
    'simulink/Discontinuities/Wrap To Zero', {}, {[0 0; .25 0; Inf 0], [.5 0; Inf 0]}
    'simulink/Discontinuities/Relay', {}, {[0 0; .25 0], [.5 0]}
    'simulink/Discontinuities/Rate Limiter', {}, {[0 0], [.5 0]}
    'simulink/Discontinuities/Dead Zone', {'UpperValue', '[1 2 3]'}, {[0 0], [.5 0]}
    'simulink/Continuous/Derivative', {}, {[0 0], [0 0]}
    'simulink/Lookup Tables/1-D Lookup Table', {}, {[0 0], [.5 0]}
    'simulink/Signal Routing/Manual Switch', {}, {[0 0], [.5 0]}};
  for k = 1:size (cases, 1)
    for j = 1:2
      name = new_model ();
      cleanup = onCleanup (@() close_system (name, 0));
      add_block ('simulink/Sources/Clock', [name '/Time']); source = 'Time/1';
      if j == 2
        add_block ('simulink/Discrete/Zero-Order Hold', [name '/Hold'], 'SampleTime', '.5');
        add_line (name, 'Time/1', 'Hold/1'); source = 'Hold/1';
      end
      add_block (cases{k,1}, [name '/Block'], cases{k,2}{:});
      ports = get_param ([name '/Block'], 'Ports');
      for i = 1:ports(1), add_line (name, source, sprintf ('Block/%d', i)); end
      finish_model (name, 'Block');
      add_block ('simulink/Math Operations/Gain', [name '/After']); add_line (name, 'Block/1', 'After/1');
      set_run (name, (0:4).'/4, octave);
      if ~octave, set_param (name, 'UnconnectedOutputMsg', 'none'); feval (name, [], [], [], 'compile'); end
      times = get_param ([name '/Block'], 'CompiledSampleTime');
      after = get_param ([name '/After'], 'CompiledSampleTime');
      if ~octave, feval (name, [], [], [], 'term'); end
      if iscell (times), times = sortrows (cell2mat (times(:))); end
      wanted = cases{k,3}{j};
      assert (isequal (times, wanted));
      % Only Simulink gives the rate of the steps behind a Relay.
      behind = wanted(1,:);
      if ~octave && ~isempty (strfind (cases{k,1}, 'Relay')) && j == 1, behind = [.25 0]; end
      assert (isequal (after, behind));
      clear cleanup;
    end
  end
end

function check_native ()
  % The profile selects the rules; native results stay as they were.
  previous = ob_simulink ('compatibility');
  restore = onCleanup (@() ob_simulink ('compatibility', previous));
  ob_simulink ('compatibility', 'native');
  name = new_model ();
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Discontinuities/Wrap To Zero', [name '/Wrap']);
  add_block ('simulink/Math Operations/Polynomial', [name '/Poly']);
  assert (strcmp (get_param ([name '/Wrap'], 'Threshold'), '1'));
  add_block ('simulink/Continuous/Derivative', [name '/Slope']);
  assert (strcmp (get_param ([name '/Slope'], 'CoefficientInTFapproximation'), '1e-3'));
  % Close the system first: the profile cannot change while one is open.
  clear cleanup;
end

function run_cases (octave, cases)
  % All blocks run in one model. Each case has a path, parameters, inputs
  % sampled at .25, the values of all outputs, and whether to compile it.
  t = (0:8).'/4;
  for compiled = [true false]
    group = cases(cellfun (@(flag) flag == compiled, cases(:,5)),:);
    if isempty (group), continue, end
    name = new_model ();
    cleanup = onCleanup (@() close_system (name, 0));
    sources = {}; expected = {};
    for k = 1:size (group, 1)
      block = sprintf ('Block%d', k); path = group{k,1};
      add_block (path, [name '/' block], group{k,2}{:});
      if octave && ~isempty (regexp (path, '/Discrete/|/Detect|Running', 'once'))
        % Blocks that inherit their sample time in Simulink have one here.
        field = 'SampleTime';
        if ~isempty (strfind (path, 'Tapped')), field = 'samptime'; end
        set_param ([name '/' block], field, '.25');
      end
      for port = 1:numel (group{k,3})
        source = find (cellfun (@(values) isequal (values, group{k,3}{port}), sources), 1);
        if isempty (source)
          source = numel (sources) + 1;
          sources{source} = group{k,3}{port};
          add_samples (name, source, t, sources{source});
        end
        add_line (name, sprintf ('U%d/1', source), sprintf ('%s/%d', block, port));
      end
      finish_model (name, block);
      values = group{k,4};
      if ~iscell (values), values = {values}; end
      expected = [expected values];
    end
    check_run (name, t, expected, octave, compiled);
    clear cleanup
  end
end

function add_samples (name, number, t, values)
  % A source U<number> of VALUES, one row per time and one column per element.
  block = sprintf ('%s/U%d', name, number); width = size (values, 2);
  step = (values(2,:) - values(1,:)) / .25;
  line = t * step + repmat (values(1,:), numel (t), 1);
  if max (abs (line(:) - values(:))) < 1e-12
    % A ramp needs one source for all elements.
    add_block ('simulink/Sources/Repeating Sequence Stair', [block 'T'], 'OutValues', mat2str ([t; 0].', 17), 'tsamp', '.25');
    add_block ('simulink/Math Operations/Gain', [block 'K'], 'Gain', mat2str (step, 17));
    add_block ('simulink/Math Operations/Bias', block, 'Bias', mat2str (values(1,:), 17));
    add_line (name, sprintf ('U%dT/1', number), sprintf ('U%dK/1', number));
    add_line (name, sprintf ('U%dK/1', number), sprintf ('U%d/1', number));
    return
  end
  add_block ('simulink/Signal Routing/Mux', block, 'Inputs', sprintf ('%d', width));
  for k = 1:width
    part = sprintf ('U%d_%d', number, k);
    add_block ('simulink/Sources/Repeating Sequence Stair', [name '/' part], 'OutValues', mat2str ([values(:,k); 0].', 17), 'tsamp', '.25');
    add_line (name, [part '/1'], sprintf ('U%d/%d', number, k));
  end
end

function name = new_model ()
  name = 'audit_vectors';
  new_system (name);
end

function check_error (action, octave, identifier)
  found = '';
  try
    action ();
  catch err
    found = err.identifier;
  end
  assert (~isempty (found), 'no error');
  if octave, assert (strcmp (found, identifier), [found ' instead of ' identifier]); end
end

function finish_model (name, source)
  ports = get_param ([name '/' source], 'Ports');
  last = numel (find_system (name, 'BlockType', 'Outport'));
  for k = 1:ports(2)
    % The index of a Prelookup block is an integer in Simulink.
    real = sprintf ('Real%d', last + k); out = sprintf ('Out%d', last + k);
    add_block ('simulink/Signal Attributes/Data Type Conversion', [name '/' real], 'OutDataTypeStr', 'double');
    add_block ('simulink/Sinks/Out1', [name '/' out]);
    add_line (name, sprintf ('%s/%d', source, k), [real '/1']);
    add_line (name, [real '/1'], [out '/1']);
  end
end


function set_run (name, t, octave)
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
  set_param (name, 'Solver', 'ode4', 'FixedStep', '.25', 'StopTime', sprintf ('%.17g', t(end)), 'SaveFormat', 'Array');
end

function check_run (name, t, parts, octave, compiled)
  if ~iscell (parts), parts = {parts}; end
  expected = [parts{:}];
  set_run (name, t, octave);
  modes = {'normal'};
  if octave && compiled, modes = {'normal', 'accelerator'}; end
  for mode = modes
    set_param (name, 'SimulationMode', mode{1});
    out = sim (name);
    actual = out.yout;
    assert (isequal (size (actual), size (expected)));
    last = 0;
    for k = 1:numel (parts)
      columns = last + (1:size (parts{k}, 2)); last = columns(end);
      difference = abs (actual(:,columns) - parts{k});
      if ~(max (difference(:)) < 1e-12), error ('Output %d of %s differs by %g', k, name, max (difference(:))); end
    end
    if strcmp (mode{1}, 'accelerator'), assert (out.SimulationMetadata.Accelerated); end
  end
  if ~octave, return; end
  check_reload (name);
  if ~compiled, return; end
  % The model behind the diagram, also in generated C.
  [model, config, options] = ob_simulink ('get_model', name);
  result = ob_run (model, t.', options);
  ports = find (strcmp ({model.blocks.type}, 'Outport'));
  actual = [];
  for port = ports
    actual = [actual cell2mat(cellfun (@(v) reshape (v, 1, []), result.values(:,port), 'UniformOutput', false))];
  end
  assert (max (abs (actual(:) - expected(:))) < 1e-12);
  folder = tempname ();
  mkdir (folder);
  remove = onCleanup (@() remove_folder (folder));
  source = fullfile (folder, 'vectors.c');
  binary = fullfile (folder, 'vectors.exe');
  ob_codegen (model, source, config, options, struct ('standalone', true));
  [status, text] = system (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE "%s" -lm -o "%s"', source, binary));
  assert (status == 0, text);
  [status, text] = system (['"' binary '"']);
  assert (status == 0);
  lines = strsplit (strtrim (text), sprintf ('\n'));
  lines = lines(~cellfun (@isempty, regexp (lines, '^[-+0-9.]')));
  values = str2num (strjoin (lines, ';'));
  assert (size (values, 1) == numel (t));
  for k = 1:size (expected, 2)
    column = max (abs (values - repmat (expected(:,k), 1, size (values, 2))), [], 1);
    assert (any (column < 1e-9));
  end
end

function check_reload (name)
  % The diagram that load_system opens gives the same results.
  expected = sim (name);
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup = onCleanup (@() close_system (copy, 0));
  paths = find_system (name);
  assert (isequal (strrep (find_system (copy), copy, ''), strrep (paths, name, '')));
  for k = 2:numel (paths)
    other = strrep (paths{k}, name, copy);
    assert (isequal (get_param (other, 'DialogParameters'), get_param (paths{k}, 'DialogParameters')));
    assert (isequal (get_param (other, 'Ports'), get_param (paths{k}, 'Ports')));
  end
  out = sim (copy);
  assert (isequal (out.yout, expected.yout));
end

function remove_folder (folder)
  confirm_recursive_rmdir (false, 'local');
  rmdir (folder, 's');
end

function finish_test (octave, previous, warnings)
  warning (warnings);
  if octave, ob_simulink ('compatibility', previous); end
end

function run_constants (octave, path, params, inputs)
  name = new_model ();
  cleanup = onCleanup (@() close_system (name, 0));
  add_block (path, [name '/Block'], params{:});
  for k = 1:numel (inputs)
    block = sprintf ('U%d', k); one = 'on';
    if any (inputs{k} == ';'), one = 'off'; end
    add_block ('simulink/Sources/Constant', [name '/' block], 'Value', inputs{k}, 'VectorParams1D', one);
    add_line (name, [block '/1'], sprintf ('Block/%d', k));
  end
  finish_model (name, 'Block');
  set_run (name, (0:4).'/4, octave);
  sim (name);
end
