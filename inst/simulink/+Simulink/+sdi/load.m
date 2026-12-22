function load (filename)
  % LOAD  Restore Simulink.sdi runs and signals from a file saved by Simulink.sdi.save.
  if (! exist (filename, 'file'))
    error ('ob_simulink:NotFound', 'Simulink.sdi.load: file ''%s'' not found', filename);
  endif
  s = builtin ('load', filename);
  if (! isfield (s, 'sdi_db'))
    error ('ob_simulink:InvalidParameter', 'Simulink.sdi.load: file ''%s'' is not a valid SDI archive', filename);
  endif
  Simulink.sdi.sdi_store ('set_db', s.sdi_db);
endfunction
