function deleteRun (run_id)
  % DELETERUN  Delete a run and all of its signals from Simulink.sdi.
  db = Simulink.sdi.sdi_store ('get_db');
  pos = find ([db.runs.ID] == run_id, 1);
  if (isempty (pos)), return; endif
  sids = db.runs(pos).SignalIDs;
  db.runs(pos) = [];
  if (! isempty (sids) && ! isempty (db.signals))
    keep = ! ismember ([db.signals.ID], sids);
    db.signals = db.signals(keep);
  endif
  Simulink.sdi.sdi_store ('set_db', db);
endfunction
