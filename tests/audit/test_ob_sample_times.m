function test_ob_sample_times ()
  % Library blocks with a sample time of -1, an inherited Zero-Order Hold,
  % Constant blocks with a sample time, the discrete solvers and the edge
  % reset of an Integrator. Expected values are stepped by hand from the
  % rules in MULTIRATE.md, not taken from either product.
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
  end
  restore = onCleanup (@() finish_test (octave, previous));
  check_counter_clocks (octave);
  check_counter_bodies (octave);
  check_units (octave);
  check_variable_step (octave);
  check_state_blocks (octave);
  check_two_inputs (octave);
  check_pulses (octave);
  check_interpolated (octave);
  check_hold (octave);
  check_constant (octave);
  check_waves (octave);
  check_vector_bodies (octave);
  check_vector_sources (octave);
  check_base_clock (octave);
  check_solvers (octave);
  check_integrator_reset (octave);
  check_refusals (octave);
  if octave
    check_saved_models ();
    check_generated_code ();
    check_native ();
  end
  disp ('Sample times passed');
end

function check_counter_clocks (octave)
  % Without an input a counter takes the fastest clock of the model, or that
  % of the block it feeds, or the solver step.
  for kind = {'Counter Limited', 'Counter Free-Running', 'Repeating Sequence Stair'}
    for context = {'alone', 'stair', 'offset', 'reader'}
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      add_counter (name, 'C', kind{1}, '-1');
      add_out (name, 'C/1', 'Y');
      period = .25; offset = 0;
      switch context{1}
        case 'stair', add_stair (name, 'U', '[1 2]', '.5'); period = .5;
        case 'offset', add_stair (name, 'U', '[1 2]', '[.5 .25]'); period = .5; offset = .25;
        case 'reader'
          add_stair (name, 'U', '[1 2]', '.25');
          add_block ('simulink/Discrete/Unit Delay', [name '/D'], 'SampleTime', '.75');
          add_line (name, 'C/1', 'D/1'); period = .75;
      end
      expected = zeros (17, 1);
      for k = 0:16
        hit = floor ((k * .25 - offset) / period + 1e-9);
        if hit >= 0, expected(k+1,1) = mod (hit, 4); end
      end
      assert (isequal (run_output (name), expected));
      assert (isequal (clock_of (octave, [name '/C']), [period offset; Inf 0]));
      clear cleanup
    end
  end
end

function check_counter_bodies (octave)
  % The body of an enabled or resettable subsystem adds its control, and a
  % body that runs on events advances the counter at each event.
  for context = {'Subsystem', 'Atomic', 'Enabled', 'Resettable', 'Triggered', 'Function-Call'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_stair (name, 'U', '[1 2 3]', '.5');
    c = context{1};
    body = add_body (name, c);
    add_counter (body, 'C', 'Counter Limited', '-1');
    add_line (body, 'C/1', 'Out1/1');
    add_block ('simulink/Sinks/Terminator', [body '/T']); add_line (body, 'In1/1', 'T/1');
    add_out (name, 'Body/1', 'Y');
    count = 0; y = 0; expected = zeros (17, 1); last = -1;
    for k = 0:16
      control = control_at (k);
      switch c
        case {'Subsystem', 'Atomic', 'Function-Call'}, runs = mod (k, 2) == 0; reset = false;
        case 'Enabled', runs = control > 0; reset = false;
        case 'Resettable', runs = true; reset = last <= 0 && control > 0 && k > 0;
        case 'Triggered', runs = last <= 0 && control > 0 && k > 0; reset = false;
      end
      last = control;
      if reset, count = 0; end
      if runs, y = count; count = mod (count + 1, 4); end
      expected(k+1,1) = y;
    end
    assert (isequal (run_output (name), expected));
    clear cleanup
  end
  % The reported case: nothing but the enable signal has a clock.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  set_param (name, 'FixedStep', '.125');
  add_block ('simulink/Sources/Ground', [name '/U']);
  body = add_body (name, 'Enabled');
  add_counter (body, 'C', 'Counter Free-Running', '-1'); add_line (body, 'C/1', 'Out1/1');
  add_out (name, 'Body/1', 'Y');
  y = run_output (name);
  count = 0; value = 0; expected = zeros (33, 1);
  for k = 0:32
    if mod (k, 2) == 0 && control_at (k / 2) > 0, value = count; count = mod (count + 1, 4); end
    expected(k+1,1) = value;
  end
  assert (isequal (y, expected));
  assert (isequal (clock_of (octave, [body '/C']), [.25 0; Inf 0]));
end

function check_units (octave)
  % A body that runs as one unit has the clock of its inputs or of its
  % activation, although another block of the model is faster.
  P = 'simulink/Ports & Subsystems/';
  for unit = {'Atomic Subsystem', 'Atomic Subsystem T', 'For Each Subsystem', 'For Iterator Subsystem', 'If Action Subsystem'}
    for kind = {'counter', 'sum', 'step'}
      if strcmp (unit{1}, 'For Iterator Subsystem') && strcmp (kind{1}, 'step'), continue; end
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      add_stair (name, 'U', '[1 2 3]', '.5'); add_stair (name, 'F', '[1 2]', '.25');
      body = [name '/Body'];
      if strcmp (unit{1}(end), 'T'), add_block ([P unit{1}(1:end-2)], body, 'SystemSampleTime', '.5'); else, add_block ([P unit{1}], body); end
      add_line (name, 'U/1', 'Body/1');
      if strncmp (unit{1}, 'If', 2)
        add_block ([P 'If'], [name '/If'], 'IfExpression', 'u1 > 0', 'ShowElse', 'off');
        add_line (name, 'U/1', 'If/1'); add_line (name, 'If/1', 'Body/Ifaction');
      end
      delete_line (body, 'In1/1', 'Out1/1');
      clock = [.5 0]; runs = 1;
      if strncmp (unit{1}, 'For I', 5), set_param ([body '/For Iterator'], 'IterationLimit', '2'); clock = [-1 -1]; runs = 2; end
      switch kind{1}
        case 'counter', add_counter (body, 'X', 'Counter Limited', '-1'); clock = [clock; Inf 0];
        case 'step', add_block ('simulink/Sources/Step', [body '/X'], 'Time', '1.1', 'SampleTime', '-1');
        case 'sum'
          add_block ('simulink/Discrete/Unit Delay', [body '/X'], 'SampleTime', '-1');
          add_block ('simulink/Sources/Constant', [body '/K']); add_block ('simulink/Math Operations/Add', [body '/A']);
          add_line (body, 'K/1', 'A/1'); add_line (body, 'X/1', 'A/2'); add_line (body, 'A/1', 'X/1');
      end
      add_line (body, 'X/1', 'Out1/1'); add_out (name, 'Body/1', 'Y');
      count = floor ((0:16)' / 2) * runs + runs - 1;
      switch kind{1}
        case 'counter', expected = mod (count, 4);
        case 'step', expected = double (count >= 3);
        case 'sum', expected = count;
      end
      assert (isequal (run_output (name), expected));
      assert (isequal (clock_of (octave, [body '/X']), sortrows (clock)));
      if strcmp (kind{1}, 'sum'), assert (isequal (clock_of (octave, [body '/K']), [Inf 0])); end
      clear cleanup
    end
  end
  % A Rate Transition does not pass its output clock back to the counter.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_stair (name, 'F', '[1 2]', '.5');
  add_counter (name, 'X', 'Counter Limited', '-1');
  add_block ('simulink/Signal Attributes/Rate Transition', [name '/R'], 'OutPortSampleTime', '1');
  if octave, set_param ([name '/R'], 'OctaveInputSampleTime', 'auto'); end
  add_line (name, 'X/1', 'R/1'); add_out (name, 'R/1', 'Y');
  assert (isequal (clock_of (octave, [name '/X']), [.5 0; Inf 0]));
  assert (isequal (run_output (name), mod (2 * floor ((0:16)' / 4), 4)));
end

function check_variable_step (octave)
  % A variable-step solver gives inherited states the discrete clock.
  name = new_model (octave, 'Variable');
  cleanup = onCleanup (@() close_system (name, 0));
  add_counter (name, 'C', 'Counter Limited', '-1');
  add_stair (name, 'U', '[1 2]', '.5');
  add_block ('simulink/Sources/Sine Wave', [name '/S']);
  add_block ('simulink/Continuous/Integrator', [name '/I']);
  add_line (name, 'S/1', 'I/1');
  add_out (name, 'C/1', 'Y');
  [y, t] = run_output (name);
  assert (numel (t) > 9);
  assert (max (abs (y - mod (floor (t / .5 + 1e-9), 4))) < 1e-12);
  assert (ismember ([.5 0], clock_of (octave, [name '/C']), 'rows'));
end

function check_state_blocks (octave)
  % Blocks that Simulink gives no sample time setting follow their input.
  u = [1 -2 0 0 5 -1 -1 3 1];
  for period = [.25 .5]
    for kind = state_kinds ()
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      add_stair (name, 'U', '[1 -2 0 0 5 -1 -1 3]', num2str (period));
      [block, params] = state_block (kind{1}, octave);
      add_block (block, [name '/X'], params{:});
      add_line (name, 'U/1', 'X/1');
      add_out (name, 'X/1', 'Y');
      count = 4 / period;
      input = u(mod (0:count, 8) + 1);
      output = state_output (kind{1}, input, period);
      expected = output(floor ((0:16) * .25 / period + 1e-9) + 1);
      assert (max (abs (run_output (name) - expected(:))) < 1e-12, '%s at %g s', kind{1}, period);
      clock = clock_of (octave, [name '/X']);
      assert (isequal (clock(1,:), [period 0]), 'clock of %s', kind{1});
      clear cleanup
    end
  end
  % Continuous data are sampled at the solver step, and the output is held
  % in the stages between two steps.
  for kind = {'difference', 'derivative'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Clock', [name '/U']);
    [block, params] = state_block (kind{1}, octave);
    add_block (block, [name '/X'], params{:});
    add_block ('simulink/Continuous/Integrator', [name '/I']);
    add_line (name, 'U/1', 'X/1'); add_line (name, 'X/1', 'I/1');
    add_out (name, 'X/1', 'Y'); add_out (name, 'I/1', 'Z');
    change = .25; if strcmp (kind{1}, 'derivative'), change = 1; end
    expected = [-2; change * ones(16, 1)];
    expected(:,2) = [0; .25 * cumsum(expected(1:16))];
    assert (max (max (abs (run_output (name) - expected))) < 1e-12);
    clear cleanup
  end
end

function kinds = state_kinds ()
  kinds = {'difference', 'derivative', 'tapped', 'zero', 'lag', 'lead', 'change', 'rise', 'fall'};
end

function [block, params] = state_block (kind, octave)
  d = 'simulink/Discrete/'; g = 'simulink/Logic and Bit Operations/';
  switch kind
    case 'difference', block = [d 'Difference']; params = {'ICPrevInput', '2'};
    case 'derivative', block = [d 'Discrete Derivative']; params = {'ICPrevScaledInput', '2'};
    case 'tapped', block = [d 'Tapped Delay']; params = {'NumDelays', '1', 'vinit', '7', 'samptime', '-1'};
    case 'zero', block = [d 'Transfer Fcn Real Zero']; params = {'ZeroZ', '.5', 'ICPrevInput', '2'};
    case 'lag', block = [d 'Transfer Fcn First Order']; params = {'PoleZ', '.5', 'ICPrevOutput', '2'};
    case 'lead', block = [d 'Discrete Zero-Pole']; params = {'Zeros', '[.25]', 'Poles', '[.5]', 'Gain', '1', 'SampleTime', '-1'};
    case 'change', block = [g 'Detect Change']; params = {'vinit', '2'};
    case 'rise', block = [g 'Detect Rise Nonnegative']; params = {'vinit', '0'};
    case 'fall', block = [g 'Detect Fall Negative']; params = {'vinit', '1'};
  end
end

function y = state_output (kind, u, period)
  y = zeros (size (u));
  switch kind
    case {'difference', 'derivative', 'tapped', 'zero', 'change'}, state = 2;
    case 'lag', state = 2;
    case 'lead', state = 0;
    case 'rise', state = false;
    case 'fall', state = true;
  end
  if strcmp (kind, 'tapped'), state = 7; end
  for k = 1:numel (u)
    switch kind
      case 'difference', y(k) = u(k) - state; state = u(k);
      % The initial condition is that of the scaled input.
      case 'derivative', y(k) = u(k) / period - state; state = u(k) / period;
      case 'tapped', y(k) = state; state = u(k);
      case 'zero', y(k) = u(k) - .5 * state; state = u(k);
      case 'lag', y(k) = .5 * u(k) + .5 * state; state = y(k);
      case 'lead', y(k) = state + u(k); state = .5 * y(k) - .25 * u(k);
      case 'change', y(k) = u(k) ~= state; state = u(k);
      % The initial condition says whether the comparison was true before.
      case 'rise', y(k) = u(k) >= 0 && ~ state; state = u(k) >= 0;
      case 'fall', y(k) = u(k) < 0 && ~ state; state = u(k) < 0;
    end
  end
end

function check_two_inputs (octave)
  % Two clocks give their common one. A reset replaces the input too.
  u = [1 -2 0 0 5 -1 -1 3]; r = [0 1 1 0 0];
  a = 'simulink/Additional Math & Discrete/Additional Discrete/';
  if octave, a = 'simulink/Discrete/'; end
  for kind = {'enabled', 'resettable', 'running'}
    for period = {[.5 .5], [.5 .75], [.5 1]}
      if strcmp (kind{1}, 'running') && isequal (period{1}, [.5 .75]), continue; end
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      switch kind{1}
        case 'enabled', add_block ([a 'Unit Delay Enabled'], [name '/X'], 'vinit', '7', 'tsamp', '-1'); state = 7;
        case 'resettable', add_block ([a 'Unit Delay Resettable'], [name '/X'], 'vinit', '7', 'tsamp', '-1'); state = 7;
        case 'running', add_block ('simulink/Math Operations/MinMax Running Resettable', [name '/X'], 'Function', 'max', 'vinit', '2'); state = 2;
      end
      first = state;
      add_stair (name, 'U', '[1 -2 0 0 5 -1 -1 3]', num2str (period{1}(1)));
      add_stair (name, 'V', '[0 1 1 0 0]', num2str (period{1}(2)));
      add_line (name, 'U/1', 'X/1'); add_line (name, 'V/1', 'X/2');
      add_out (name, 'X/1', 'Y');
      ts = .5; if period{1}(2) == .75, ts = .25; end
      expected = zeros (17, 1);
      for k = 0:16
        t = k * .25;
        if abs (mod (t / ts, 1)) < 1e-9
          x = u(mod (floor (t / period{1}(1) + 1e-9), 8) + 1);
          v = r(mod (floor (t / period{1}(2) + 1e-9), 5) + 1);
          switch kind{1}
            case 'enabled', y = state; if v, state = x; end
            case 'resettable'
              y = state; state = x; if v, y = first; state = first; end
            case 'running'
              y = max (x, state); if v, y = first; end
              state = y;
          end
        end
        expected(k+1,1) = y;
      end
      assert (isequal (run_output (name), expected));
      clock = clock_of (octave, [name '/X']);
      assert (isequal (clock(1,:), [ts 0]));
      clear cleanup
    end
  end
end

function check_pulses (octave)
  % A sample based pulse counts the hits of its own subsystem.
  for period = {'.25', '-1'}
    for delay = [0 2 4]
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      add_block ('simulink/Sources/Ground', [name '/U']);
      body = add_body (name, 'Enabled');
      add_block ('simulink/Sources/Pulse Generator', [body '/P'], 'PulseType', 'Sample based', 'Period', '5', ...
                 'PulseWidth', '2', 'PhaseDelay', num2str (delay), 'SampleTime', period{1}, 'Amplitude', '4');
      add_line (body, 'P/1', 'Out1/1'); add_out (name, 'Body/1', 'Y');
      count = -delay; y = 0; expected = zeros (17, 1);
      for k = 0:16
        if control_at (k) > 0, y = 4 * (count >= 0 && mod (count, 5) < 2); count = count + 1; end
        expected(k+1,1) = y;
      end
      assert (isequal (run_output (name), expected));
      assert (isequal (clock_of (octave, [body '/P']), [.25 0]));
      clear cleanup
    end
  end
end

function check_interpolated (octave)
  % The cycle ends after the sample at or before the last time value.
  cases = {'[0 1 2 3]', '.5', .5; '[0 1 2 3]', '.75', .75; '[0 .5 1.25 2]', '-1', .5; '[1 2 3 4]', '-1', 1};
  for k = 1:size (cases, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Repeating Sequence Interpolated', [name '/X'], 'OutValues', '[0 2 1 5]', ...
               'TimeValues', cases{k,1}, 'tsamp', cases{k,2});
    add_out (name, 'X/1', 'Y');
    times = str2num (cases{k,1}); ts = cases{k,3};
    points = 0:ts:times(end) + 1e-9;
    values = interp1 (times, [0 2 1 5], max (points, times(1)));
    expected = values(mod (floor ((0:16) * .25 / ts + 1e-9), numel (values)) + 1);
    assert (max (abs (run_output (name) - expected(:))) < 1e-12);
    assert (isequal (clock_of (octave, [name '/X']), [ts 0; Inf 0]));
    clear cleanup
  end
end

function check_hold (octave)
  % An inherited Zero-Order Hold takes the clock of its data: the solver
  % step for continuous data and none for constant data.
  for kind = {'slow', 'offset', 'clock', 'constant'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    set_param (name, 'FixedStep', '.25');
    add_block ('simulink/Discrete/Zero-Order Hold', [name '/H'], 'SampleTime', '-1');
    t = (0:16)' * .25;
    switch kind{1}
      case 'slow', add_stair (name, 'U', '[1 2 3 4 5 6 7 8 9]', '.5'); expected = floor (t / .5) + 1; clock = [.5 0];
      case 'offset', add_stair (name, 'U', '[1 2 3 4 5 6 7 8 9]', '[.5 .25]'); expected = floor ((t + .25) / .5); clock = [.5 .25];
      case 'clock', add_block ('simulink/Sources/Clock', [name '/U']); expected = t; clock = [.25 0];
      case 'constant', add_block ('simulink/Sources/Constant', [name '/U'], 'Value', '3'); expected = 3 + 0 * t; clock = [Inf 0];
    end
    add_line (name, 'U/1', 'H/1');
    add_out (name, 'H/1', 'Y');
    assert (isequal (run_output (name), expected));
    assert (isequal (clock_of (octave, [name '/H']), clock));
    clear cleanup
  end
  % An explicit hold also reports the clock of a faster input, unless it
  % has an offset.
  cases = {'.5', 'clock', [0 0; .5 0]; '[.5 .25]', 'clock', [.5 .25]; '1', 'stair', [.5 0; 1 0]; '.25', 'stair', [.25 0]; '1', 'constant', [1 0]};
  for k = 1:size (cases, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Discrete/Zero-Order Hold', [name '/H'], 'SampleTime', cases{k,1});
    switch cases{k,2}
      case 'clock', add_block ('simulink/Sources/Clock', [name '/U']);
      case 'stair', add_stair (name, 'U', '[1 2 3 4 5 6 7 8 9]', '.5');
      case 'constant', add_block ('simulink/Sources/Constant', [name '/U']);
    end
    add_line (name, 'U/1', 'H/1');
    add_out (name, 'H/1', 'Y');
    assert (isequal (clock_of (octave, [name '/H']), cases{k,3}));
    clear cleanup
  end
  % The held value is constant between major steps.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Clock', [name '/U']);
  add_block ('simulink/Discrete/Zero-Order Hold', [name '/H'], 'SampleTime', '-1');
  add_block ('simulink/Continuous/Integrator', [name '/I']);
  add_line (name, 'U/1', 'H/1'); add_line (name, 'H/1', 'I/1'); add_out (name, 'I/1', 'Y');
  k = (0:16)';
  assert (max (abs (run_output (name) - k .* (k - 1) / 32)) < 1e-12);
end

function check_constant (octave)
  % A constant with a clock gives that clock to an inherited delay.
  cases = {'inf', .25, 0, [Inf 0]; '.5', .5, 0, [.5 0]; '[.5 .25]', .5, .25, [.5 .25]; '-1', .25, 0, [.25 0]; '0', .25, 0, [.25 0]};
  t = (0:16)' * .25;
  for k = 1:size (cases, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Constant', [name '/K'], 'Value', '[3 4]', 'SampleTime', cases{k,1});
    add_block ('simulink/Discrete/Unit Delay', [name '/D'], 'SampleTime', '-1', 'InitialCondition', '9');
    add_line (name, 'K/1', 'D/1');
    add_out (name, 'K/1', 'Y'); add_out (name, 'D/1', 'Y2');
    hit = floor ((t - cases{k,3}) / cases{k,2} + 1e-9);
    first = [3 * (hit >= 0), 4 * (hit >= 0)];
    second = 9 * (hit == 0);
    expected = [first, second + 3 * (hit > 0), second + 4 * (hit > 0)];
    assert (isequal (run_output (name), expected));
    assert (isequal (clock_of (octave, [name '/K']), cases{k,4}));
    clear cleanup
  end
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Constant', [name '/K']);
  assert (strcmp (get_param ([name '/K'], 'SampleTime'), 'inf'));
  clear cleanup
  % An output that a constant drives shows it before the first run.
  for timing = {'inf', '-1'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    body = add_body (name, 'Triggered');
    add_block ('simulink/Sources/Constant', [body '/K'], 'Value', '7', 'SampleTime', timing{1});
    add_line (body, 'K/1', 'Out1/1'); add_out (name, 'Body/1', 'Y');
    assert (isequal (run_output (name), 7 * ones (17, 1)));
    clear cleanup
  end
  % With an offset every reader sees zero until the first hit. Such an
  % output then shows the constant even while the subsystem is disabled.
  for kind = {'Resettable', 'Enabled'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    body = add_body (name, kind{1}); add_stair (name, 'U', '[1 2 3]', '.25'); add_line (name, 'U/1', 'Body/1');
    set_param ([name '/Control'], 'OutValues', '[0 0 0 1]');
    add_block ('simulink/Sources/Constant', [body '/K'], 'Value', '7', 'SampleTime', '[.5 .25]');
    add_block ('simulink/Math Operations/Add', [body '/A']);
    add_block ('simulink/Sinks/Out1', [body '/Out2']);
    add_line (body, 'K/1', 'Out1/1'); add_line (body, 'K/1', 'A/1'); add_line (body, 'In1/1', 'A/2'); add_line (body, 'A/1', 'Out2/1');
    add_out (name, 'Body/1', 'Y'); add_out (name, 'Body/2', 'Y2');
    k = (0:16)';
    held = 7 * (k > 0);
    second = held + mod (k, 3) + 1;
    if strcmp (kind{1}, 'Enabled')
      second(1:3) = 0;
      for n = 4:17, if mod (k(n), 4) ~= 3, second(n) = second(n-1); end, end
    end
    assert (isequal (run_output (name), [held, second]));
    clear cleanup
  end
end

function check_waves (octave)
  % Sine Wave and Step hold the value of their last sample hit. With -1 they
  % run at the clock of the block that they feed, or continuously.
  cases = {'0', .25, 0, [0 0]; '-1', .25, 0, [.25 0]; '.5', .5, 0, [.5 0]; '[.5 .25]', .5, .25, [.5 .25]
           '-1 reader', .75, 0, [.75 0]; '-1 integral', .25, 0, [0 0]; '-1 Triggered', 0, 0, []; '-1 Function-Call', .5, 0, []
           '-1 Enabled', .25, 0, [.25 0]; '.5 Enabled', .5, 0, [.5 0]};
  t = (0:16)' * .25;
  for kind = {'Sine Wave', 'Step'}
    if strcmp (kind{1}, 'Step'), wave = @(t) 4 * (t >= 1.1) - 1; else, wave = @(t) 2 * sin (1.5 * t + .3) + .25; end
    for k = 1:size (cases, 1)
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      [timing, context] = strtok (cases{k,1}); context = strtrim (context);
      if timing(1) == '[', timing = cases{k,1}; context = ''; end
      parent = name;
      if ~ isempty (context) && context(1) < 'a', parent = add_body (name, context); end
      if strcmp (kind{1}, 'Step'), params = {'Time', '1.1', 'Before', '-1', 'After', '3'};
      else, params = {'Amplitude', '2', 'Bias', '.25', 'Frequency', '1.5', 'Phase', '.3'}; end
      add_block (['simulink/Sources/' kind{1}], [parent '/W'], params{:});
      assert (strcmp (get_param ([parent '/W'], 'SampleTime'), '0'));
      set_param ([parent '/W'], 'SampleTime', timing);
      if strcmp (parent, name), add_out (name, 'W/1', 'Y');
      else, add_line (parent, 'W/1', 'Out1/1'); add_out (name, 'Body/1', 'Y'); end
      if strcmp (context, 'reader')
        add_block ('simulink/Discrete/Unit Delay', [name '/D'], 'SampleTime', '.75'); add_line (name, 'W/1', 'D/1');
      elseif strcmp (context, 'integral')
        add_block ('simulink/Continuous/Integrator', [name '/I']); add_line (name, 'W/1', 'I/1');
      end
      expected = zeros (17, 1); y = 0;
      for n = 0:16
        if strcmp (context, 'Triggered'), hit = n > 0 && control_at (n) > 0 && control_at (n - 1) <= 0;
        else
          step = (t(n+1) - cases{k,3}) / cases{k,2}; hit = step >= 0 && abs (step - round (step)) < 1e-9;
          if strcmp (context, 'Enabled'), hit = hit && control_at (n) > 0; end
        end
        if hit, y = wave (t(n+1)); end
        expected(n+1) = y;
      end
      y = run_output (name);
      assert (max (abs (y(:,1) - expected)) < 1e-12);
      if ~ isempty (cases{k,4}), assert (isequal (clock_of (octave, [parent '/W']), cases{k,4})); end
      clear cleanup
    end
  end
end

function check_vector_bodies (octave)
  % Vector signals, resets and initial values with inherited clocks, at the
  % top level and in bodies with their own rules.
  a = [1 -2 0 3 5 -1 -1 3; 0 2 -1 1 0 0 4 -4]; b = [0 1 0 0; 0 0 1 0];
  D = 'simulink/Discrete/'; A = D;
  if ~ octave, A = 'simulink/Additional Math & Discrete/Additional Discrete/'; end
  blocks = {
    'Difference', [D 'Difference'], {'ICPrevInput', '[2 1]'}, 1
    'Lag', [D 'Transfer Fcn First Order'], {'PoleZ', '[.5 .2]', 'ICPrevOutput', '[2 1]'}, 1
    'Lead', [D 'Transfer Fcn Lead or Lag'], {'PoleZ', '.5', 'ZeroZ', '.25', 'ICPrevOutput', '[2 1]', 'ICPrevInput', '[3 1]'}, 1
    'Zero', [D 'Transfer Fcn Real Zero'], {'ZeroZ', '[.5 .1]', 'ICPrevInput', '[2 1]'}, 1
    'Change', 'simulink/Logic and Bit Operations/Detect Change', {'vinit', '[2 0]'}, 1
    'Resettable', [A 'Unit Delay Resettable'], {'vinit', '[7 8]', 'tsamp', '-1'}, 2
    'Enabled', [A 'Unit Delay Enabled'], {'vinit', '[7 8]', 'tsamp', '-1'}, 2
    'Running', 'simulink/Math Operations/MinMax Running Resettable', {'Function', 'max', 'vinit', '[2 1]'}, 2
    'Pulse', 'simulink/Sources/Pulse Generator', {'PulseType', 'Sample based', 'Amplitude', '[2 3]', 'Period', '[3 4]', ...
                                                  'PulseWidth', '[1 2]', 'PhaseDelay', '[1 0]', 'SampleTime', '-1'}, 0
    'Wave', 'simulink/Sources/Sine Wave', {'Amplitude', '[1 2]', 'Phase', '[.1 .2]', 'SampleTime', '-1'}, 0};
  count = size (blocks, 1);
  for context = {'', 'Enabled', 'Triggered'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_vector (name, 'U', a, '.5'); add_vector (name, 'V', b, '.5');
    parent = name; inputs = {'U/1', 'V/1'};
    if ~ isempty (context{1})
      parent = add_body (name, context{1}); inputs = {'In1/1', 'In2/1'};
      add_block ('simulink/Sources/In1', [parent '/In2']); add_line (name, 'V/1', 'Body/2');
      delete_block ([parent '/Out1']);
    end
    for k = 1:count
      add_block (blocks{k,2}, [parent '/' blocks{k,1}], blocks{k,3}{:});
      for p = 1:blocks{k,4}, add_line (parent, inputs{p}, sprintf ('%s/%d', blocks{k,1}, p)); end
      from = [blocks{k,1} '/1'];
      if strcmp (blocks{k,1}, 'Change')
        add_block ('simulink/Signal Attributes/Data Type Conversion', [parent '/Double'], 'OutDataTypeStr', 'double');
        add_line (parent, from, 'Double/1'); from = 'Double/1';
      end
      add_out (parent, from, sprintf ('Y%d', k));
      if ~ isempty (context{1}), add_out (name, sprintf ('Body/%d', k), sprintf ('Y%d', k)); end
    end
    start = [2 1]; first = [7 8];
    before = start; lag = start; lead = start; input = [3 1]; memory = [2 0];
    held = first; kept = first; top = start; n = 0;
    y = zeros (1, 2 * count); expected = zeros (17, 2 * count);
    for k = 0:16
      % DATA: the blocks with an input run. OWN: the sources run.
      data = mod (k, 2) == 0; own = data;
      if strcmp (context{1}, 'Enabled'), own = control_at (k) > 0; data = data && own;
      elseif strcmp (context{1}, 'Triggered'), own = k > 0 && control_at (k) > 0 && control_at (k - 1) <= 0; data = own; end
      if data
        u = a(:,mod (floor (k / 2), 8) + 1)'; r = b(:,mod (floor (k / 2), 4) + 1)' > 0;
        y(1:2) = u - before;
        lag = [.5 .2] .* lag + [.5 .8] .* u; y(3:4) = lag;
        lead = .5 * lead + u - .25 * input; input = u; y(5:6) = lead;
        y(7:8) = u - [.5 .1] .* before; before = u;
        y(9:10) = u ~= memory; memory = u;
        held(r) = first(r); y(11:12) = held; held = u; held(r) = first(r);
        y(13:14) = kept; kept(r) = u(r);
        top = max (top, u); top(r) = start(r); y(15:16) = top;
      end
      if own
        y(17:18) = [2 * (n >= 1 && mod (n - 1, 3) < 1), 3 * (mod (n, 4) < 2)]; n = n + 1;
        y(19:20) = [1 2] .* sin (k * .25 + [.1 .2]);
      end
      expected(k+1,:) = y;
    end
    gap = max (abs (run_output (name) - expected));
    assert (max (gap) < 1e-12, '%s: column %d', context{1}, find (gap >= 1e-12, 1));
    if isempty (context{1}), assert (isequal (clock_of (octave, [name '/Pulse']), [.5 0])); end
    clear cleanup
  end
end

function check_vector_sources (octave)
  % One source per element, each at the sample hits of the block.
  sources = {'Pulse Generator', {'PulseType', 'Sample based', 'Period', '4', 'PulseWidth', '[1 3]'}
             'Sine Wave', {'Frequency', '[1 2]', 'Bias', '[3 4]'}
             'Step', {'Time', '[.3 1]', 'Before', '[1 2]', 'After', '5'}};
  for timing = {'.5', '[.5 .25]'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    for k = 1:3
      block = sprintf ('S%d', k);
      add_block (['simulink/Sources/' sources{k,1}], [name '/' block], sources{k,2}{:}, 'SampleTime', timing{1});
      add_out (name, [block '/1'], sprintf ('Y%d', k));
    end
    clock = str2num (timing{1}); if isscalar (clock), clock = [clock 0]; end
    expected = zeros (17, 6);
    for k = 0:16
      n = floor ((k * .25 - clock(2)) / clock(1) + 1e-9);
      if n < 0, continue; end
      t = clock(2) + n * clock(1);
      expected(k+1,:) = [mod(n, 4) < [1 3], sin([1 2] * t) + [3 4], [1 2] + (t >= [.3 1]) .* [4 3]];
    end
    assert (max (max (abs (run_output (name) - expected))) < 1e-12);
    for k = 1:3, assert (isequal (clock_of (octave, sprintf ('%s/S%d', name, k)), clock)); end
    clear cleanup
  end
end

function check_base_clock (octave)
  % Constant data take the fastest clock of the model. A Memory block runs at
  % every step, and a body has its own fastest clock.
  for memory = [false true]
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_stair (name, 'U', '[1 -2 0 3]', '.5'); add_stair (name, 'Gate', '[-1 1 1 -1]', '.5');
    add_block ('simulink/Sources/Constant', [name '/K'], 'Value', '[2 3]');
    add_block ('simulink/Discontinuities/Rate Limiter', [name '/Limit']); add_line (name, 'K/1', 'Limit/1');
    add_block ('simulink/Discrete/Difference', [name '/Change'], 'ICPrevInput', '[2 1]'); add_line (name, 'K/1', 'Change/1');
    add_counter (name, 'Count', 'Repeating Sequence Stair', '-1');
    body = [name '/Body']; add_block ('simulink/Ports & Subsystems/Enabled Subsystem', body);
    delete_line (body, 'In1/1', 'Out1/1');
    add_block ('simulink/Discontinuities/Rate Limiter', [body '/Limit']);
    add_line (body, 'In1/1', 'Limit/1'); add_line (body, 'Limit/1', 'Out1/1');
    add_line (name, 'K/1', 'Body/1'); add_line (name, 'Gate/1', 'Body/Enable');
    period = .5; ports = {'Limit/1', 'Change/1', 'Count/1', 'Body/1'};
    if memory
      add_block ('simulink/Discrete/Memory', [name '/Last']); add_line (name, 'U/1', 'Last/1');
      % It also does so in a body whose inputs are slower.
      body = [name '/Past']; add_block ('simulink/Ports & Subsystems/Enabled Subsystem', body);
      delete_line (body, 'In1/1', 'Out1/1'); add_block ('simulink/Discrete/Memory', [body '/Last']);
      add_line (body, 'In1/1', 'Last/1'); add_line (body, 'Last/1', 'Out1/1');
      add_line (name, 'U/1', 'Past/1'); add_line (name, 'Gate/1', 'Past/Enable');
      period = .25; ports = [ports {'Last/1', 'Past/1'}];
    end
    for k = 1:numel (ports), add_out (name, ports{k}, sprintf ('Y%d', k)); end
    expected = zeros (17, 9); runs = 0; u = [1 -2 0 3]; last = 0; past = [0 0];
    for k = 0:16
      n = floor (k * .25 / period + 1e-9); now = u(mod (floor (k / 2), 4) + 1);
      enabled = any (mod (floor (k / 2), 4) == [1 2]);
      if mod (k, 2) == 0 && enabled, runs = runs + 1; end
      if enabled, past = [past(2) now]; end
      expected(k+1,:) = [min([2 3], (n + 1) * period), (n == 0) * [0 2], mod(n, 4), min([2 3], runs * .5), last, past(1)];
      last = now;
    end
    y = run_output (name);
    assert (size (y, 2) == 7 + 2 * memory);
    assert (max (max (abs (y - expected(:,1:size (y, 2))))) < 1e-12);
    clear cleanup
  end
end

function add_vector (parent, block, values, timing)
  % One stair for each row of VALUES.
  add_block ('simulink/Signal Routing/Mux', [parent '/' block], 'Inputs', num2str (size (values, 1)));
  for k = 1:size (values, 1)
    part = sprintf ('%s%d', block, k);
    add_stair (parent, part, mat2str (values(k,:)), timing);
    add_line (parent, [part '/1'], sprintf ('%s/%d', block, k));
  end
end

function check_solvers (octave)
  % The discrete solvers take the same steps as any other solver of a model
  % without continuous states, and cannot integrate.
  for solver = {'FixedStepDiscrete', 'VariableStepDiscrete'}
    variable = strncmp (solver{1}, 'Var', 3);
    for source = {'stair', 'two', 'clock'}
      name = new_model (octave, solver{1});
      cleanup = onCleanup (@() close_system (name, 0));
      if variable, set_param (name, 'MaxStep', 'auto'); else, set_param (name, 'FixedStep', 'auto'); end
      assert (strcmp (get_param (name, 'Solver'), solver{1}));
      switch source{1}
        case 'stair', add_stair (name, 'U', '[1 2 3]', '.5'); times = 0:.5:4; expected = mod (0:8, 3) + 1;
        case 'two'
          add_stair (name, 'U', '[1 2 3]', '.5'); add_stair (name, 'V', '[1 2 3]', '.75');
          times = 0:.25:4; expected = mod (floor (times / .5), 3) + 1;
        case 'clock', add_block ('simulink/Sources/Clock', [name '/U']); times = (0:50) * .08; expected = times;
      end
      add_out (name, 'U/1', 'Y');
      [y, t] = run_output (name);
      if strcmp (source{1}, 'two') && variable
        assert (max (abs (y - mod (floor (t / .5 + 1e-9), 3) - 1)) < 1e-12);
      else
        assert (numel (t) == numel (times) && max (abs (t - times(:))) < 1e-12);
        assert (max (abs (y - expected(:))) < 1e-12);
      end
      add_block ('simulink/Sources/Constant', [name '/K']);
      add_block ('simulink/Continuous/Integrator', [name '/I']);
      add_line (name, 'K/1', 'I/1');
      if octave, id = 'ob_simulink:UnsupportedSolver'; else, id = 'Simulink:Engine:InvalidSolver'; end
      assert_error (@() sim (name), id);
      clear cleanup
    end
  end
end

function check_integrator_reset (octave)
  % Two major steps in a row are never edges of the same direction, so
  % negative, zero, positive resets once.
  signals = {[-1 0 1 1 1 1 1 1 1], [1 0 -1 -1 -1 1 0 0 -1], [-1 0 0 1 0 1 -1 0 1], [0 1 1 0 1 -1 1 0 -1]};
  for mode = {'rising', 'falling', 'either'}
    for k = 1:numel (signals)
      for context = {'plain', 'limited', 'virtual'}
        name = new_model (octave);
        cleanup = onCleanup (@() close_system (name, 0));
        add_stair (name, 'R', mat2str (signals{k}), '.25');
        add_block ('simulink/Sources/Constant', [name '/U']);
        parent = name;
        if strcmp (context{1}, 'virtual')
          parent = add_body (name, 'Subsystem');
          add_block ('simulink/Sources/In1', [parent '/In2']); add_line (name, 'R/1', 'Body/2');
        end
        add_block ('simulink/Continuous/Integrator', [parent '/I'], 'InitialCondition', '2', 'ExternalReset', mode{1});
        if strcmp (parent, name)
          add_line (name, 'U/1', 'I/1'); add_line (name, 'R/1', 'I/2'); add_out (name, 'I/1', 'Y');
        else
          add_line (parent, 'In1/1', 'I/1'); add_line (parent, 'In2/1', 'I/2'); add_line (parent, 'I/1', 'Out1/1');
          add_out (name, 'Body/1', 'Y');
        end
        high = Inf;
        if strcmp (context{1}, 'limited')
          set_param ([name '/I'], 'LimitOutput', 'on', 'UpperSaturationLimit', '2.6', 'LowerSaturationLimit', '0'); high = 2.6;
        end
        expected = reset_integral (signals{k}, mode{1}, high);
        assert (max (abs (run_output (name) - expected)) < 1e-12);
        clear cleanup
      end
    end
  end
end

function y = reset_integral (signal, mode, high)
  x = 2; y = zeros (17, 1); last = [false false];
  for k = 0:16
    now = signal(mod (k, 9) + 1);
    edge = [false false];
    if k > 0
      edge(1) = (before < 0 && now >= 0) || (before == 0 && now > 0);
      edge(2) = (before > 0 && now <= 0) || (before == 0 && now < 0);
      edge = edge & ~ last;
    end
    before = now; last = edge;
    hit = (edge(1) && ~ strcmp (mode, 'falling')) || (edge(2) && ~ strcmp (mode, 'rising'));
    if hit, x = 2; end
    y(k+1) = x;
    x = min (x + .25, high);
  end
end

function check_refusals (octave)
  % Settings that Simulink refuses too.
  if octave
    clock = 'ob_simulink:UnresolvedClock'; rates = 'ob_simulink:InconsistentSampleTimes';
  else
    clock = ''; rates = '';
  end
  for kind = {'Uniform Random Number', 'Random Number', 'Digital Clock', 'Pulse Generator'}
    name = new_model (octave, 'Variable');
    cleanup = onCleanup (@() close_system (name, 0));
    add_block (['simulink/Sources/' kind{1}], [name '/X']);
    if strcmp (kind{1}, 'Pulse Generator'), set_param ([name '/X'], 'PulseType', 'Sample based', 'PulseWidth', '1'); end
    set_param ([name '/X'], 'SampleTime', '-1');
    add_out (name, 'X/1', 'Y');
    % Simulink runs the random numbers at every step that it takes.
    if octave || isempty (strfind (kind{1}, 'Random')), assert_error (@() sim (name), clock); end
    clear cleanup
  end
  for context = {'Triggered', 'Function-Call'}
    for timing = {'0', '.5'}
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      add_block ('simulink/Sources/Ground', [name '/U']);
      body = add_body (name, context{1});
      add_out (name, 'Body/1', 'Y');
      assert_error (@() run_timed_constant (name, body, timing{1}), '');
      clear cleanup
    end
  end
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_stair (name, 'U', '[1 2]', '.5'); add_stair (name, 'V', '[0 1]', '.75');
  add_block ('simulink/Math Operations/MinMax Running Resettable', [name '/X']);
  add_line (name, 'U/1', 'X/1'); add_line (name, 'V/1', 'X/2'); add_out (name, 'X/1', 'Y');
  assert_error (@() sim (name), rates);
end

function run_timed_constant (name, body, timing)
  add_block ('simulink/Sources/Constant', [body '/K'], 'SampleTime', timing);
  add_line (body, 'K/1', 'Out1/1');
  sim (name);
end

function check_saved_models ()
  % The file holds the blocks at the clocks of the model, and loading gives
  % back the inherited settings.
  [name, expected] = mixed_model ();
  cleanup = onCleanup (@() close_system (name, 0));
  folder = tempname (); mkdir (folder);
  drop = onCleanup (@() confirm_remove (folder));
  file = fullfile (folder, [name '.mat']);
  save_system (name, file);
  close_system (name, 0);
  load_system (file);
  assert (strcmp (get_param ([name '/Body/C'], 'tsamp'), '-1'));
  assert (strcmp (get_param ([name '/H'], 'SampleTime'), '-1'));
  assert (strcmp (get_param ([name '/K'], 'SampleTime'), '[.5 .25]'));
  assert (strcmp (get_param ([name '/I'], 'ExternalReset'), 'rising'));
  assert (numel (find_system (name, 'SearchDepth', 1)) == 11);
  assert (isequal (run_output (name), expected));
  % The clock is found again after a change.
  set_param ([name '/U'], 'tsamp', '1');
  y = run_output (name);
  assert (isequal (y(:,2), floor ((0:16)' / 4) + 1));
  set_param ([name '/U'], 'tsamp', '.5');
  assert (isequal (run_output (name), expected));
end

function check_generated_code ()
  % The C code cannot have an Integrator with a reset next to a conditional
  % subsystem, so export them apart.
  for part = {'body', 'integrator'}
    [name, expected] = mixed_model (part{1});
    cleanup = onCleanup (@() close_system (name, 0));
    check_export (ob_simulink ('get_model', name), expected);
    set_param (name, 'SimulationMode', 'accelerator');
    out = sim (name);
    assert (max (abs (out.yout(:) - expected(:))) < 1e-12);
    assert (out.SimulationMetadata.Accelerated);
    clear cleanup
  end
end

function check_export (model, expected)
  folder = tempname (); mkdir (folder);
  drop = onCleanup (@() confirm_remove (folder));
  source = fullfile (folder, 'times.c'); binary = fullfile (folder, 'times.exe');
  ob_codegen (model, source, [0 4 .25], struct (), struct ('standalone', true));
  [status, text] = system (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE "%s" -lm -o "%s"', source, binary));
  assert (status == 0, text);
  [status, text] = system (['"' binary '"']);
  assert (status == 0);
  lines = strsplit (strtrim (text), sprintf ('\n'));
  values = str2num (strjoin (lines(~cellfun (@isempty, regexp (lines, '^[-+0-9.]'))), ';'));
  assert (size (values, 1) == size (expected, 1));
  for k = 1:size (expected, 2)
    column = max (abs (values - repmat (expected(:,k), 1, size (values, 2))), [], 1);
    assert (any (column < 1e-9));
  end
end

function check_native ()
  % The native profile keeps its defaults and refusals.
  profile = ob_simulink ('compatibility');
  restore = onCleanup (@() ob_simulink ('compatibility', profile));
  ob_simulink ('compatibility', 'native');
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Counter Limited', [name '/C']);
  assert (strcmp (get_param ([name '/C'], 'tsamp'), '1'));
  add_out (name, 'C/1', 'Y');
  message = '';
  try, set_param ([name '/C'], 'tsamp', '-1'); catch err, message = err.message; end
  assert (~ isempty (strfind (message, 'ob_counter_limited: require Ts > 0')));
  add_block ('simulink/Sources/Constant', [name '/K']);
  assert_error (@() get_param ([name '/K'], 'SampleTime'), 'ob_simulink:UnknownParameter');
  add_block ('simulink/Sources/Sine Wave', [name '/W']);
  assert_error (@() get_param ([name '/W'], 'SampleTime'), 'ob_simulink:UnknownParameter');
  assert_error (@() run_solver (name, 'FixedStepDiscrete'), 'ob_simulink:UnsupportedSolver');
end

function run_solver (name, solver)
  set_param ([name '/C'], 'tsamp', '.25');
  set_param (name, 'Solver', solver);
  sim (name);
end

function [name, expected] = mixed_model (part)
  % PART leaves out the Integrator (body) or the subsystem (integrator).
  if nargin < 1, part = 'both'; end
  name = new_model (true);
  add_stair (name, 'U', '[1 2 3 4 5 6 7 8 9]', '.5');
  body = add_body (name, 'Enabled');
  add_counter (body, 'C', 'Counter Limited', '-1'); add_line (body, 'C/1', 'Out1/1');
  add_block ('simulink/Discrete/Zero-Order Hold', [name '/H'], 'SampleTime', '-1'); add_line (name, 'U/1', 'H/1');
  add_block ('simulink/Sources/Constant', [name '/K'], 'Value', '3', 'SampleTime', '[.5 .25]');
  add_block ('simulink/Continuous/Integrator', [name '/I'], 'ExternalReset', 'rising');
  add_stair (name, 'R', '[-1 0 1 1 1 1 1 1]', '.25');
  add_line (name, 'K/1', 'I/1'); add_line (name, 'R/1', 'I/2');
  add_out (name, 'Body/1', 'Y'); add_out (name, 'H/1', 'Y2'); add_out (name, 'I/1', 'Y3');
  count = 0; y = 0; x = 0;
  for k = 0:16
    if control_at (k) > 0, y = count; count = mod (count + 1, 4); end
    if mod (k, 8) == 1, x = 0; end
    % The constant is zero until its first hit.
    expected(k+1,:) = [y, floor(k / 2) + 1, x];
    if k > 0, x = x + .75; end
  end
  if strcmp (part, 'body'), close_part (name, 'I', 'Y3'); expected = expected(:,1:2); end
  if strcmp (part, 'integrator'), close_part (name, 'Body', 'Y'); expected = expected(:,2:3); end
end

function close_part (name, block, port)
  delete_line (name, [block '/1'], [port '/1']);
  delete_block ([name '/' port]);
  if strcmp (block, 'Body'), delete_line (name, 'U/1', 'Body/1'); delete_line (name, 'Control/1', 'Body/Enable');
  else, delete_line (name, 'K/1', 'I/1'); delete_line (name, 'R/1', 'I/2'); end
  delete_block ([name '/' block]);
end

% Models

function name = new_model (octave, solver)
  persistent serial
  if isempty (serial), serial = 0; end
  serial = serial + 1;
  name = sprintf ('ob_times_%d', serial);
  if nargin < 2, solver = 'ode4'; end
  new_system (name);
  variable = strncmp (solver, 'Var', 3);
  if strcmp (solver, 'Variable'), solver = 'ode45'; end
  set_param (name, 'StartTime', '0', 'StopTime', '4', 'SaveFormat', 'Array');
  if ~ octave
    if variable, set_param (name, 'SolverType', 'Variable-step'); else, set_param (name, 'SolverType', 'Fixed-step'); end
    set_param (name, 'SolverPrmCheckMsg', 'none', 'InheritedTsInSrcMsg', 'none', 'UnconnectedInputMsg', 'none', ...
               'UnconnectedOutputMsg', 'none', 'SingleTaskRateTransMsg', 'none');
  end
  set_param (name, 'Solver', solver);
  if variable, set_param (name, 'MaxStep', '.2');
  else
    set_param (name, 'FixedStep', '.25');
    if ~ octave, set_param (name, 'SolverMode', 'SingleTasking'); end
  end
end

function body = add_body (name, kind)
  % A subsystem without a connection inside. Conditional ones get the
  % control_at signal, or a caller with a period of .5 s.
  P = 'simulink/Ports & Subsystems/';
  body = [name '/Body'];
  kind = strtok (kind);
  switch kind
    case 'Subsystem', block = 'Subsystem'; gate = '';
    case 'Function-Call', block = 'Function-Call Subsystem'; gate = '';
    case 'Atomic', block = 'Atomic Subsystem'; gate = '';
    case 'Enabled', block = 'Enabled Subsystem'; gate = 'Enable';
    case 'Resettable', block = 'Resettable Subsystem'; gate = 'Reset';
    case 'Triggered', block = 'Triggered Subsystem'; gate = 'Trigger';
  end
  add_block ([P block], body);
  delete_line (body, 'In1/1', 'Out1/1');
  if strcmp (kind, 'Function-Call')
    add_block ([P 'Function-Call Generator'], [name '/G'], 'SampleTime', '.5');
    add_line (name, 'G/1', 'Body/Trigger');
  elseif ~ isempty (gate)
    add_stair (name, 'Control', '[-1 1 1 1 -1 1 1 -1 -1]', '.25');
    add_line (name, 'Control/1', ['Body/' gate]);
  end
  if ~ isempty (find_system (name, 'SearchDepth', 1, 'Name', 'U')), add_line (name, 'U/1', 'Body/1'); end
end

function value = control_at (k)
  signal = [-1 1 1 1 -1 1 1 -1 -1];
  value = signal(mod (k, 9) + 1);
end

function add_counter (parent, block, kind, timing)
  % Every kind counts from 0 to 3.
  path = [parent '/' block];
  switch kind
    case 'Counter Limited', p = {'uplimit', '3'};
    case 'Counter Free-Running', p = {'NumBits', '2'};
    otherwise, p = {'OutValues', '[0 1 2 3]'};
  end
  add_block (['simulink/Sources/' kind], path, p{:}, 'tsamp', timing);
end

function add_stair (parent, block, values, timing)
  add_block ('simulink/Sources/Repeating Sequence Stair', [parent '/' block], 'OutValues', values, 'tsamp', timing);
end

function add_out (parent, port, block)
  add_block ('simulink/Sinks/Out1', [parent '/' block]);
  add_line (parent, port, [block '/1']);
end

function [y, t] = run_output (name)
  out = sim (name);
  if exist ('OCTAVE_VERSION', 'builtin') ~= 0, y = out.yout; t = out.tout;
  else, y = out.get ('yout'); t = out.get ('tout'); end
  y = double (y);
end

function clock = clock_of (octave, path)
  % The compiled sample times, without the order of the list.
  name = strtok (path, '/');
  if ~ octave
    feval (name, [], [], [], 'compile');
    stop = onCleanup (@() feval (name, [], [], [], 'term'));
  end
  clock = get_param (path, 'CompiledSampleTime');
  if iscell (clock), clock = cell2mat (clock(:)); end
  clock = sortrows (clock);
end

function assert_error (action, id)
  try
    action ();
  catch err
    if ~ isempty (id) && ~ strcmp (err.identifier, id)
      error ('test_ob_sample_times:WrongError', 'Expected %s, got %s: %s', id, err.identifier, err.message);
    end
    assert (~ isempty (err.identifier));
    return;
  end
  error ('test_ob_sample_times:NoError', 'Expected an error %s', id);
end

function confirm_remove (folder)
  delete (fullfile (folder, '*')); rmdir (folder);
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
