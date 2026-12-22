function new_id = copyRun (run_id)
  % COPYRUN  Duplicate an existing SDI run and its signals.
  r = Simulink.sdi.getRun (run_id);
  new_id = Simulink.sdi.createRun ([r.Name ' (copy)']);
  sids = r.getAllSignalIDs ();
  db = Simulink.sdi.sdi_store ('get_db');
  for k = 1:numel (sids)
    pos = find ([db.signals.ID] == sids(k), 1);
    if (! isempty (pos))
      Simulink.sdi.sdi_store ('add_signal', new_id, db.signals(pos));
    endif
  endfor
endfunction
