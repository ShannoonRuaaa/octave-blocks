function test_ob_simulink_stage3 ()
  % TEST_OB_SIMULINK_STAGE3  End-to-end verification of Stage 3 Simulink APIs:
  % Buses, Signals, Data Dictionaries, Multisim DesignStudy, and coder.* shims.
  ob_simulink_setup ();
  bdclose ('all');
  Simulink.data.dictionary.closeAll ();

  % 1. Simulink.Bus, BusElement, createObject, createMATLABStruct, objectToCell, cellToObject
  s_in = struct ('pos', [1.0; 2.0; 3.0], 'vel', 4.5, 'active', true, ...
                 'nested', struct ('temp', 25.0));
  info = Simulink.Bus.createObject (s_in);
  b = evalin ('base', info.busName);
  assert (isa (b, 'Simulink.Bus') && numel (b.Elements) == 4);
  s_zero = Simulink.Bus.createMATLABStruct (info.busName);
  assert (isequal (size (s_zero.pos), [3, 1]) && all (s_zero.pos == 0));
  assert (s_zero.vel == 0 && islogical (s_zero.active) && ! s_zero.active);
  assert (isstruct (s_zero.nested) && s_zero.nested.temp == 0);

  cinfo = Simulink.Bus.objectToCell (info.busName);
  assert (iscell (cinfo) && strcmp (cinfo{1}{1}, info.busName));
  cinfo{1}{1} = 'RebuiltBus';
  Simulink.Bus.cellToObject (cinfo);
  b2 = evalin ('base', 'RebuiltBus');
  assert (isa (b2, 'Simulink.Bus') && numel (b2.Elements) == 4);

  % 2. Simulink.Signal
  sig = Simulink.Signal ('DataType', 'double', 'Dimensions', 3, 'Unit', 'm/s', 'InitialValue', '0');
  assert (strcmp (sig.DataType, 'double') && sig.Dimensions == 3 && strcmp (sig.Unit, 'm/s'));

  % 3. Simulink.data.dictionary create, Section, Entry, saveChanges, discardChanges, open, export/import
  tmp_dd = [tempname() '.sldd'];
  dd = Simulink.data.dictionary.create (tmp_dd);
  sec = dd.getSection ('Design Data');
  e1 = sec.addEntry ('Kp', 2.5);
  e2 = sec.addEntry ('Ki', 0.75);
  assert (sec.exist ('Kp') && e1.getValue () == 2.5);
  assert (dd.HasUnsavedChanges);
  dd.saveChanges ();
  assert (! dd.HasUnsavedChanges);
  e1.setValue (99.0);
  assert (e1.getValue () == 99.0);
  dd.discardChanges ();
  assert (sec.getEntry ('Kp').getValue () == 2.5);
  assert (abs (sec.evalin ('Kp + Ki') - 3.25) < 1e-12);
  found = sec.find ('Name', 'Ki');
  assert (numel (found) == 1 && found(1).getValue () == 0.75);

  tmp_mat = [tempname() '.mat'];
  sec.exportToFile (tmp_mat);
  sec.deleteEntry ('Ki');
  assert (! sec.exist ('Ki'));
  [imp, ex] = sec.importFromFile (tmp_mat);
  delete (tmp_mat);
  assert (any (strcmp (imp, 'Ki')) && any (strcmp (ex, 'Kp')));
  dd.saveChanges ();
  dd.close ();

  dd2 = Simulink.data.dictionary.open (tmp_dd);
  sec2 = dd2.getSection ('Design Data');
  assert (sec2.getEntry ('Kp').getValue () == 2.5 && sec2.getEntry ('Ki').getValue () == 0.75);
  Simulink.data.dictionary.closeAll ();
  delete (tmp_dd);

  % 4. Simulink.multisim DesignStudy (Exhaustive & Sequential) + parsim
  assignin ('base', 'k_ms', 1.0);
  new_system ('m_ms');
  add_block ('simulink/Sources/Constant', 'm_ms/C', 'Value', 'k_ms');
  add_block ('simulink/Math Operations/Gain', 'm_ms/G', 'Gain', '1');
  add_block ('simulink/Continuous/Integrator', 'm_ms/Int', 'InitialCondition', '0');
  add_block ('simulink/Sinks/Out1', 'm_ms/Out');
  add_line ('m_ms', 'C/1', 'G/1');
  add_line ('m_ms', 'G/1', 'Int/1');
  add_line ('m_ms', 'Int/1', 'Out/1');
  set_param ('m_ms', 'Solver', 'ode4', 'FixedStep', '0.1', 'StopTime', '1.0', 'SaveFormat', 'Array');

  bp = Simulink.multisim.BlockParameter ('m_ms/G', 'Gain', [1, 2]);
  vp = Simulink.multisim.Variable ('k_ms', [3, 4]);
  ds_exh = Simulink.multisim.DesignStudy ('m_ms', Simulink.multisim.Exhaustive (bp, vp));
  si_exh = ds_exh.createSimulationInputs ();
  assert (numel (si_exh) == 4);
  outs_exh = parsim (si_exh);
  vals_exh = sort (arrayfun (@(o) o.yout(end), outs_exh));
  assert (max (abs (vals_exh - [3, 4, 6, 8])) < 1e-6);

  ds_seq = Simulink.multisim.DesignStudy ('m_ms', Simulink.multisim.Sequential (bp, vp));
  si_seq = ds_seq.createSimulationInputs ();
  assert (numel (si_seq) == 2);
  outs_seq = parsim (si_seq);
  assert (abs (outs_seq(1).yout(end) - 3) < 1e-6 && abs (outs_seq(2).yout(end) - 8) < 1e-6);

  % 5. coder.* execution shims
  assert (coder.target ('MATLAB') && ! coder.target ('RTW'));
  assert (coder.isColumnMajor () && ! coder.isRowMajor ());
  assert (coder.const (7) == 7);
  assert (isequal (coder.nullcopy (zeros (2, 2)), zeros (2, 2)));
  coder.inline ('always');
  coder.unroll ();
  coder.varsize ('x');
  coder.extrinsic ('disp');
  coder.columnMajor ();
  coder.rowMajor ();
  coder.sameSizeBinaryOp ();

  bdclose ('all');
  printf ('test_ob_simulink_stage3: ALL 32 Stage 3 Simulink APIs PASSED!\n');
endfunction
