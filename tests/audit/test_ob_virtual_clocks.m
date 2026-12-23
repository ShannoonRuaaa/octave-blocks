function test_ob_virtual_clocks ()
  % Same traces in MATLAB and Octave. The inner and outer transfers
  % consume different rates even though both paths cross the same body.
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_virtual_rates';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name, a, b);
  sub = [name '/Paths'];
  add_block ('built-in/SubSystem', sub);
  add ('Sources/In1', 'Paths/InA');
  add ('Sources/In1', 'Paths/InB');
  add ('Sinks/Out1', 'Paths/OutA');
  add ('Sinks/Out1', 'Paths/OutB');
  add ('Ports & Subsystems/Subsystem', 'Paths/Pass');
  add ('Math Operations/Gain', 'Paths/Scale', 'Gain', '2');
  for id = {'Paths/Inner', 'Outer'}
    add ('Signal Attributes/Rate Transition', id{1}, 'OutPortSampleTime', '0.25', ...
         'InitialCondition', '5', 'Integrity', 'on', 'Deterministic', 'on');
    if octave, set_param ([name '/' id{1}], 'OctaveInputSampleTime', 'auto'); end
  end
  add_line (sub, 'InA/1', 'Pass/1');
  add_line (sub, 'Pass/1', 'Inner/1');
  add_line (sub, 'Inner/1', 'OutA/1');
  add_line (sub, 'InB/1', 'Scale/1');
  add_line (sub, 'Scale/1', 'OutB/1');
  add ('Sinks/Out1', 'First');
  add ('Sinks/Out1', 'Second');
  add ('Discrete/Zero-Order Hold', 'A', 'SampleTime', '0.5');
  add ('Discrete/Zero-Order Hold', 'B', 'SampleTime', '0.75');
  add ('Sources/Clock', 'Time');
  wire ('Paths/1', 'First/1');
  wire ('Paths/2', 'Outer/1');
  wire ('Outer/1', 'Second/1');
  wire ('A/1', 'Paths/1');
  wire ('B/1', 'Paths/2');
  wire ('Time/1', 'A/1');
  wire ('Time/1', 'B/1');
  set_param (name, 'StopTime', '3', 'Solver', 'ode4', 'FixedStep', '0.25', 'SaveFormat', 'Array');
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', ...
               'SaveTime', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
  for period = [.5 1]
    set_param ([name '/A'], 'SampleTime', num2str (period));
    out = sim (name);
    t = (0:.25:3)';
    expected = [prior(t, period, 1), prior(t, .75, 2)];
    assert (isequal (out.tout(:), t));
    assert (isequal (out.yout, expected));
    if octave
      model = ob_simulink ('get_model', name);
      result = ob_accelerate (model, t');
      assert (isequal (cell2mat (result.values(:,3:4)), expected));
    end
  end
  if ~octave
    feval (name, [], [], [], 'compile');
    stop = onCleanup (@() feval (name, [], [], [], 'term'));
  end
  paths = {'A','B','Paths','Paths/Pass','Paths/InA','Paths/Inner','Paths/Scale','Outer','Second','Time'};
  expected = {{[0 0];[1 0]}, {[0 0];[.75 0]}, {[.25 0];[.75 0];[1 0]}, ...
              [1 0], [1 0], {[.25 0];[1 0]}, [.75 0], {[.25 0];[.75 0]}, [.25 0], [0 0]};
  fullpaths = strcat ([name '/'], paths);
  actual = get_param (fullpaths, 'CompiledSampleTime');
  for k = 1:numel (paths)
    assert (isequal (actual{k}, expected{k}), paths{k});
  end
  if ~octave, clear stop; end
  % A downstream discrete PI must integrate on the second output's
  % clock, not on the solver grid or the first output's clock.
  add ('Discrete/Discrete PID Controller', 'PI', 'SampleTime', '-1', ...
       'P', '1', 'I', '1', 'D', '0');
  add ('Sinks/Out1', 'Third');
  wire ('Paths/2', 'PI/1');
  wire ('PI/1', 'Third/1');
  out = sim (name);
  k = floor (t / .75);
  assert (isequal (out.yout(:,3), 1.5*k + .75*1.5*k.*(k-1)/2));
  if ~octave
    feval (name, [], [], [], 'compile');
    stop = onCleanup (@() feval (name, [], [], [], 'term'));
  end
  assert (isequal (get_param ([name '/PI'], 'CompiledSampleTime'), [.75 0]));
  assert (isequal (get_param ([name '/Third'], 'CompiledSampleTime'), [.75 0]));
  if ~octave, clear stop; end
  % A transfer after an inherited controller must use that same clock.
  delete_line (name, 'PI/1', 'Third/1');
  add ('Signal Attributes/Rate Transition', 'AfterPI', 'OutPortSampleTime', '0.25', ...
       'InitialCondition', '5', 'Integrity', 'on', 'Deterministic', 'on');
  if octave, set_param ([name '/AfterPI'], 'OctaveInputSampleTime', 'auto'); end
  wire ('PI/1', 'AfterPI/1');
  wire ('AfterPI/1', 'Third/1');
  delayed = sim (name);
  assert (isequal (delayed.yout(:,3), [5;5;5;out.yout(1:end-3,3)]));
  if octave
    model = ob_simulink ('get_model', name);
    compiled = ob_accelerate (model, t');
    sinks = find (strcmp ({model.blocks.type}, 'Outport'));
    assert (isequal (cell2mat (compiled.values(:,sinks)), delayed.yout));
    delete_line (sub, 'Scale/1', 'OutB/1');
    add ('Math Operations/Sum', 'Paths/Mixed');
    add_line (sub, 'Scale/1', 'Mixed/1');
    add_line (sub, 'InA/1', 'Mixed/2');
    add_line (sub, 'Mixed/1', 'OutB/1');
    try
      sim (name);
      error ('Unresolved mixed clocks accepted');
    catch err
      assert (strcmp (err.identifier, 'ob_simulink:InvalidParameter'), err.message);
      assert (~isempty (strfind (err.message, 'cannot infer the input rate of Outer')));
    end
  end
  disp ('Virtual boundary clock checks passed');
end

function finish_test (name, octave, previous)
  close_system (name, 0);
  if octave, ob_simulink ('compatibility', previous); end
end

function y = prior (t, period, gain)
  y = gain * period * (floor (t / period) - 1);
  y(t < period) = 5;
end
