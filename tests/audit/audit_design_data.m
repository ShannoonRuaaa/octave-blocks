function audit_design_data ()
  % Run from a fresh Octave session with tests and command wrappers enabled.
  test_ob_simulink_stage5 ();
  test_ob_simulink_stage6 ();
  assert (fixdt ('sfix8').WordLength, 8);
  reject (@() fixdt (1, 0));
  reject (@() fixdt (1, 16, 0, 1));
  table = Simulink.LookupTable ();
  table.Table.Value = [1 2 4];
  table.Breakpoints = {[0 0 2]};
  reject (@() table.evaluate (1));
  table.Breakpoints = {'not_a_name()'};
  reject (@() table.evaluate (1), 'octave_blocks:InvalidInput');
  table.Breakpoints = {[0 1 2]};
  assert (table.evaluate ([0 1.5 2]), [1 3 4]);
  reject (@() sldiscmdl ('missing', 0.1, 'tustin'), 'octave_blocks:InvalidInput');
  reject (@() linearize ('missing', 1), 'octave_blocks:InvalidInput');
  reject (@() find_mdlrefs ('ob_missing_model'));
  reject (@() libinfo ('ob_missing_model'));
  ws = Simulink.ModelWorkspace ();
  ws.assignin ('expr', 5);
  ws.assignin ('names', 3);
  assert (ws.evalin ('expr + names'), 8);
  reject (@() ws.assignin ('invalid-name', 1), 'octave_blocks:InvalidInput');
  ref = Simulink.ConfigSetRef ();
  ref.SourceName = 'not a variable';
  reject (@() ref.refresh (), 'octave_blocks:InvalidInput');
  assert (! evalin ('base', 'exist ("OB_ENUM_AuditMode", "var")'));
  cleanup = onCleanup (@() evalin ('base', 'clear OB_ENUM_AuditMode'));
  reject (@() Simulink.defineIntEnumType ('AuditMode', {'A', 'B'}, 1));
  reject (@() Simulink.defineIntEnumType ('AuditMode', {'A'}, 256, 'StorageType', 'uint8'));
  Simulink.defineIntEnumType ('AuditMode', 'Members', {{'A', 2}, {'B', 4}});
  reject (@() Simulink.defineIntEnumType ('AuditMode', {'C'}, 5), 'octave_blocks:NameInUse');
  assert (evalin ('base', 'OB_ENUM_AuditMode.Values'), [2 4]);
  disp ('Design data and analysis contracts passed');
endfunction

function reject (fn, id = '')
  try
    fn ();
  catch err
    if (! isempty (id)), assert (err.identifier, id); endif
    return;
  end_try_catch
  error ('Expected rejection of %s', func2str (fn));
endfunction
