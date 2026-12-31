function test_ob_simulink_wave_a ()
  % TEST_OB_SIMULINK_WAVE_A  End-to-end verification of Wave A Simulink APIs.
  ob_simulink_setup ();
  bdclose ('all');

  % 1. Build a simple test model: Constant(k_val) -> Gain(2) -> Integrator(x0=3) -> Out1
  assignin ('base', 'k_val', 1.0);
  new_system ('m_wave_a');
  add_block ('simulink/Sources/Constant', 'm_wave_a/C', 'Value', 'k_val');
  add_block ('simulink/Math Operations/Gain', 'm_wave_a/G', 'Gain', '2');
  add_block ('simulink/Continuous/Integrator', 'm_wave_a/Int', 'InitialCondition', '3');
  add_block ('simulink/Sinks/Out1', 'm_wave_a/Out');
  add_line ('m_wave_a', 'C/1', 'G/1');
  add_line ('m_wave_a', 'G/1', 'Int/1');
  add_line ('m_wave_a', 'Int/1', 'Out/1');
  set_param ('m_wave_a', 'Solver', 'ode4', 'FixedStep', '0.1', 'StopTime', '1.0');

  % 2. Simulink.SimulationInput + sim(simIn) without mutating loaded model or base workspace
  si = Simulink.SimulationInput ('m_wave_a');
  si = si.setBlockParameter ('m_wave_a/G', 'Gain', '5');
  si = si.setModelParameter ('StopTime', '2.0');
  si = si.setVariable ('k_val', 1.5);
  si = si.setUserString ('wave_a_run');
  si = si.setUserData (struct ('tag', 42));
  si = si.setPreSimFcn (@(in) in);
  si = si.setPostSimFcn (@(o) setfield (o, 'post_ran', true));
  si.validate ();
  out1 = sim (si);
  % y(2) = x0 + (k_val * Gain) * T = 3 + (1.5 * 5) * 2 = 18
  assert (abs (out1.yout(end) - 18.0) < 1e-6);
  assert (out1.post_ran);
  assert (strcmp (out1.SimulationMetadata.UserString, 'wave_a_run'));
  assert (out1.SimulationMetadata.UserData.tag == 42);
  % Original model & base workspace must be untouched
  assert (strcmp (get_param ('m_wave_a/G', 'Gain'), '2'));
  assert (strcmp (get_param ('m_wave_a', 'StopTime'), '1.0'));
  assert (evalin ('base', 'k_val') == 1.0);

  % 3. parsim sweep over 4 gains + StopOnError='off' error capture
  gains = [1, 2, 5, 10];
  for k = 1:numel (gains)
    sweep(k) = Simulink.SimulationInput ('m_wave_a');
    sweep(k) = sweep(k).setBlockParameter ('m_wave_a/G', 'Gain', num2str (gains(k)));
    sweep(k) = sweep(k).setVariable ('k_val', 1.0);
  endfor
  outs = parsim (sweep);
  assert (numel (outs) == 4);
  for k = 1:4
    expected = 3.0 + gains(k) * 1.0;
    assert (abs (outs(k).yout(end) - expected) < 1e-6);
    assert (isempty (outs(k).ErrorMessage));
  endfor

  % 4. batchsim & getSimulationJobs
  job = batchsim (sweep(1:2));
  assert (strcmp (job.State, 'finished'));
  jouts = job.fetchOutputs ();
  assert (numel (jouts) == 2 && abs (jouts(2).yout(end) - 5.0) < 1e-6);
  jobs = getSimulationJobs ();
  assert (numel (jobs) >= 1);

  % 5. loadVariablesFromMATFile + removeProperty + applyToModel
  tmpmat = [tempname() '.mat'];
  k_val = 4.0;
  save (tmpmat, 'k_val');
  clear k_val;
  si2 = Simulink.SimulationInput ('m_wave_a');
  si2 = si2.loadVariablesFromMATFile (tmpmat);
  delete (tmpmat);
  assert (numel (si2.Variables) == 1 && si2.Variables(1).Value == 4.0);
  si2 = si2.removeProperty ('Variables');
  assert (isempty (si2.Variables));

  % 6. Simulink.SimulationOutput, SimulationMetadata, BlockParameter, Variable
  bp = Simulink.Simulation.BlockParameter ('m_wave_a/G', 'Gain', '3');
  assert (strcmp (bp.Name, 'Gain'));
  sv = Simulink.Simulation.Variable ('k_val', 2);
  assert (sv.Value == 2);
  md = Simulink.SimulationMetadata ('m_wave_a', 'UserString', 'meta');
  assert (strcmp (md.ModelInfo.ModelName, 'm_wave_a'));
  so = Simulink.SimulationOutput (struct ('tout', [0; 1], 'yout', [3; 5]), md);
  assert (numel (so.who) == 2);

  % 7. Simulink.SimulationData.* containers
  bpath = Simulink.SimulationData.BlockPath ('m_wave_a/Out');
  assert (bpath.getLength () == 1 && strcmp (bpath.getBlock (1), 'm_wave_a/Out'));
  bpath.validate ();
  u = Simulink.SimulationData.Unit ('m/s');
  assert (strcmp (u.Name, 'm/s'));
  li = Simulink.SimulationData.LoggingInfo ('DecimateData', true, 'Decimation', 4);
  assert (li.Decimation == 4);
  sli = Simulink.SimulationData.SignalLoggingInfo ('m_wave_a/Out', 1);
  assert (sli.OutputPortIndex == 1);
  mli = Simulink.SimulationData.ModelLoggingInfo.createFromModel ('m_wave_a');
  assert (numel (mli.Signals) == 1);
  assert (mli.findSignal ('m_wave_a/Out', 1) == 1);

  ts1 = struct ('Time', [0; 1; 2], 'Data', [1; 2; 3]);
  ts2 = struct ('Time', [0; 1; 2], 'Data', [10; 20; 30]);
  sig1 = Simulink.SimulationData.Signal ('Name', 'vel', 'BlockPath', bpath, 'Values', ts1);
  st1 = Simulink.SimulationData.State ('Name', 'pos', 'BlockPath', bpath, 'Values', ts2);
  p1 = Simulink.SimulationData.Parameter ('Name', 'G', 'ParameterName', 'Gain', 'Values', 2);
  ds = Simulink.SimulationData.Dataset ();
  ds.Name = 'logsout';
  ds = ds.addElement (sig1);
  ds = ds.addElement (st1);
  assert (ds.numElements () == 2);
  assert (isequal (ds.getElementNames (), {'vel', 'pos'}));
  assert (isequal (ds.getElement ('vel').Values.Data, [1; 2; 3]));
  ds_scaled = Simulink.SimulationData.forEachTimeseries (@(t) setfield (t, 'Data', 2 * t.Data), ds);
  assert (isequal (ds_scaled.getElement ('vel').Values.Data, [2; 4; 6]));
  ds_sub = ds.find ('Name', 'pos');
  assert (ds_sub.numElements () == 1);
  ds_rem = ds.removeElement (1);
  assert (ds_rem.numElements () == 1 && strcmp (ds_rem.getElement (1).Name, 'pos'));
  s_ts = Simulink.SimulationData.createStructOfTimeseries ('a', ts1, 'b', ts2);
  assert (isequal (s_ts.a.Data, [1; 2; 3]));

  % 8. getInitialState
  xinit = Simulink.BlockDiagram.getInitialState ('m_wave_a');
  assert (numel (xinit.signals) == 1);
  assert (xinit.signals(1).values == 3);
  assert (strcmp (xinit.signals(1).label, 'CSTATE'));

  % 9. getAlgebraicLoops (acyclic vs algebraic loop)
  loops0 = Simulink.BlockDiagram.getAlgebraicLoops ('m_wave_a');
  assert (isempty (loops0));
  new_system ('m_alg');
  add_block ('simulink/Sources/Constant', 'm_alg/C', 'Value', '1');
  add_block ('simulink/Math Operations/Sum', 'm_alg/S', 'Inputs', '+-');
  add_block ('simulink/Math Operations/Gain', 'm_alg/G', 'Gain', '0.5');
  add_block ('simulink/Sinks/Out1', 'm_alg/Out');
  add_line ('m_alg', 'C/1', 'S/1');
  add_line ('m_alg', 'S/1', 'G/1');
  add_line ('m_alg', 'G/1', 'S/2');
  add_line ('m_alg', 'G/1', 'Out/1');
  loops1 = Simulink.BlockDiagram.getAlgebraicLoops ('m_alg');
  assert (numel (loops1) == 1 && numel (loops1(1).BlockPaths) >= 2);

  % 10. getChecksum, SubSystem.getChecksum, getFileChecksum
  cs1 = Simulink.BlockDiagram.getChecksum ('m_wave_a');
  cs2 = Simulink.BlockDiagram.getChecksum ('m_wave_a');
  assert (isa (cs1, 'uint32') && numel (cs1) == 4 && isequal (cs1, cs2));
  % Tunable Gain value change keeps structural checksum identical (matching Simulink)
  set_param ('m_wave_a/G', 'Gain', '7');
  cs_tunable = Simulink.BlockDiagram.getChecksum ('m_wave_a');
  assert (isequal (cs1, cs_tunable));
  set_param ('m_wave_a/G', 'Gain', '2');
  % Structural change (adding a block) changes checksum
  add_block ('simulink/Sinks/Terminator', 'm_wave_a/T_chk');
  cs3 = Simulink.BlockDiagram.getChecksum ('m_wave_a');
  assert (! isequal (cs1, cs3));
  delete_block ('m_wave_a/T_chk');

  Simulink.BlockDiagram.createSubsystem ({'m_wave_a/G', 'm_wave_a/Int'});
  sub_cs = Simulink.SubSystem.getChecksum ('m_wave_a/Subsystem');
  assert (isa (sub_cs, 'uint32') && numel (sub_cs) == 4);

  tmpf = [tempname() '.txt'];
  fid = fopen (tmpf, 'w'); fputs (fid, 'octave-blocks'); fclose (fid);
  fcs = Simulink.getFileChecksum (tmpf);
  delete (tmpf);
  assert (ischar (fcs) && numel (fcs) == 32);

  % 11. buildRapidAcceleratorTarget & slbuild
  new_system ('m_build');
  add_block ('simulink/Sources/Constant', 'm_build/C', 'Value', '2');
  add_block ('simulink/Math Operations/Gain', 'm_build/G', 'Gain', '3');
  add_block ('simulink/Sinks/Out1', 'm_build/Out');
  add_line ('m_build', 'C/1', 'G/1');
  add_line ('m_build', 'G/1', 'Out/1');
  set_param ('m_build', 'Solver', 'ode4', 'FixedStep', '0.1', 'StopTime', '1.0');
  binfo = Simulink.BlockDiagram.buildRapidAcceleratorTarget ('m_build');
  assert (strcmp (binfo.ModelName, 'm_build') && numel (binfo.Checksum) == 4);
  binfo2 = slbuild ('m_build');
  assert (strcmp (binfo2.ModelName, 'm_build'));
  assert (binfo.Accelerated && binfo2.Accelerated && isempty (binfo2.Note));

  bdclose ('all');
  check_nested_checksum ();
  check_build ();

  bdclose ('all');
  printf ('test_ob_simulink_wave_a: ALL 26 Wave A Simulink API functions PASSED!\n');
endfunction

function check_nested_checksum ()
  % Checksums of a model containing library blocks and a subsystem.
  checksum = @() Simulink.BlockDiagram.getChecksum ('m_nested');
  new_system ('m_nested');
  add_block ('simulink/Sources/Sine Wave', 'm_nested/Sine');
  add_block ('simulink/Continuous/Transfer Fcn', 'm_nested/Plant', ...
             'Numerator', '[1]', 'Denominator', '[1 2]');
  add_block ('simulink/Math Operations/Gain', 'm_nested/K', 'Gain', '3');
  add_block ('simulink/Discrete/Unit Delay', 'm_nested/Hold', ...
             'InitialCondition', '0', 'SampleTime', '0.1');
  add_block ('simulink/Sinks/Out1', 'm_nested/Out');
  add_line ('m_nested', 'Sine/1', 'Plant/1');
  add_line ('m_nested', 'Plant/1', 'K/1');
  add_line ('m_nested', 'K/1', 'Hold/1');
  add_line ('m_nested', 'Hold/1', 'Out/1');
  Simulink.BlockDiagram.createSubsystem ({'m_nested/K', 'm_nested/Hold'});
  first = checksum ();
  assert (isa (first, 'uint32') && isequal (size (first), [4 1]));
  assert (isequal (first, checksum ()));

  % Each numerical change gives a new checksum; undoing it restores the old.
  changes = {'m_nested/Sine', 'Amplitude', '2'; ...
             'm_nested/Plant', 'Denominator', '[1 2.0000000000000004]'; ...
             'm_nested/Subsystem/Hold', 'InitialCondition', '0.5'; ...
             'm_nested/Subsystem/Hold', 'SampleTime', '0.2'; ...
             'm_nested', 'FixedStep', '0.05'};
  for k = 1:rows (changes)
    [target, field, value] = changes{k,:};
    before = get_param (target, field);
    set_param (target, field, value);
    assert (! isequal (first, checksum ()), '%s %s', target, field);
    set_param (target, field, before);
    assert (isequal (first, checksum ()), '%s %s restored', target, field);
  endfor

  % As at the top level, layout and tunable Gain values do not count.
  set_param ('m_nested/Subsystem/K', 'Gain', '7');
  set_param ('m_nested/Subsystem/K', 'Position', [300 300 330 330]);
  assert (isequal (first, checksum ()));

  part = Simulink.SubSystem.getChecksum ('m_nested/Subsystem');
  set_param ('m_nested/Subsystem/Hold', 'InitialCondition', '0.5');
  assert (! isequal (part, Simulink.SubSystem.getChecksum ('m_nested/Subsystem')));
  bdclose ('all');
endfunction

function check_build ()
  % slbuild compiles the current model and raises an error if it cannot.
  new_system ('m_build2');
  add_block ('simulink/Sources/Sine Wave', 'm_build2/Sine');
  add_block ('simulink/Continuous/Integrator', 'm_build2/Int', 'InitialCondition', '1');
  add_block ('simulink/Sinks/Out1', 'm_build2/Out');
  add_line ('m_build2', 'Sine/1', 'Int/1');
  add_line ('m_build2', 'Int/1', 'Out/1');
  set_param ('m_build2', 'Solver', 'ode4', 'FixedStep', '0.1', 'StopTime', '1');
  first = slbuild ('m_build2');
  assert (first.Accelerated && first.BuildTime > 0);
  assert (isequal (first.Checksum, Simulink.BlockDiagram.getChecksum ('m_build2')));
  set_param ('m_build2/Int', 'InitialCondition', '4');
  second = slbuild ('m_build2');
  assert (second.Accelerated && ! isequal (first.Checksum, second.Checksum));
  out = sim ('m_build2', 'SimulationMode', 'accelerator');
  assert (out.SimulationMetadata.Accelerated && out.yout(1) == 4);

  % An algebraic loop has no C export.
  add_block ('simulink/Math Operations/Sum', 'm_build2/Sum', 'Inputs', '++');
  add_block ('simulink/Math Operations/Gain', 'm_build2/Half', 'Gain', '0.5');
  add_line ('m_build2', 'Sine/1', 'Sum/1');
  add_line ('m_build2', 'Sum/1', 'Half/1');
  add_line ('m_build2', 'Half/1', 'Sum/2');
  builders = {@slbuild, @Simulink.BlockDiagram.buildRapidAcceleratorTarget};
  for k = 1:numel (builders)
    failure = '';
    try
      builders{k} ('m_build2');
    catch err
      failure = err.identifier;
    end_try_catch
    assert (failure, 'octave_blocks:accelerate_unsupported');
  endfor
  bdclose ('all');
endfunction
