function test_ob_simulink_stage4 ()
  % TEST_OB_SIMULINK_STAGE4  End-to-end verification of Stage 4 Simulink APIs:
  % Masks, Operating Points, Steppable Simulation, Templates, Profiler, Dependencies, sltrace.
  ob_simulink_setup ();
  bdclose ('all');

  % 1. Build a test model
  new_system ('m_s4');
  add_block ('simulink/Sources/Constant', 'm_s4/C', 'Value', '2');
  add_block ('simulink/Math Operations/Gain', 'm_s4/G', 'Gain', '3');
  add_block ('simulink/Continuous/Integrator', 'm_s4/Int', 'InitialCondition', '1');
  add_block ('simulink/Sinks/Out1', 'm_s4/Out');
  add_line ('m_s4', 'C/1', 'G/1');
  add_line ('m_s4', 'G/1', 'Int/1');
  add_line ('m_s4', 'Int/1', 'Out/1');
  set_param ('m_s4', 'Solver', 'ode4', 'FixedStep', '0.5', 'StopTime', '2.0', 'SaveFormat', 'Array');

  % 2. Simulink.Mask & MaskParameter
  m = Simulink.Mask.create ('m_s4/G');
  m.Type = 'CustomGain';
  m.Description = 'Custom masked gain';
  p1 = m.addParameter ('Name', 'K', 'Prompt', 'Gain K:', 'Value', '5');
  assert (strcmp (p1.Name, 'K') && strcmp (m.getParameter ('K').Value, '5'));
  m2 = Simulink.Mask.get ('m_s4/G');
  assert (strcmp (m2.Type, 'CustomGain') && numel (m2.Parameters) == 1);
  ws = m2.getWorkspaceVariables ();
  assert (numel (ws) == 1 && ws(1).Value == 5);
  m2.removeParameter ('K');
  assert (isempty (m2.getParameter ('K')));
  m2.delete ();
  assert (isempty (Simulink.Mask.get ('m_s4/G')));

  % 3. Simulink.op.ModelOperatingPoint & ModelBlockOperatingPoint
  op = Simulink.op.ModelOperatingPoint ('m_s4');
  paths = op.getBlockPaths ();
  assert (numel (paths) == 1 && strcmp (paths{1}, 'm_s4/Int'));
  assert (op.get ('m_s4/Int').Values == 1);
  op = op.set ('m_s4/Int', 4.5);
  assert (op.get ('m_s4/Int').Values == 4.5);

  % 4. Steppable Simulation controller
  simObj = Simulation ('m_s4');
  simObj.initialize ();
  assert (strcmp (simObj.Status, 'initialized') && simObj.Time == 0);
  simObj.step ();
  assert (strcmp (simObj.Status, 'paused') && abs (simObj.Time - 0.5) < 1e-9);
  % At t=0.5: y = 1 + (2*3)*0.5 = 4
  assert (abs (simObj.SimulationOutput.yout(end) - 4.0) < 1e-6);
  simObj.step ();
  assert (abs (simObj.Time - 1.0) < 1e-9 && abs (simObj.SimulationOutput.yout(end) - 7.0) < 1e-6);
  simObj.resume ();
  assert (strcmp (simObj.Status, 'stopped') && abs (simObj.SimulationOutput.yout(end) - 13.0) < 1e-6);
  simObj.terminate ();
  assert (strcmp (simObj.Status, 'inactive'));

  % 5. Templates: exportToTemplate, findTemplates, createFromTemplate, defaultModelTemplate
  tmp_dir = tempname ();
  mkdir (tmp_dir);
  tpl_file = fullfile (tmp_dir, 'my_plant.sltx');
  Simulink.exportToTemplate ('m_s4', tpl_file, 'Title', 'My Plant', 'Author', 'OctaveBlocks');
  tpls = Simulink.findTemplates (tmp_dir);
  assert (numel (tpls) == 1 && strcmp (tpls(1).Title, 'My Plant'));
  Simulink.createFromTemplate (tpl_file, 'Name', 'm_from_tpl');
  assert (bdIsLoaded ('m_from_tpl'));
  out_tpl = sim ('m_from_tpl');
  assert (abs (out_tpl.yout(end) - 13.0) < 1e-6);
  delete (tpl_file);
  rmdir (tmp_dir);
  assert (! isempty (Simulink.defaultModelTemplate ()));

  % 6. Simulink.profiler.Data & generateReport
  pdata = Simulink.profiler.Data.profileModel ('m_s4');
  assert (strcmp (pdata.ModelName, 'm_s4') && pdata.NumBlocks == 4 && pdata.TotalTime >= 0);
  tmp_html = [tempname() '.html'];
  pdata.generateReport (tmp_html);
  assert (exist (tmp_html, 'file') > 0);
  delete (tmp_html);

  % 7. dependencies.fileDependencyAnalysis & toolboxDependencyAnalysis
  [flist, plist] = dependencies.fileDependencyAnalysis ('tests/test_ob_simulink_stage4.m');
  assert (numel (flist) >= 1 && numel (plist) >= 1);
  plist2 = dependencies.toolboxDependencyAnalysis ('tests/test_ob_simulink_stage4.m');
  assert (numel (plist2) >= 1);

  % 8. sltrace upstream & downstream
  up = sltrace ('m_s4/Int', 'upstream');
  dn = sltrace ('m_s4/Int', 'downstream');
  assert (numel (up) == 2 && any (strcmp (up, 'm_s4/C')) && any (strcmp (up, 'm_s4/G')));
  assert (numel (dn) == 1 && strcmp (dn{1}, 'm_s4/Out'));

  bdclose ('all');
  printf ('test_ob_simulink_stage4: ALL Stage 4 Simulink APIs PASSED!\n');
endfunction
