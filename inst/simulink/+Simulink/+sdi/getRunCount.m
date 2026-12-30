function n = getRunCount ()
  % GETRUNCOUNT  Return the number of runs stored in Simulink.sdi.
  db = Simulink.sdi.sdi_store ('get_db');
  n = numel (db.runs);
endfunction
