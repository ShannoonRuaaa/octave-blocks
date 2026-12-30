function test_ob_mixed_pid_clocks ()
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_mixed_pid';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name, a, b);
  sub = [name '/Paths'];
  add_block ('built-in/SubSystem', sub);
  add ('Sources/In1', 'Paths/A');
  add ('Sources/In1', 'Paths/B');
  add ('Math Operations/Sum', 'Paths/Mix');
  add ('Sinks/Out1', 'Paths/Pass');
  add ('Sinks/Out1', 'Paths/Total');
  add_line (sub, 'A/1', 'Pass/1');
  add_line (sub, 'A/1', 'Mix/1');
  add_line (sub, 'B/1', 'Mix/2');
  add_line (sub, 'Mix/1', 'Total/1');
  add ('Sources/Clock', 'Time');
  add ('Discrete/Zero-Order Hold', 'Left', 'SampleTime', '.5');
  add ('Discrete/Zero-Order Hold', 'Right', 'SampleTime', '.75');
  add ('Discrete/Discrete PID Controller', 'PID', 'SampleTime', '-1', ...
       'P', '1', 'I', '1', 'D', '.25', 'N', '2');
  add ('Sinks/Out1', 'Y');
  wire ('Time/1', 'Left/1');
  wire ('Time/1', 'Right/1');
  wire ('Left/1', 'Paths/1');
  wire ('Right/1', 'Paths/2');
  wire ('Paths/2', 'PID/1');
  wire ('PID/1', 'Y/1');
  add ('Signal Attributes/Rate Transition', 'Transfer', 'OutPortSampleTime', '.125', ...
       'Integrity', 'on', 'Deterministic', 'on', 'InitialCondition', '7');
  if octave, set_param ([name '/Transfer'], 'OctaveInputSampleTime', 'auto'); end
  add ('Sinks/Out1', 'Z');
  wire ('PID/1', 'Transfer/1');
  wire ('Transfer/1', 'Z/1');
  set_param (name, 'StopTime', '3', 'Solver', 'ode4', 'FixedStep', '.125', 'SaveFormat', 'Array');
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', ...
               'ReturnWorkspaceOutputs', 'on', 'EnableMultiTasking', 'off');
  end
  % Change the upstream clock, then override and restore inheritance.
  for pair = [.75 1 .375 .75 .75; -1 -1 -1 .5 -1]
    period = pair(1);
    set_param ([name '/PID'], 'SampleTime', num2str (pair(2)));
    set_param ([name '/Right'], 'SampleTime', num2str (period));
    out = sim (name);
    t = (0:.125:3)';
    dt = gcd (4, round (8*period)) / 8;
    if pair(2) > 0, dt = pair(2); end
    hits = (0:dt:3)';
    u = .5*floor (hits/.5) + period*floor (hits/period);
    y = zeros (size (u));
    integral = 0;
    filtered = 0;
    for k = 1:numel (hits)
      derivative = 2 * (.25*u(k) - filtered);
      y(k) = u(k) + integral + derivative;
      integral = integral + dt*u(k);
      filtered = filtered + dt*derivative;
    end
    current = y(1 + floor (t/dt));
    if dt > .125
      prior = [7; y(1:end-1)];
      transferred = prior(1 + floor (t/dt));
      clocks = {[.125 0]; [dt 0]};
    else
      transferred = current;
      clocks = [dt 0];
    end
    expected = [current transferred];
    assert (isequal (out.yout, expected), 'Incorrect PID trajectory');
    if ~octave
      feval (name, [], [], [], 'compile');
      stop = onCleanup (@() feval (name, [], [], [], 'term'));
    end
    assert (isequal (get_param ([name '/PID'], 'CompiledSampleTime'), [dt 0]));
    assert (isequal (get_param ([name '/Transfer'], 'CompiledSampleTime'), clocks));
    if octave
      model = ob_simulink ('get_model', name);
      sinks = find (strcmp ({model.blocks.type}, 'Outport'));
      idx = [1 2 5 8 13 19 25];
      for solver = {'rk4', 'ode45'}
        opts = struct ('solver', solver{1});
        r = ob_run (model, t(idx)', opts);
        c = ob_accelerate (model, t(idx)', opts);
        assert (isequal (cell2mat (r.values(:,sinks)), expected(idx,:)));
        assert (isequal (cell2mat (c.values(:,sinks)), expected(idx,:)));
      end
    else
      clear stop;
    end
  end
  disp ('Mixed PID clocks passed');
end

function finish_test (name, octave, previous)
  close_system (name, 0);
  if octave, ob_simulink ('compatibility', previous); end
end
