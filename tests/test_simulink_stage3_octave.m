function test_simulink_stage3_octave ()
  % TEST_SIMULINK_STAGE3_OCTAVE  Paired Octave parity test for Stage 3 APIs.
  % Compare line-for-line against tests/test_simulink_stage3_matlab.m in MATLAB R2026b.
  ob_simulink_setup ();
  bdclose ('all');
  Simulink.data.dictionary.closeAll ();

  % S01: Simulink.Bus.createObject & createMATLABStruct
  s_in = struct ('pos', [1.0; 2.0; 3.0], 'vel', 4.5, 'active', true);
  info = Simulink.Bus.createObject (s_in);
  b = evalin ('base', info.busName);
  s_z = Simulink.Bus.createMATLABStruct (info.busName);
  fprintf ('OCTAVE_S3  S01_BusRoundtrip   n_el=%d pos_len=%d vel=%.1f active=%d\n', ...
           numel (b.Elements), numel (s_z.pos), s_z.vel, s_z.active);

  % S02: Simulink.Signal properties
  sig = Simulink.Signal ();
  sig.DataType = 'double'; sig.Dimensions = 3; sig.InitialValue = '0';
  fprintf ('OCTAVE_S3  S02_SignalObj      dt=%s dims=%d init=%s\n', ...
           sig.DataType, sig.Dimensions, sig.InitialValue);

  % S03: Simulink.data.dictionary create, entries, evalin, discard, save, reopen
  tmp_dd = [tempname() '.sldd'];
  dd = Simulink.data.dictionary.create (tmp_dd);
  sec = dd.getSection ('Design Data');
  e1 = sec.addEntry ('Kp', 2.5);
  sec.addEntry ('Ki', 0.75);
  dd.saveChanges ();
  e1.setValue (99.0);
  dd.discardChanges ();
  val_sum = sec.evalin ('Kp + Ki');
  dd.close ();
  dd2 = Simulink.data.dictionary.open (tmp_dd);
  kp2 = dd2.getSection ('Design Data').getEntry ('Kp').getValue ();
  Simulink.data.dictionary.closeAll ();
  delete (tmp_dd);
  fprintf ('OCTAVE_S3  S03_DataDict       kp=%.4f sum=%.4f\n', kp2, val_sum);

  % S04: coder.* interpreted shims
  fprintf ('OCTAVE_S3  S04_CoderShims     matlab=%d rtw=%d colmaj=%d const=%d\n', ...
           coder.target ('MATLAB'), coder.target ('RTW'), coder.isColumnMajor (), coder.const (7));

  % S05: T10 structural checksum (tunable Gain vs structural add_block)
  new_system ('m_chk');
  add_block ('simulink/Sources/Constant', 'm_chk/C', 'Value', '1');
  add_block ('simulink/Math Operations/Gain', 'm_chk/G', 'Gain', '2');
  add_block ('simulink/Sinks/Out1', 'm_chk/Out');
  add_line ('m_chk', 'C/1', 'G/1');
  add_line ('m_chk', 'G/1', 'Out/1');
  cs1 = Simulink.BlockDiagram.getChecksum ('m_chk');
  set_param ('m_chk/G', 'Gain', '9');
  cs_tun = Simulink.BlockDiagram.getChecksum ('m_chk');
  add_block ('simulink/Sinks/Terminator', 'm_chk/T');
  cs_str = Simulink.BlockDiagram.getChecksum ('m_chk');
  fprintf ('OCTAVE_S3  S05_StructChecksum tunable_same=%d struct_diff=%d\n', ...
           isequal (cs1, cs_tun), ! isequal (cs1, cs_str));

  bdclose ('all');
endfunction
