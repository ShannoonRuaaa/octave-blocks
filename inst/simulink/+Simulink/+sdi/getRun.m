function run_obj = getRun (run_id)
  % GETRUN  Return a Simulink.sdi.Run object for run_id.
  db = Simulink.sdi.sdi_store ('get_db');
  pos = find ([db.runs.ID] == run_id, 1);
  if (isempty (pos))
    error ('ob_simulink:NotFound', 'Simulink.sdi.getRun: Run ID %d not found', run_id);
  endif
  run_obj = Simulink.sdi.Run (db.runs(pos));
endfunction
