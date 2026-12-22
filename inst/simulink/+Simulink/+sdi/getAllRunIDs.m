function ids = getAllRunIDs ()
  % GETALLRUNIDS  Return all run IDs stored in Simulink.sdi.
  db = Simulink.sdi.sdi_store ('get_db');
  if (isempty (db.runs)), ids = [];
  else ids = [db.runs.ID]'; endif
endfunction
