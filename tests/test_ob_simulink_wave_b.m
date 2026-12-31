function test_ob_simulink_wave_b ()
  % TEST_OB_SIMULINK_WAVE_B  End-to-end verification of Stage 2 (Wave B):
  % Headless Simulink.sdi, signal/run comparison, analytics, and diagnostics.
  ob_simulink_setup ();
  bdclose ('all');
  Simulink.sdi.clear ();

  % 1. Run two simulations with slightly different gains
  new_system ('m_sdi');
  add_block ('simulink/Sources/Constant', 'm_sdi/C', 'Value', '1');
  add_block ('simulink/Math Operations/Gain', 'm_sdi/G', 'Gain', '2');
  add_block ('simulink/Continuous/Integrator', 'm_sdi/Int', 'InitialCondition', '0');
  add_block ('simulink/Sinks/Out1', 'm_sdi/Out');
  add_line ('m_sdi', 'C/1', 'G/1');
  add_line ('m_sdi', 'G/1', 'Int/1');
  add_line ('m_sdi', 'Int/1', 'Out/1');
  set_param ('m_sdi', 'Solver', 'ode4', 'FixedStep', '0.1', 'StopTime', '2.0');

  out_base = sim ('m_sdi');
  set_param ('m_sdi/G', 'Gain', '2.005');
  out_cmp = sim ('m_sdi');
  set_param ('m_sdi/G', 'Gain', '2');

  % 2. createRun, addToRun, getAllRunIDs, getRunCount, getRunIDByIndex, isValidRunID
  [r1, idx1, sids1] = Simulink.sdi.createRun ('Baseline', 'namevalue', {'y'}, {out_base});
  assert (idx1 == 1 && numel (sids1) == 1);
  assert (Simulink.sdi.getRunCount () == 1);
  assert (Simulink.sdi.isValidRunID (r1) && Simulink.sdi.isValidSignalID (sids1(1)));
  assert (Simulink.sdi.getRunIDByIndex (1) == r1);

  r2 = Simulink.sdi.createRun ('Perturbed');
  sids2 = Simulink.sdi.addToRun (r2, 'namevalue', {'y'}, {out_cmp});
  assert (numel (Simulink.sdi.getAllRunIDs ()) == 2);

  % 3. Simulink.sdi.Run & Simulink.sdi.Signal methods + summary statistics
  run1 = Simulink.sdi.getRun (r1);
  assert (strcmp (run1.Name, 'Baseline') && run1.SignalCount () == 1);
  latest = Simulink.sdi.Run.getLatest ();
  assert (latest.ID == r2);
  sig1 = run1.getSignalByIndex (1);
  assert (abs (sig1.min () - 0) < 1e-6 && abs (sig1.max () - 4.0) < 1e-6);
  assert (abs (sig1.mean () - 2.0) < 1e-6 && abs (sig1.median () - 2.0) < 1e-6);
  assert (sig1.std () > 0 && sig1.rms () > 0);
  [lo, hi] = sig1.bounds ();
  assert (abs (lo) < 1e-6 && abs (hi - 4.0) < 1e-6);

  % 4. compareSignals, compareRuns, DiffRunResult.getLatest
  % Max diff between Gain=2 and Gain=2.005 over T=2 is 0.01
  d_tight = Simulink.sdi.compareSignals (sids1(1), sids2(1), 1e-3, 0);
  assert (! d_tight.Match && strcmp (d_tight.Status, 'OutOfTolerance'));
  assert (abs (d_tight.MaxDifference - 0.01) < 1e-6);
  d_loose = Simulink.sdi.compareSignals (sids1(1), sids2(1), 0.02, 0);
  assert (d_loose.Match && strcmp (d_loose.Status, 'WithinTolerance'));

  dr = Simulink.sdi.compareRuns (r1, r2, 'AbsTol', 0.02);
  assert (dr.Match && dr.Count () == 1);
  assert (Simulink.sdi.DiffRunResult.getLatest ().BaselineRunID == r1);

  % 5. Simulink.sdi.constraints.MatchesSignal & MatchesSignalOptions
  opts = Simulink.sdi.constraints.MatchesSignalOptions ('AbsTol', 0.02);
  c = Simulink.sdi.constraints.MatchesSignal (sig1, opts);
  sig2 = Simulink.sdi.getSignal (sids2(1));
  assert (c.satisfiedBy (sig2));
  c_tight = Simulink.sdi.constraints.MatchesSignal (sig1, 'AbsTol', 1e-4);
  assert (! c_tight.satisfiedBy (sig2));

  % 6. copyRun, exportRun, save/load, deleteSignal, deleteRun, markSignalForStreaming
  r3 = Simulink.sdi.copyRun (r1);
  assert (Simulink.sdi.getRunCount () == 3);
  ds = Simulink.sdi.exportRun (r1);
  assert (isa (ds, 'Simulink.SimulationData.Dataset') && ds.numElements () == 1);
  tmp_sdi = [tempname() '.mat'];
  Simulink.sdi.save (tmp_sdi);
  Simulink.sdi.clear ();
  assert (Simulink.sdi.getRunCount () == 0);
  Simulink.sdi.load (tmp_sdi);
  delete (tmp_sdi);
  assert (Simulink.sdi.getRunCount () == 3);
  Simulink.sdi.deleteRun (r3);
  assert (Simulink.sdi.getRunCount () == 2);
  Simulink.sdi.markSignalForStreaming ('m_sdi/Int', 1, 'on');

  % 7. Simulink.analytics.getMetrics on a 1st-order step response 1 - exp(-t)
  t = (0:0.01:10)';
  y = 1 - exp (-t);
  m = Simulink.analytics.getMetrics (struct ('Time', t, 'Data', y));
  assert (abs (m.Min) < 1e-6 && abs (m.Max - 1) < 1e-3);
  assert (abs (m.RiseTime - (log (10) - log (10/9))) < 0.03);
  assert (abs (m.SettlingTime - (-log (0.02))) < 0.05);
  assert (m.Overshoot == 0);

  % 8. sldiagnostics
  [txt, rpt] = sldiagnostics ('m_sdi', 'CompileStats');
  assert (rpt.NumBlocks == 4 && rpt.NumAlgebraicLoops == 0);
  assert (! isempty (strfind (txt, 'm_sdi')));

  % 9. suppressDiagnostic, getSuppressedDiagnostics, restoreDiagnostic
  Simulink.restoreDiagnostic ('m_sdi/G');
  sd = Simulink.suppressDiagnostic ('m_sdi/G', 'Simulink:blocks:TestWarn', 'Intentional');
  assert (strcmp (sd.MessageID, 'Simulink:blocks:TestWarn'));
  sup = Simulink.getSuppressedDiagnostics ('m_sdi');
  assert (numel (sup) == 1);
  Simulink.restoreDiagnostic ('m_sdi/G', 'Simulink:blocks:TestWarn');
  assert (isempty (Simulink.getSuppressedDiagnostics ('m_sdi')));

  % 10. sldiagviewer
  rec = sldiagviewer.DiagnosticReceiver ();
  rec.clear ();
  tmp_diary = [tempname() '.log'];
  sldiagviewer.diary (tmp_diary);
  stg = sldiagviewer.createStage ('Simulate', 'ModelName', 'm_sdi');
  sldiagviewer.reportInfo ('Started');
  sldiagviewer.reportWarning ('Minor drift');
  sldiagviewer.reportError ('Test error');
  clear stg;
  sldiagviewer.diary ('off');
  entries = rec.getEntries ();
  assert (numel (entries) == 3);
  assert (strcmp (entries(1).Stage, 'Simulate') && strcmp (entries(3).Severity, 'Error'));
  assert (exist (tmp_diary, 'file') > 0);
  delete (tmp_diary);

  Simulink.sdi.clear ();
  bdclose ('all');
  printf ('test_ob_simulink_wave_b: ALL 34 Stage 2 (Wave B) Simulink APIs PASSED!\n');
endfunction
