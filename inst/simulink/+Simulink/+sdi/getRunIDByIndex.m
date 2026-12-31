function rid = getRunIDByIndex (idx)
  % GETRUNIDBYINDEX  Return the run ID at 1-based index idx.
  db = Simulink.sdi.sdi_store ('get_db');
  rid = db.runs(idx).ID;
endfunction
