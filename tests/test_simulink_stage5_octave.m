function test_simulink_stage5_octave ()
  % TEST_SIMULINK_STAGE5_OCTAVE  Paired Octave parity test for Stage 5 APIs.
  % Compare line-for-line against tests/test_simulink_stage5_matlab.m in MATLAB R2026b.
  ob_simulink_setup ();
  bdclose ('all');

  % P01: fixdt & NumericType
  nt1 = fixdt (1, 16, 12);
  nt2 = fixdt ('ufix8_En4');
  fprintf ('OCTAVE_S5  P01_Fixdt          s1=%s wl1=%d fl1=%d s2=%s wl2=%d fl2=%d\n', ...
           nt1.Signedness, nt1.WordLength, nt1.FractionLength, ...
           nt2.Signedness, nt2.WordLength, nt2.FractionLength);

  % P02: AliasType & CoderInfo
  at = Simulink.AliasType ('single');
  p_ci = Simulink.Parameter;
  p_ci.CoderInfo.StorageClass = 'ExportedGlobal';
  ci = p_ci.CoderInfo;
  fprintf ('OCTAVE_S5  P02_TypesCoder     base=%s sc=%s\n', at.BaseType, ci.StorageClass);

  % P03: slexpr & VariantControl
  ex = slexpr ('kp * 2');
  vc = Simulink.VariantControl ('Value', 1);
  fprintf ('OCTAVE_S5  P03_ExprVariant    expr=%s val=%d\n', ex.ExpressionString, vc.Value);

  % P04: LookupTable & Breakpoint
  bp = Simulink.Breakpoint;
  bp.Breakpoints.Value = [0 1 2 3];
  lt = Simulink.LookupTable;
  lt.Table.Value = [0 2 4 6];
  lt.BreakpointsSpecification = 'Reference';
  lt.Breakpoints = {'bp'};
  fprintf ('OCTAVE_S5  P04_LookupTable    n_bp=%d tbl_len=%d\n', ...
           numel (lt.Breakpoints), numel (lt.Table.Value));

  % P05: findVars
  assignin ('base', 'OB_S5_P_VAL', 7.0);
  new_system ('m_s5_p');
  add_block ('simulink/Sources/Constant', 'm_s5_p/C', 'Value', 'OB_S5_P_VAL');
  add_block ('simulink/Sinks/Out1', 'm_s5_p/Out');
  add_line ('m_s5_p', 'C/1', 'Out/1');
  vars = Simulink.findVars ('m_s5_p');
  fprintf ('OCTAVE_S5  P05_FindVars       n=%d name=%s\n', numel (vars), vars(1).Name);
  evalin ('base', 'clear OB_S5_P_VAL');

  bdclose ('all');
endfunction
