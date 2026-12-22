function test_ob_simulink_stage6 ()
  % TEST_OB_SIMULINK_STAGE6  Unit tests for Stage 6 Simulink APIs.
  ob_simulink_setup ();
  bdclose ('all');

  % 1. Simulink.ConfigSetRef
  csr = Simulink.ConfigSetRef ();
  csr.Name = 'MyCfgRef';
  csr.SourceName = 'SharedCfg';
  csr2 = csr.copy ();
  assert (strcmp (csr2.Name, 'MyCfgRef'));
  assert (strcmp (csr2.SourceName, 'SharedCfg'));

  % 2. Simulink.SampleTime
  st = Simulink.SampleTime ('Value', [0.1 0], 'Description', 'Discrete 1', 'Annotation', 'D1');
  assert (isequal (st.Value, [0.1 0]));
  assert (strcmp (st.Description, 'Discrete 1'));
  assert (strcmp (st.Annotation, 'D1'));

  % 3. Simulink.BlockPath
  bp = Simulink.BlockPath ({'m_top/SubA', 'm_ref/Gain1'});
  assert (bp.getLength () == 2);
  assert (strcmp (bp.getBlock (1), 'm_top/SubA'));
  assert (strcmp (bp.getBlock (2), 'm_ref/Gain1'));
  cc = bp.convertToCell ();
  assert (numel (cc) == 2 && strcmp (cc{1}, 'm_top/SubA'));

  % 4. Simulink.ValueType
  vt = Simulink.ValueType;
  vt.DataType = 'single';
  vt.Dimensions = [3 1];
  vt.Min = -10;
  vt.Max = 10;
  vt.Unit = 'm/s';
  vt2 = vt.copy ();
  assert (strcmp (vt2.DataType, 'single'));
  assert (isequal (vt2.Dimensions, [3 1]));
  assert (vt2.Min == -10 && vt2.Max == 10);
  assert (strcmp (vt2.Unit, 'm/s'));

  % 5. Simulink.defineIntEnumType (legacy positional + Members)
  Simulink.defineIntEnumType ('OB_Stage6Enum', {'Off', 'On'}, [0 1], ...
                              'DefaultValue', 'Off', 'StorageType', 'int32');
  info = evalin ('base', 'OB_ENUM_OB_Stage6Enum');
  assert (numel (info.Names) == 2 && strcmp (info.DefaultValue, 'Off'));
  evalin ('base', 'clear OB_ENUM_OB_Stage6Enum');

  % 6. find_mdlrefs & libinfo
  new_system ('m_s6');
  add_block ('simulink/Sources/Constant', 'm_s6/C', 'Value', '1');
  add_block ('simulink/Sinks/Out1', 'm_s6/Out');
  add_line ('m_s6', 'C/1', 'Out/1');
  [mdls, blks] = find_mdlrefs ('m_s6');
  assert (iscell (mdls) && numel (mdls) == 1 && strcmp (mdls{1}, 'm_s6'));
  assert (isempty (blks));
  [mdls_nt, ~] = find_mdlrefs ('m_s6', 'ReturnTopModelAsLastElement', false);
  assert (isempty (mdls_nt));

  li = libinfo ('m_s6');
  assert (isstruct (li) && isempty (li));
  assert (all (isfield (li, {'Block', 'Library', 'ReferenceBlock', 'LinkStatus'})));

  bdclose ('all');
  fprintf ('test_ob_simulink_stage6: ALL 7 Stage 6 Simulink APIs PASSED!\n');
endfunction
