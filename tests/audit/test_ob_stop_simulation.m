function test_ob_stop_simulation ()
  % The Stop Simulation block ends a run at the first step at which its
  % input is not zero. The expected times follow from each condition.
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
  check_conditions ();
  check_inputs ();
  check_sources ();
  check_subsystems ();
  check_sampled ();
  check_times ();
  check_reload (octave);
  if octave, check_modes (); check_refusals (); check_runtime (); end
  disp ('Stop Simulation passed');
end

function check_conditions ()
  % A located condition, one that is not located, and one of a state.
  name = clock_model ('.35');
  check_run (name, fixed (), 0:.1:.4, 'ModelStop');
  e = 64 * eps (.35);
  check_run (name, {'Solver', 'ode45'}, [0:.02:.34 .35-e .35], 'ModelStop');
  check_run (name, {'Solver', 'ode23', 'MaxStep', '.1'}, [0:.1:.3 .35-e .35], 'ModelStop');
  check_run (name, {'Solver', 'ode45', 'ZeroCrossControl', 'DisableAll'}, 0:.02:.36, 'ModelStop');
  set_param ([name '/C'], 'const', '1');
  check_run (name, fixed (), 0:.1:1, 'ModelStop');
  set_param ([name '/C'], 'const', '1.5');
  check_run (name, fixed (), 0:.1:1, 'ReachedStopTime');
  check_run (name, {'Solver', 'ode45'}, 0:.02:1, 'ReachedStopTime');
  close_system (name, 0);

  name = new_model ();
  put (name, 'Sources/Constant', 'K', 'Value', '-2');
  put (name, 'Continuous/Integrator', 'X', 'InitialCondition', '1');
  put (name, 'Logic and Bit Operations/Compare To Constant', 'C', 'relop', '<=', 'const', '.3');
  put (name, 'Sinks/Stop Simulation', 'Halt');
  put (name, 'Sinks/Out1', 'Y');
  wire (name, 'K/1>X/1 X/1>C/1 C/1>Halt/1 X/1>Y/1');
  out = check_run (name, fixed (), 0:.1:.4, 'ModelStop');
  near (out.yout, 1 - 2*out.tout, 1e-12);
  out = run (name, {'Solver', 'ode45'});
  near (out.tout(end), .35, 1e-9);
  near (out.yout(end), .3, 1e-9);
  close_system (name, 0);
end

function check_inputs ()
  % Any element stops the run, whatever its sign and size.
  name = new_model ();
  put (name, 'Sources/Clock', 'T');
  put (name, 'Sources/Constant', 'C', 'Value', '0');
  put (name, 'Sinks/Stop Simulation', 'Halt');
  put (name, 'Sinks/Out1', 'Y');
  wire (name, 'T/1>Y/1 C/1>Halt/1');
  for value = {'1', '-1', '1e-300', '[0 0 2]', '[0 0;0 -1]'}
    set_param ([name '/C'], 'Value', value{1});
    check_run (name, fixed (), 0, 'ModelStop');
    check_run (name, {'Solver', 'ode45'}, 0, 'ModelStop');
  end
  set_param ([name '/C'], 'Value', '[0 0;0 0]');
  check_run (name, fixed (), 0:.1:1, 'ReachedStopTime');
  close_system (name, 0);
  % The first of two blocks ends the run, and the metadata name it.
  name = clock_model ('.55');
  put (name, 'Logic and Bit Operations/Compare To Constant', 'D', 'relop', '>=', 'const', '.35');
  put (name, 'Sinks/Stop Simulation', 'Second');
  wire (name, 'T/1>D/1 D/1>Second/1');
  out = check_run (name, fixed (), 0:.1:.4, 'ModelStop');
  text = out.SimulationMetadata.ExecutionInfo.StopEventDescription;
  expect (strcmp (text, ['Stop requested by ' name '/Second']), text);
  close_system (name, 0);
end

function check_sources ()
  % A Step is located at its time, also with a negative final value.
  name = new_model ();
  put (name, 'Sources/Clock', 'T');
  put (name, 'Sources/Step', 'C', 'Time', '.33', 'After', '-.5', 'SampleTime', '0');
  put (name, 'Sinks/Stop Simulation', 'Halt');
  put (name, 'Sinks/Out1', 'Y');
  wire (name, 'T/1>Y/1 C/1>Halt/1');
  check_run (name, fixed (), 0:.1:.4, 'ModelStop');
  check_run (name, {'Solver', 'ode45'}, [0:.02:.32 .33-64*eps(.33) .33], 'ModelStop');
  close_system (name, 0);
end

function check_subsystems ()
  % The block acts only while its subsystem runs.
  kinds = {'Subsystem', '', .4, .35
           'Enabled Subsystem', 'Enable', .6, .55
           'Triggered Subsystem', 'Trigger', .6, .55
           'Resettable Subsystem', 'Reset', .4, .35};
  for k = 1:size (kinds, 1)
    name = nested_model (kinds{k,1}, kinds{k,2}, {'Time', '.55'});
    out = check_run (name, fixed (), 0:.1:kinds{k,3}, 'ModelStop');
    text = out.SimulationMetadata.ExecutionInfo.StopEventDescription;
    expect (strcmp (text, ['Stop requested by ' name '/S/Halt']), text);
    out = run (name, {'Solver', 'ode45'});
    near (out.tout(end), kinds{k,4}, 1e-12);
    close_system (name, 0);
  end
  % A long step that ends at the Step still locates the earlier condition.
  name = nested_model ('Enabled Subsystem', 'Enable', {'Time', '.55'});
  e = 64 * eps (.35); f = 64 * eps (.55);
  check_run (name, {'Solver', 'ode45', 'MaxStep', '1'}, [0 .35-e .35 .35+e .55-f .55], 'ModelStop');
  close_system (name, 0);
  % Never enabled while the condition holds.
  name = nested_model ('Enabled Subsystem', 'Enable', {'Time', '.25', 'Before', '1', 'After', '0'});
  check_run (name, fixed (), 0:.1:1, 'ReachedStopTime');
  close_system (name, 0);
  % A periodic atomic subsystem tests the condition at its own hits.
  name = nested_model ('Subsystem', '', {});
  set_param ([name '/S'], 'TreatAsAtomicUnit', 'on', 'SystemSampleTime', '.2');
  set_param ([name '/C'], 'const', '.25');
  check_run (name, fixed (), 0:.1:.4, 'ModelStop');
  close_system (name, 0);
end

function check_sampled ()
  % A sampled condition changes at its hits only.
  name = clock_model ('.25');
  delete_line (name, 'T/1', 'C/1');
  put (name, 'Discrete/Zero-Order Hold', 'H', 'SampleTime', '.2');
  put (name, 'Sinks/To Workspace', 'W', 'VariableName', 'w', 'SaveFormat', 'Timeseries');
  wire (name, 'T/1>H/1 H/1>C/1 H/1>W/1');
  out = check_run (name, fixed (), 0:.1:.4, 'ModelStop');
  near (out.w.Time, [0 .2 .4], 1e-12);
  near (out.w.Data, [0 .2 .4], 1e-12);
  out = check_run (name, {'Solver', 'ode45'}, 0:.02:.4, 'ModelStop');
  near (out.w.Time, [0 .2 .4], 1e-12);
  % An inherited Unit Delay runs at the clock of the compared signal.
  delete_line (name, 'C/1', 'Halt/1');
  put (name, 'Discrete/Unit Delay', 'D', 'SampleTime', '-1');
  wire (name, 'C/1>D/1 D/1>Halt/1');
  check_run (name, fixed (), 0:.1:.6, 'ModelStop');
  close_system (name, 0);
  % A purely discrete model steps from hit to hit.
  name = new_model ();
  put (name, 'Sources/Constant', 'K', 'Value', '1');
  put (name, 'Math Operations/Add', 'S');
  put (name, 'Discrete/Unit Delay', 'Z', 'SampleTime', '.3');
  put (name, 'Discrete/Unit Delay', 'D', 'SampleTime', '.2');
  put (name, 'Logic and Bit Operations/Compare To Constant', 'C', 'relop', '>=', 'const', '2');
  put (name, 'Sinks/Stop Simulation', 'Halt');
  put (name, 'Sinks/Out1', 'Y');
  wire (name, 'K/1>S/1 Z/1>S/2 S/1>Z/1 Z/1>C/1 C/1>Halt/1 S/1>D/1 D/1>Y/1');
  check_run (name, {'Solver', 'ode45'}, [0 .2 .3 .4 .6], 'ModelStop');
  check_run (name, {'Solver', 'ode45', 'MaxStep', '.05'}, 0:.05:.6, 'ModelStop');
  close_system (name, 0);
end

function check_times ()
  % Start times, requested output times and an explicit time vector.
  name = clock_model ('.35');
  check_run (name, [fixed() {'StartTime', '.2'}], .2:.1:.4, 'ModelStop');
  check_run (name, [fixed() {'StartTime', '.5'}], .5, 'ModelStop');
  check_run (name, {'Solver', 'ode45', 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', '[0 .2 .6 1]'}, [0 .2], 'ModelStop');
  set_param (name, 'ReturnWorkspaceOutputs', 'off', 'SaveFormat', 'Array', 'Solver', 'ode4', 'FixedStep', '.1');
  [t, x, y] = sim (name, [0 .15 .6 .8]);
  near (t, 0:.1:.4, 1e-12);
  near (y, 0:.1:.4, 1e-12);
  close_system (name, 0);
end

function check_reload (octave)
  % The block survives save_system, also after a run.
  name = nested_model ('Subsystem', '', {});
  run (name, fixed ());
  folder = tempname ();
  mkdir (folder);
  extension = '.slx';
  if octave, extension = '.mat'; end
  file = fullfile (folder, [name extension]);
  save_system (name, file);
  close_system (name, 0);
  load_system (file);
  kind = get_param ([name '/S/Halt'], 'BlockType');
  expect (strcmp (kind, 'Stop'), kind);
  check_run (name, fixed (), 0:.1:.4, 'ModelStop');
  close_system (name, 0);
  delete (file);
  rmdir (folder);
end

function check_modes ()
  % The compiled modes report that they interpret such a model.
  name = clock_model ('.35');
  for settings = {fixed(), {'Solver', 'ode45'}}
    normal = run (name, settings{1});
    fast = run (name, [settings{1} {'SimulationMode', 'accelerator'}]);
    expect (isequal (normal.tout, fast.tout) && isequal (normal.yout, fast.yout), 'accelerator');
    info = fast.SimulationMetadata;
    expect (~info.Accelerated && ~isempty (info.ExecutionInfo.WarningDiagnostics), 'accelerator note');
  end
  close_system (name, 0);
  % Repeated bodies cannot hold the block.
  for kind = {'For Each Subsystem', 'For Iterator Subsystem'}
    name = nested_model (kind{1}, '', {});
    expect_error (@() run (name, fixed ()), 'ob_simulink:UnsupportedFeature');
    close_system (name, 0);
  end
  % Native mode has no such block.
  ob_simulink ('compatibility', 'native');
  name = new_model ();
  expect_error (@() add_block ('simulink/Sinks/Stop Simulation', [name '/Halt']), 'ob_simulink:UnsupportedBlock');
  close_system (name, 0);
  ob_simulink ('compatibility', 'R2026b');
end

function check_refusals ()
  % The other runners refuse the block instead of ignoring it.
  name = clock_model ('.35');
  model = ob_simulink ('get_model', name);
  close_system (name, 0);
  folder = tempname ();
  mkdir (folder);
  file = fullfile (folder, 'halt.c');
  expect_error (@() ob_codegen (model, file, [0 1 .1]), 'ob_codegen:Unsupported');
  expect (~exist (file, 'file'), 'generated file');
  rmdir (folder);
  expect_error (@() ob_run_logged (model, 0:.1:1, 1), 'ob_native:Unsupported');
  expect_error (@() ob_accelerate (model, 0:.1:1), 'octave_blocks:accelerate_unsupported');
  reference = ob_run (model, 0:.1:1);
  near (reference.t, 0:.1:.4, 1e-12);
  for mode = {'auto', 'octave'}
    result = ob_run (model, 0:.1:1, struct ('accelerate', mode{1}));
    expect (isequal (result.t, reference.t) && isequal (result.values, reference.values), mode{1});
  end
end

function check_runtime ()
  % A step ends at the hit that stops and leaves its input context as it was.
  name = clock_model ('.25');
  delete_line (name, 'T/1', 'C/1');
  put (name, 'Discrete/Zero-Order Hold', 'H', 'SampleTime', '.2');
  wire (name, 'T/1>H/1 H/1>C/1');
  model = ob_simulink ('get_model', name);
  close_system (name, 0);
  runtime = ob_runtime_init (model, 0);
  before = runtime;
  after = ob_runtime_step (runtime, 1);
  expect (isequal (runtime, before), 'context');
  near (after.time, .4, 1e-12);
end

function name = clock_model (level)
  name = new_model ();
  put (name, 'Sources/Clock', 'T');
  put (name, 'Logic and Bit Operations/Compare To Constant', 'C', 'relop', '>=', 'const', level);
  put (name, 'Sinks/Stop Simulation', 'Halt');
  put (name, 'Sinks/Out1', 'Y');
  wire (name, 'T/1>C/1 C/1>Halt/1 T/1>Y/1');
end

function name = nested_model (kind, port, control)
  name = new_model ();
  put (name, 'Sources/Clock', 'T');
  put (name, 'Logic and Bit Operations/Compare To Constant', 'C', 'relop', '>=', 'const', '.35');
  put (name, ['Ports & Subsystems/' kind], 'S');
  put (name, 'Sinks/Stop Simulation', 'S/Halt');
  put (name, 'Sinks/Out1', 'Y');
  add_line ([name '/S'], 'In1/1', 'Halt/1');
  wire (name, 'T/1>C/1 C/1>S/1 T/1>Y/1');
  if ~isempty (port)
    put (name, 'Sources/Step', 'E', 'SampleTime', '0', control{:});
    add_line (name, 'E/1', ['S/' port]);
  end
end

function name = new_model ()
  name = 'ob_audit_stop';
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

function settings = fixed ()
  settings = {'Solver', 'ode4', 'FixedStep', '.1'};
end

function out = run (name, settings)
  out = sim (name, 'StopTime', '1', 'SaveFormat', 'Array', settings{:});
end

function out = check_run (name, settings, times, event)
  out = run (name, settings);
  near (out.tout, times, 1e-12);
  expect (size (out.yout, 1) == numel (times), 'yout rows');
  found = out.SimulationMetadata.ExecutionInfo.StopEvent;
  expect (strcmp (found, event), [event ', not ' found]);
end

function near (actual, expected, tolerance)
  actual = double (actual(:)); expected = expected(:);
  expect (numel (actual) == numel (expected), sprintf ('%d values, not %d', numel (actual), numel (expected)));
  expect (all (abs (actual - expected) <= tolerance), sprintf ('difference %g', max (abs (actual - expected))));
end

function expect_error (action, identifier)
  found = 'no error';
  try, action (); catch err, found = err.identifier; end
  expect (strcmp (found, identifier), [identifier ', not ' found]);
end

function expect (condition, text)
  if ~condition, error ('test_ob_stop_simulation:Failed', 'Stop Simulation check failed: %s', text); end
end

function finish_test (octave, previous)
  try, close_system ('ob_audit_stop', 0); catch, end
  if octave, ob_simulink ('compatibility', previous); end
end
