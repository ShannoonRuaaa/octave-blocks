function test_ob_memory_steps ()
  % A Memory block outputs its input of the previous solver step, also in
  % models with continuous states and under variable-step solvers.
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
  check_fixed ();
  check_variable ();
  check_located ();
  check_feedback ();
  check_inheritance ();
  check_bodies ();
  if octave, check_modes (); end
  disp ('Memory steps passed');
end

function check_fixed ()
  % One step of delay, for a clock, a state and a vector.
  name = memory_model ('5');
  for solver = {'ode1', 'ode3', 'ode4'}
    out = run (name, {'Solver', solver{1}, 'FixedStep', '.1'});
    near (out.tout, 0:.1:1, 1e-12);
    near (out.yout, [5 0:.1:.9], 1e-12);
    near (out.x(:,2), [7; out.x(1:end-1,1)], 0);
  end
  % A fixed-step solver keeps its steps with an explicit time vector.
  set_param (name, 'ReturnWorkspaceOutputs', 'off', 'SaveFormat', 'Array', 'Solver', 'ode4', 'FixedStep', '.1');
  [t, x, y] = sim (name, [0 .15 .6 .8]);
  near (t, 0:.1:.8, 1e-12);
  near (y, [5 0:.1:.7], 1e-12);
  close_system (name, 0);
end

function check_variable ()
  % The steps are MaxStep apart where the error control allows it.
  name = memory_model ('5');
  for solver = {'ode45', 'ode23'}
    out = run (name, {'Solver', solver{1}});
    near (out.tout(end), 1, 0);
    expect (max (diff (out.tout)) <= .02 + 1e-9, 'MaxStep');
    near (out.yout, [5; out.tout(1:end-1)], 1e-12);
    near (out.x(:,2), [7; out.x(1:end-1,1)], 1e-12);
  end
  % Requested times end a step too, and the other steps stay hidden.
  out = run (name, {'Solver', 'ode45', 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', '[0 .2 .6 1]'});
  near (out.tout, [0 .2 .6 1], 1e-12);
  near (out.yout(2:end), [.18 .58 .98], 1e-3);
  close_system (name, 0);
end

function check_located ()
  % Steps end just before, at and just after a Step.
  name = new_model ();
  put (name, 'Sources/Step', 'U', 'Time', '.35', 'SampleTime', '0');
  put (name, 'Discrete/Memory', 'M');
  put (name, 'Continuous/Integrator', 'X');
  put (name, 'Sinks/Out1', 'Y');
  wire (name, 'U/1>M/1 M/1>X/1 X/1>Y/1');
  e = 64 * eps (.35);
  out = run (name, {'Solver', 'ode45'});
  near (out.tout(18:22), [.34 .35-e .35 .35+e .37+e], 1e-15);
  near (out.yout(end), .65, 1e-9);
  out = run (name, {'Solver', 'ode45', 'ZeroCrossControl', 'DisableAll'});
  near (out.tout, 0:.02:1, 1e-12);
  near (out.yout(end), .62, 1e-9);
  close_system (name, 0);
end

function check_feedback ()
  % The block breaks an algebraic loop, and counts the steps.
  name = new_model ();
  put (name, 'Sources/Clock', 'T');
  put (name, 'Discrete/Memory', 'M');
  put (name, 'Math Operations/Bias', 'B', 'Bias', '1');
  put (name, 'Continuous/Integrator', 'X');
  put (name, 'Logic and Bit Operations/Compare To Constant', 'C', 'relop', '>=', 'const', '5');
  put (name, 'Sinks/Stop Simulation', 'Halt');
  put (name, 'Sinks/Out1', 'Y');
  wire (name, 'M/1>B/1 B/1>M/1 T/1>X/1 M/1>Y/1 M/1>C/1 C/1>Halt/1');
  out = run (name, {'Solver', 'ode4', 'FixedStep', '.1'});
  near (out.tout, 0:.1:.5, 1e-12);
  near (out.yout, 0:5, 0);
  out = run (name, {'Solver', 'ode45'});
  near (out.yout, 0:5, 0);
  near (out.tout, 0:.02:.1, 1e-12);
  close_system (name, 0);
end

function check_inheritance ()
  % With InheritSampleTime the block runs at the hits of a sampled input.
  name = new_model ();
  put (name, 'Sources/Clock', 'T');
  put (name, 'Discrete/Zero-Order Hold', 'H', 'SampleTime', '.2');
  put (name, 'Discrete/Memory', 'M', 'InitialCondition', '-1');
  put (name, 'Continuous/Integrator', 'X');
  put (name, 'Sinks/Out1', 'Y');
  wire (name, 'T/1>H/1 H/1>M/1 M/1>Y/1 T/1>X/1');
  value = get_param ([name '/M'], 'InheritSampleTime');
  expect (strcmp (value, 'off'), value);
  fixed = {'Solver', 'ode4', 'FixedStep', '.1', 'StopTime', '.6'};
  out = sim (name, 'SaveFormat', 'Array', fixed{:});
  near (out.yout, [-1 0 0 .2 .2 .4 .4], 1e-12);
  set_param ([name '/M'], 'InheritSampleTime', 'on');
  out = sim (name, 'SaveFormat', 'Array', fixed{:});
  near (out.yout, [-1 -1 0 0 .2 .2 .4], 1e-12);
  close_system (name, 0);
end

function check_bodies ()
  % A body that runs at a trigger or at its own period misses steps.
  cases = {'Triggered Subsystem', [0 0 9 9 9 9 .2], {}
           'Subsystem', [9 9 0 0 .2 .2 .4], {'TreatAsAtomicUnit', 'on', 'SystemSampleTime', '.2'}
           'Enabled Subsystem', [], {}
           'Function-Call Subsystem', [9 9 0 0 .2 .2 .4], {}};
  for k = 1:size (cases, 1)
    name = new_model ();
    put (name, 'Sources/Clock', 'T');
    put (name, ['Ports & Subsystems/' cases{k,1}], 'S', cases{k,3}{:});
    delete_line ([name '/S'], 'In1/1', 'Out1/1');
    put (name, 'Discrete/Memory', 'S/M', 'InitialCondition', '9');
    add_line ([name '/S'], 'In1/1', 'M/1');
    add_line ([name '/S'], 'M/1', 'Out1/1');
    put (name, 'Continuous/Integrator', 'X');
    put (name, 'Sinks/Out1', 'Y');
    wire (name, 'T/1>S/1 S/1>Y/1 T/1>X/1');
    settings = {'StopTime', '.6', 'SaveFormat', 'Array', 'Solver', 'ode4', 'FixedStep', '.1'};
    if k == 1
      put (name, 'Sources/Pulse Generator', 'E', 'PulseType', 'Time based', 'Period', '.4', 'PulseWidth', '50', 'PhaseDelay', '.2');
      add_line (name, 'E/1', 'S/Trigger');
    elseif k == 3
      put (name, 'Sources/Step', 'E', 'Time', '.25', 'SampleTime', '0');
      add_line (name, 'E/1', 'S/Enable');
      out = sim (name, settings{:});
      near (out.yout, [0 0 0 9 .3 .4 .5], 1e-12);
      close_system (name, 0);
      continue;
    end
    if k == 4
      put (name, 'Ports & Subsystems/Function-Call Generator', 'E', 'sample_time', '.2');
      add_line (name, 'E/1', 'S/Trigger');
    end
    failed = false;
    try, sim (name, settings{:}); catch, failed = true; end
    expect (failed, cases{k,1});
    set_param ([name '/S/M'], 'InheritSampleTime', 'on');
    out = sim (name, settings{:});
    near (out.yout, cases{k,2}, 1e-12);
    close_system (name, 0);
  end
end

function check_modes ()
  % Fixed steps are compiled; variable steps are interpreted, with a note.
  name = memory_model ('5');
  set_param (name, 'SimulationMode', 'accelerator');
  fast = run (name, {'Solver', 'ode45'});
  expect (~fast.SimulationMetadata.Accelerated, 'variable-step accelerator');
  expect (~isempty (fast.SimulationMetadata.ExecutionInfo.WarningDiagnostics), 'accelerator note');
  near (fast.yout, [5; fast.tout(1:end-1)], 1e-12);
  fast = run (name, {'Solver', 'ode4', 'FixedStep', '.1'});
  near (fast.yout, [5 0:.1:.9], 1e-12);
  close_system (name, 0);
  % Native mode keeps its restriction to discrete models.
  ob_simulink ('compatibility', 'native');
  name = new_model ();
  put (name, 'Sources/Clock', 'T');
  put (name, 'Discrete/Memory', 'M');
  put (name, 'Continuous/Integrator', 'X');
  wire (name, 'T/1>M/1 M/1>X/1');
  found = 'no error';
  try, run (name, {'Solver', 'ode45'}); catch err, found = err.identifier; end
  expect (strcmp (found, 'ob_simulink:UnsupportedFeature'), found);
  close_system (name, 0);
  ob_simulink ('compatibility', 'R2026b');
end

function name = memory_model (initial)
  % Memory of the clock, and of a state that is logged next to it.
  name = new_model ();
  put (name, 'Sources/Clock', 'T');
  put (name, 'Discrete/Memory', 'M', 'InitialCondition', initial);
  put (name, 'Math Operations/Gain', 'K', 'Gain', '-2');
  put (name, 'Continuous/Integrator', 'X', 'InitialCondition', '2');
  put (name, 'Discrete/Memory', 'N', 'InitialCondition', '7');
  put (name, 'Signal Routing/Mux', 'V', 'Inputs', '2');
  put (name, 'Sinks/To Workspace', 'W', 'VariableName', 'w', 'SaveFormat', 'Timeseries');
  put (name, 'Sinks/Out1', 'Y');
  wire (name, 'T/1>M/1 M/1>Y/1 X/1>K/1 K/1>X/1 X/1>N/1 X/1>V/1 N/1>V/2 V/1>W/1');
end

function name = new_model ()
  name = 'ob_audit_memory';
  try, close_system (name, 0); catch, end
  new_system (name);
end

function put (name, source, target, varargin)
  add_block (['simulink/' source], [name '/' target], varargin{:});
end

function wire (name, lines)
  lines = strsplit (lines, ' ');
  for k = 1:numel (lines)
    ends = strsplit (lines{k}, '>');
    add_line (name, ends{1}, ends{2});
  end
end

function out = run (name, settings)
  result = sim (name, 'StopTime', '1', 'SaveFormat', 'Array', settings{:});
  out = struct ('tout', result.tout, 'yout', result.yout, 'x', [], 'SimulationMetadata', []);
  out.SimulationMetadata = result.SimulationMetadata;
  try, data = result.w.Data; out.x = data; catch, end
end

function near (actual, expected, tolerance)
  actual = double (actual(:)); expected = expected(:);
  expect (numel (actual) == numel (expected), sprintf ('%d values, not %d', numel (actual), numel (expected)));
  expect (all (abs (actual - expected) <= tolerance), sprintf ('difference %g', max (abs (actual - expected))));
end

function expect (condition, text)
  if ~condition, error ('test_ob_memory_steps:Failed', 'Memory check failed: %s', text); end
end

function finish_test (octave, previous)
  try, close_system ('ob_audit_memory', 0); catch, end
  if octave, ob_simulink ('compatibility', previous); end
end
