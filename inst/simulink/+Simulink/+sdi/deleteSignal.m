function deleteSignal (sig_id)
  % DELETESIGNAL  Delete a single signal from Simulink.sdi.
  db = Simulink.sdi.sdi_store ('get_db');
  if (isempty (db.signals)), return; endif
  pos = find ([db.signals.ID] == sig_id, 1);
  if (isempty (pos)), return; endif
  rid = db.signals(pos).RunID;
  db.signals(pos) = [];
  rpos = find ([db.runs.ID] == rid, 1);
  if (! isempty (rpos))
    db.runs(rpos).SignalIDs(db.runs(rpos).SignalIDs == sig_id) = [];
  endif
  Simulink.sdi.sdi_store ('set_db', db);
endfunction
