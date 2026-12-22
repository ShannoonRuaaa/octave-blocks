function test_ob_simulink_stage5 ()
  % TEST_OB_SIMULINK_STAGE5  Unit tests for Stage 5 Simulink APIs.
  ob_simulink_setup ();
  bdclose ('all');

  % 1. Simulink.CoderInfo
  ci = Simulink.CoderInfo ('StorageClass', 'ExportedGlobal', 'Alias', 'gGain');
  assert (strcmp (ci.StorageClass, 'ExportedGlobal'));
  assert (strcmp (ci.Alias, 'gGain'));
  ci2 = ci.copy ();
  ci2.Alias = 'other';
  assert (strcmp (ci.Alias, 'gGain'));

  % 2. Simulink.ModelWorkspace
  mws = Simulink.ModelWorkspace ();
  mws.assignin ('kp', 2.5);
  mws.assignin ('ki', 0.75);
  assert (mws.hasVariable ('kp'));
  assert (abs (mws.getVariable ('kp') - 2.5) < 1e-12);
  assert (abs (mws.evalin ('kp + ki') - 3.25) < 1e-12);
  w = mws.whos ();
  assert (numel (w) == 2);
  mws.clear ('ki');
  assert (~mws.hasVariable ('ki'));
  mws.clear ();
  assert (isempty (mws.whos ()));

  % 3. slexpr
  ex = slexpr ('kp * 2');
  assert (strcmp (ex.ExpressionString, 'kp * 2'));

  % 4. Simulink.AliasType
  at = Simulink.AliasType ('single');
  at.Description = 'Float32 alias';
  at2 = at.copy ();
  assert (strcmp (at2.BaseType, 'single'));
  assert (strcmp (at2.Description, 'Float32 alias'));

  % 5. Simulink.NumericType & fixdt
  nt1 = fixdt (1, 16, 12);
  assert (nt1.isfixed () && ~nt1.isfloat ());
  assert (strcmp (nt1.Signedness, 'Signed'));
  assert (nt1.WordLength == 16 && nt1.FractionLength == 12);
  assert (abs (nt1.Slope - 2^-12) < 1e-12);

  nt2 = fixdt ('ufix8_En4');
  assert (strcmp (nt2.Signedness, 'Unsigned'));
  assert (nt2.WordLength == 8 && nt2.FractionLength == 4);

  nt3 = fixdt ('double');
  assert (nt3.isfloat () && ~nt3.isfixed ());

  nt4 = fixdt (1, 16, 0.25, 1.0);
  assert (abs (nt4.Slope - 0.25) < 1e-12 && abs (nt4.Bias - 1.0) < 1e-12);

  % 6. Simulink.VariantControl & VariantExpression
  vc = Simulink.VariantControl ('Value', 1, 'Condition', 'MODE == 1');
  assert (vc.Value == 1);
  assert (strcmp (vc.ActivationTime, 'update diagram'));
  assignin ('base', 'OB_STAGE5_MODE', 2);
  ve = Simulink.VariantExpression ('OB_STAGE5_MODE == 2');
  assert (ve.eval ());
  evalin ('base', 'clear OB_STAGE5_MODE');

  % 7. Simulink.LookupTable & Simulink.Breakpoint
  bp = Simulink.Breakpoint;
  bp.Breakpoints.Value = [0 1 2 3];
  bp.Breakpoints.FieldName = 'X';
  lt = Simulink.LookupTable;
  lt.Table.Value = [0 2 4 6];
  lt.BreakpointsSpecification = 'Reference';
  lt.Breakpoints = {'bp'};
  assert (abs (lt.evaluate (1.5) - 3.0) < 1e-12);

  % 8. Model setup for findVars, linearize, sldiscmdl, ModelAdvisor
  assignin ('base', 'OB_S5_K', 2.0);
  new_system ('m_s5');
  add_block ('simulink/Sources/In1', 'm_s5/In');
  add_block ('simulink/Math Operations/Gain', 'm_s5/G', 'Gain', 'OB_S5_K');
  add_block ('simulink/Continuous/Integrator', 'm_s5/Int', 'InitialCondition', '0');
  add_block ('simulink/Math Operations/Sum', 'm_s5/Sum', 'Inputs', '+-');
  add_block ('simulink/Sinks/Out1', 'm_s5/Out');
  add_line ('m_s5', 'In/1', 'Sum/1');
  add_line ('m_s5', 'Sum/1', 'Int/1');
  add_line ('m_s5', 'Int/1', 'G/1');
  add_line ('m_s5', 'G/1', 'Sum/2');
  add_line ('m_s5', 'Int/1', 'Out/1');

  vars = Simulink.findVars ('m_s5');
  assert (numel (vars) == 1 && strcmp (vars(1).Name, 'OB_S5_K'));

  % linearize
  sys_l = linearize ('m_s5');
  assert (abs (sys_l.A - (-2.0)) < 1e-6);
  assert (abs (sys_l.B - 1.0) < 1e-6);

  % sldiscmdl
  sys_d = sldiscmdl ('m_s5', 0.1, 'zoh');
  assert (abs (sys_d.A - exp (-0.2)) < 1e-5);
  assert (abs (sys_d.B - (1 - exp (-0.2)) / 2) < 1e-5);

  % modeladvisor
  ma = modeladvisor ('m_s5');
  res = ma.run ();
  assert (numel (res) == 2);
  assert (res{1}.Passed && res{2}.Passed);

  evalin ('base', 'clear OB_S5_K');
  bdclose ('all');
  fprintf ('test_ob_simulink_stage5: ALL 15 Stage 5 Simulink APIs PASSED!\n');
endfunction
