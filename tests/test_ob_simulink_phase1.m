function test_ob_simulink_phase1 ()
  % End-to-end test suite for the 42 high-priority Phase 1-5 Simulink API functions.
  addpath ('inst');
  addpath ('inst/simulink');
  bdclose ('all');

  % 1. Session & encoding
  start_simulink ();
  assert (isSimulinkStarted ());
  assert (strcmp (slCharacterEncoding (), 'UTF-8'));
  assert (strcmp (slCharacterEncoding ('UTF-8'), 'UTF-8'));

  % 2. Diagram types, dirty flag, allBlockDiagrams, gcs/gcb/gcbh/bdroot/handles
  new_system ('m_p1');
  new_system ('lib_p1', 'Library');
  new_system ('sub_p1', 'Subsystem');
  assert (! bdIsLibrary ('m_p1') && ! bdIsSubsystem ('m_p1'));
  assert (bdIsLibrary ('lib_p1') && ! bdIsSubsystem ('lib_p1'));
  assert (bdIsSubsystem ('sub_p1') && ! bdIsLibrary ('sub_p1'));
  assert (! bdIsDirty ('m_p1'));
  assert (numel (Simulink.allBlockDiagrams ()) >= 3);
  assert (any (strcmp (Simulink.allBlockDiagrams ('library'), 'lib_p1')));
  assert (any (strcmp (Simulink.allBlockDiagrams ('subsystem'), 'sub_p1')));

  add_block ('simulink/Sources/Constant', 'm_p1/C', 'Value', '3');
  add_block ('simulink/Math Operations/Gain', 'm_p1/G1', 'Gain', '2');
  add_block ('simulink/Math Operations/Gain', 'm_p1/G2', 'Gain', '5');
  add_block ('simulink/Sinks/Out1', 'm_p1/Out');
  assert (bdIsDirty ('m_p1'));
  assert (strcmp (gcb (), 'm_p1/Out'));
  assert (strcmp (gcs (), 'm_p1'));
  assert (strcmp (bdroot (), 'm_p1'));
  assert (strcmp (bdroot ('m_p1/G1'), 'm_p1'));

  hG1 = getSimulinkBlockHandle ('m_p1/G1');
  assert (hG1 > 0);
  assert (getSimulinkBlockHandle ('m_p1/DoesNotExist') == -1);
  assert (strcmp (getfullname (hG1), 'm_p1/G1'));
  assert (gcbh () == getSimulinkBlockHandle ('m_p1/Out'));
  assert (strcmp (get_param (hG1, 'Gain'), '2'));
  set_param (hG1, 'Gain', '4');
  assert (strcmp (get_param ('m_p1/G1', 'Gain'), '4'));
  assert (get_param ('m_p1/G1', 'Handle') == hG1);

  % 3. Simulink.connectBlocks
  Simulink.connectBlocks ('m_p1', 'm_p1/C', 'm_p1/G1');
  Simulink.connectBlocks ('m_p1', hG1, getSimulinkBlockHandle ('m_p1/G2'));
  Simulink.connectBlocks ('m_p1', 'm_p1/G2', 'm_p1/Out');
  out0 = sim ('m_p1', 'StopTime', '1', 'FixedStep', '0.5');
  assert (abs (out0.yout(end) - 60) < 1e-12); % 3 * 4 * 5 = 60

  % 4. add_param / delete_param on model and block
  add_param ('m_p1', 'Author', 'OctaveBlocks', 'Rev', '1.2.5');
  assert (strcmp (get_param ('m_p1', 'Author'), 'OctaveBlocks'));
  set_param ('m_p1', 'Author', 'Team');
  assert (strcmp (get_param ('m_p1', 'Author'), 'Team'));
  delete_param ('m_p1', 'Rev');
  add_param ('m_p1/G1', 'TagNote', 'fast');
  assert (strcmp (get_param ('m_p1/G1', 'TagNote'), 'fast'));
  delete_param ('m_p1/G1', 'TagNote');

  % 5. Simulink.FindOptions, findBlocks, findBlocksOfType
  opts = Simulink.FindOptions ('RegExp', true, 'CaseSensitive', false);
  gh = Simulink.findBlocks ('m_p1', 'Name', '^g[0-9]$', opts);
  assert (numel (gh) == 2);
  gh2 = Simulink.findBlocksOfType ('m_p1', 'Gain');
  assert (numel (gh2) == 2);

  % 6. Simulink.BlockDiagram.createSubsystem + expandSubsystem (exact simulation parity)
  sub_path = Simulink.BlockDiagram.createSubsystem ({'m_p1/G1', 'm_p1/G2'}, 'Name', 'AmpChain');
  assert (strcmp (sub_path, 'm_p1/AmpChain'));
  out_sub = sim ('m_p1', 'StopTime', '1', 'FixedStep', '0.5');
  assert (abs (out_sub.yout(end) - 60) < 1e-12);
  Simulink.BlockDiagram.expandSubsystem (sub_path);
  out_exp = sim ('m_p1', 'StopTime', '1', 'FixedStep', '0.5');
  assert (abs (out_exp.yout(end) - 60) < 1e-12);

  % 7. replace_block preserving connections
  rep = replace_block ('m_p1', 'BlockType', 'Gain', 'simulink/Math Operations/Unary Minus', 'noprompt');
  assert (numel (rep) == 2);
  out_rep = sim ('m_p1', 'StopTime', '1', 'FixedStep', '0.5');
  assert (abs (out_rep.yout(end) - 3) < 1e-12); % -(-(3)) = 3

  % 8. arrangeSystem, getExecutionOrder, getSampleTimes
  Simulink.BlockDiagram.arrangeSystem ('m_p1');
  posC = get_param ('m_p1/C', 'Position');
  posOut = get_param ('m_p1/Out', 'Position');
  assert (posC(1) < posOut(1));
  eo = Simulink.BlockDiagram.getExecutionOrder ('m_p1');
  assert (! isempty (eo));
  st = Simulink.BlockDiagram.getSampleTimes ('m_p1');
  assert (! isempty (st));

  % 9. addterms
  new_system ('m_terms');
  add_block ('simulink/Math Operations/Gain', 'm_terms/LooseGain', 'Gain', '2');
  addterms ('m_terms');
  assert (numel (Simulink.findBlocksOfType ('m_terms', 'Ground')) == 1);
  assert (numel (Simulink.findBlocksOfType ('m_terms', 'Terminator')) == 1);

  % 10. ConfigSet management
  cs2 = Simulink.ConfigSet ('FastFixed', 'SolverType', 'Fixed-step', 'Solver', 'ode4', 'FixedStep', '0.01', 'StopTime', '2');
  attachConfigSet ('m_p1', cs2);
  assert (numel (getConfigSets ('m_p1')) == 2);
  setActiveConfigSet ('m_p1', 'FastFixed');
  assert (strcmp (getActiveConfigSet ('m_p1').Name, 'FastFixed'));
  assert (strcmp (get_param ('m_p1', 'StopTime'), '2'));
  detached = detachConfigSet ('m_p1', 'Configuration');
  assert (strcmp (detached.Name, 'Configuration'));
  assert (numel (getConfigSets ('m_p1')) == 1);

  % 11. Simulink.Parameter
  kp = Simulink.Parameter (2.5, 'DataType', 'double', 'Unit', 'N/m', 'Description', 'Proportional gain');
  assert (kp.Value == 2.5 && strcmp (kp.Unit, 'N/m'));

  % 12. save_system, slIsFileChangedOnDisk, Simulink.MDLInfo
  tmpfile = fullfile (tempdir (), 'ob_p1_mdlinfo_test.mat');
  if (exist (tmpfile, 'file')), delete (tmpfile); endif
  save_system ('m_p1', tmpfile);
  assert (! bdIsDirty ('m_p1'));
  assert (! slIsFileChangedOnDisk ('m_p1'));
  info = Simulink.MDLInfo (tmpfile);
  assert (strcmp (info.BlockDiagramName, 'ob_p1_mdlinfo_test'));
  assert (info.Metadata.BlockCount == 4);
  delete (tmpfile);

  % 13. deleteContents (BlockDiagram & SubSystem)
  Simulink.BlockDiagram.deleteContents ('m_terms');
  assert (isempty (Simulink.findBlocks ('m_terms')));

  % 14. linmod, dlinmod, trim, findop on a 1st-order plant xdot = -2*x + u, y = x
  new_system ('m_lin');
  add_block ('simulink/Sources/In1', 'm_lin/u');
  add_block ('simulink/Math Operations/Sum', 'm_lin/Sum', 'Inputs', '+-');
  add_block ('simulink/Continuous/Integrator', 'm_lin/Int');
  add_block ('simulink/Math Operations/Gain', 'm_lin/A', 'Gain', '2');
  add_block ('simulink/Sinks/Out1', 'm_lin/y');
  add_line ('m_lin', 'u/1', 'Sum/1');
  add_line ('m_lin', 'Sum/1', 'Int/1');
  add_line ('m_lin', 'Int/1', 'A/1');
  add_line ('m_lin', 'A/1', 'Sum/2');
  add_line ('m_lin', 'Int/1', 'y/1');
  [A, B, C, D] = linmod ('m_lin');
  assert (abs (A - (-2)) < 1e-6 && abs (B - 1) < 1e-6 && abs (C - 1) < 1e-6 && abs (D) < 1e-6);
  [Ad, Bd, Cd, Dd] = dlinmod ('m_lin', 0.1);
  assert (abs (Ad - exp (-0.2)) < 1e-6 && abs (Bd - (1 - exp (-0.2)) / 2) < 1e-6);
  [xop, uop, yop, dxop] = trim ('m_lin', 0, 4, [], [], 1);
  assert (abs (xop - 2) < 1e-5 && abs (uop - 4) < 1e-5 && abs (yop - 2) < 1e-5 && abs (dxop) < 1e-5);
  op = findop ('m_lin', 0, 4, [], [], 1);
  assert (abs (op.x - 2) < 1e-5 && abs (op.u - 4) < 1e-5);

  bdclose ('all');
  printf ('test_ob_simulink_phase1: ALL 42 high-priority Simulink API functions PASSED!\n');
endfunction
