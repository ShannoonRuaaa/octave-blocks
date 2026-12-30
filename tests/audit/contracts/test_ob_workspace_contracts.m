function test_ob_workspace_contracts ()
  % Run in an isolated session. Check rollback after a partial assignment.
  name = 'ob_audit_workspace';
  new_system (name);
  close_model = onCleanup (@() close_system (name, 0));
  add_block ('built-in/Constant', [name '/C']);
  add_block ('built-in/Outport', [name '/Out']);
  add_line (name, 'C/1', 'Out/1');
  key = 'ob_audit_original';
  assert (! evalin ('base', 'exist ("ob_audit_original", "var")'));
  cleanup = onCleanup (@() evalin ('base', 'clear ob_audit_original'));
  assignin ('base', key, {1, 2});
  si = Simulink.SimulationInput (name);
  si = si.setVariable (key, {3, 4});
  out = sim (si, 'StopOnError', 'on');
  assert (! isempty (out.tout));
  assert (evalin ('base', key), {1, 2});
  si = si.setVariable ('invalid-name', 1);
  failed = false;
  try
    sim (si, 'StopOnError', 'on');
  catch err
    failed = strcmp (err.identifier, 'ob_simulink:InvalidParameter');
  end_try_catch
  assert (failed && isequal (evalin ('base', key), {1, 2}));

  file = [tempname() '.sltx'];
  dirty = bdIsDirty (name);
  Simulink.exportToTemplate (name, file);
  remove_template = onCleanup (@() delete (file));
  assert (bdIsDirty (name), dirty);
  rejected = false;
  try
    Simulink.createFromTemplate (file, 'Name', 'bad/name');
  catch err
    rejected = strcmp (err.identifier, 'ob_simulink:InvalidParameter');
  end_try_catch
  assert (rejected);
  path = [tempname() '.sldd'];
  dd = Simulink.data.dictionary.create (path);
  remove_dictionary = onCleanup (@() delete (path));
  section = dd.getSection ('Design Data');
  section.addEntry ('store', 3);
  section.addEntry ('expr', 4);
  assert (section.evalin ('store + expr'), 7);
  dd.close ();
  disp ('Workspace, dictionary and template contracts passed');
endfunction
