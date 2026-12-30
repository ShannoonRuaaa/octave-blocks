function tf = isValidSignalID (sig_id)
  % ISVALIDSIGNALID  Return true if sig_id exists in Simulink.sdi.
  db = Simulink.sdi.sdi_store ('get_db');
  tf = ! isempty (db.signals) && any ([db.signals.ID] == sig_id);
endfunction
