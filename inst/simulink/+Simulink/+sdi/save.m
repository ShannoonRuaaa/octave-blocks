function save (filename)
  % SAVE  Save the current Simulink.sdi session runs and signals to a MAT file.
  sdi_db = Simulink.sdi.sdi_store ('get_db');
  sdi_db.latest_diff = [];
  builtin ('save', '-binary', filename, 'sdi_db');
endfunction
