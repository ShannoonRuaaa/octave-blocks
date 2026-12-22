function tf = isValidRunID (run_id)
  % ISVALIDRUNID  Return true if run_id exists in Simulink.sdi.
  db = Simulink.sdi.sdi_store ('get_db');
  tf = ! isempty (db.runs) && any ([db.runs.ID] == run_id);
endfunction
