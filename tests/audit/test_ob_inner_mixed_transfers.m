function test_ob_inner_mixed_transfers ()
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    restore = onCleanup (@() ob_simulink ('compatibility', previous));
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
  end
  for kind = {'Subsystem', 'Enabled Subsystem', 'Resettable Subsystem'}
    check_body (kind{1}, octave);
  end
end

function check_body (kind, octave)
  name = 'ob_inner_mixed';
  new_system (name);
  cleanup = onCleanup (@() close_system (name, 0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name, a, b);
  add (['Ports & Subsystems/' kind], 'Body');
  body = [name '/Body'];
  delete_line (body, 'In1/1', 'Out1/1');
  add ('Sources/In1', 'Body/In2');
  add ('Math Operations/Sum', 'Body/Mix');
  add ('Signal Attributes/Rate Transition', 'Body/Transfer', ...
       'OutPortSampleTime', '.125', 'InitialCondition', '7', ...
       'Integrity', 'on', 'Deterministic', 'on');
  if octave, set_param ([body '/Transfer'], 'OctaveInputSampleTime', 'auto'); end
  add_line (body, 'In1/1', 'Mix/1');
  add ('Ports & Subsystems/Subsystem', 'Body/Pass');
  add_line (body, 'In2/1', 'Pass/1');
  add_line (body, 'Pass/1', 'Mix/2');
  add_line (body, 'Mix/1', 'Transfer/1');
  add_line (body, 'Transfer/1', 'Out1/1');
  add ('Math Operations/Product', 'Body/Product');
  add ('Math Operations/Gain', 'Body/Scale', 'Gain', '2');
  add ('Signal Attributes/Rate Transition', 'Body/Fast', ...
       'OutPortSampleTime', '.125', 'InitialCondition', '-2', ...
       'Integrity', 'on', 'Deterministic', 'on');
  if octave, set_param ([body '/Fast'], 'OctaveInputSampleTime', 'auto'); end
  add ('Sinks/Out1', 'Body/Out2');
  add_line (body, 'In1/1', 'Product/1');
  add_line (body, 'Pass/1', 'Product/2');
  add_line (body, 'Product/1', 'Scale/1');
  add_line (body, 'Scale/1', 'Fast/1');
  add_line (body, 'Fast/1', 'Out2/1');
  add ('Sources/Clock', 'Time');
  add ('Discrete/Zero-Order Hold', 'A', 'SampleTime', '.5');
  add ('Discrete/Zero-Order Hold', 'B', 'SampleTime', '.75');
  add ('Sinks/Out1', 'Y');
  wire ('Time/1', 'A/1');
  wire ('Time/1', 'B/1');
  wire ('A/1', 'Body/1');
  wire ('B/1', 'Body/2');
  wire ('Body/1', 'Y/1');
  add ('Sinks/Out1', 'Z');
  wire ('Body/2', 'Z/1');
  if strcmp (kind, 'Enabled Subsystem')
    add ('Sources/Constant', 'Gate', 'Value', '1');
    wire ('Gate/1', 'Body/Enable');
  elseif strcmp (kind, 'Resettable Subsystem')
    add ('Sources/Constant', 'Gate', 'Value', '0');
    wire ('Gate/1', 'Body/Reset');
  end
  set_param (name, 'StopTime', '2', 'Solver', 'ode4', 'FixedStep', '.125', 'SaveFormat', 'Array');
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', ...
               'ReturnWorkspaceOutputs', 'on', 'EnableMultiTasking', 'off');
  end
  for period = [.75 1]
    set_param ([name '/B'], 'SampleTime', num2str (period));
    out = sim (name);
    t = (0:.125:2)';
    dt = gcd (4, round (8*period)) / 8;
    prior = dt * (floor (t/dt) - 1);
    a = .5 * floor (prior/.5);
    b = period * floor (prior/period);
    expected = [a+b 2*a.*b];
    expected(t < dt,:) = repmat ([7 -2], sum (t < dt), 1);
    assert (isequal (out.yout, expected), kind);
    if ~octave
      feval (name, [], [], [], 'compile');
      stop = onCleanup (@() feval (name, [], [], [], 'term'));
    end
    assert (isequal (get_param ([body '/Mix'], 'CompiledSampleTime'), [dt 0]));
    assert (isequal (get_param ([body '/Transfer'], 'CompiledSampleTime'), {[.125 0]; [dt 0]}));
    assert (isequal (get_param ([body '/Fast'], 'CompiledSampleTime'), {[.125 0]; [dt 0]}));
    if octave
      check_sparse (name, t, expected);
    else
      clear stop;
    end
  end
  if ~strcmp (kind, 'Subsystem')
    if strcmp (kind, 'Enabled Subsystem'), port = 'Enable'; else, port = 'Reset'; end
    delete_line (name, 'Gate/1', ['Body/' port]);
    add ('Sources/Step', 'Change', 'Time', '.625', 'Before', '0', 'After', '1');
    wire ('Change/1', ['Body/' port]);
    out = sim (name);
    % The control edge lies between arithmetic hits. The first hit
    % after the edge is at 1 s, and publishes the initial conditions.
    if strcmp (port, 'Enable'), expected(t < 1,:) = 0; end
    restart = t >= 1 & t < 1.5;
    expected(restart,:) = repmat ([7 -2], sum (restart), 1);
    assert (isequal (out.yout, expected), kind);
    if octave, check_sparse (name, t, expected); end
  end
  disp ([kind ' passed']);
end

function check_sparse (name, t, expected)
  model = ob_simulink ('get_model', name);
  sinks = find (strcmp ({model.blocks.type}, 'Outport'));
  idx = [1 2 5 8 9 12 13 17];
  for solver = {'rk4', 'ode45'}
    opts = struct ('solver', solver{1});
    r = ob_run (model, t(idx)', opts);
    c = ob_accelerate (model, t(idx)', opts);
    assert (isequal (cell2mat (r.values(:,sinks)), expected(idx,:)));
    assert (isequal (cell2mat (c.values(:,sinks)), expected(idx,:)));
  end
end
