function test_simulink_stage6_octave ()
  % TEST_SIMULINK_STAGE6_OCTAVE  Paired Octave parity test for Stage 6 APIs.
  % Compare line-for-line against tests/test_simulink_stage6_matlab.m in MATLAB R2026b.
  ob_simulink_setup ();
  bdclose ('all');

  % Q01: Simulink.BlockPath
  bp = Simulink.BlockPath ('m_s6/C');
  cc = bp.convertToCell ();
  fprintf ('OCTAVE_S6  Q01_BlockPath      len=%d blk=%s cell_n=%d\n', ...
           bp.getLength (), bp.getBlock (1), numel (cc));

  % Q02: Simulink.ValueType
  vt = Simulink.ValueType;
  vt.DataType = 'single';
  vt.Dimensions = [3 1];
  vt.Unit = 'm/s';
  fprintf ('OCTAVE_S6  Q02_ValueType      dt=%s dims=[%d %d] unit=%s\n', ...
           vt.DataType, vt.Dimensions(1), vt.Dimensions(2), vt.Unit);

  % Q03: Simulink.ConfigSetRef
  csr = Simulink.ConfigSetRef;
  csr.Name = 'MyCfgRef';
  csr.SourceName = 'SharedCfg';
  fprintf ('OCTAVE_S6  Q03_ConfigSetRef   name=%s src=%s\n', csr.Name, csr.SourceName);

  % Q04: find_mdlrefs
  new_system ('m_s6_p');
  add_block ('simulink/Sources/Constant', 'm_s6_p/C', 'Value', '1');
  add_block ('simulink/Sinks/Out1', 'm_s6_p/Out');
  add_line ('m_s6_p', 'C/1', 'Out/1');
  [mdls, blks] = find_mdlrefs ('m_s6_p', 'KeepModelsLoaded', true);
  fprintf ('OCTAVE_S6  Q04_FindMdlRefs    n_mdls=%d top=%s n_blks=%d\n', ...
           numel (mdls), mdls{1}, numel (blks));

  % Q05: libinfo
  li = libinfo ('m_s6_p');
  flds = fieldnames (li);
  fprintf ('OCTAVE_S6  Q05_LibInfo        empty=%d n_fields=%d\n', ...
           isempty (li), numel (flds));

  bdclose ('all');
endfunction
