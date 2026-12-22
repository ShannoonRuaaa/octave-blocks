function reportError (msg)
  % REPORTERROR  Record an error diagnostic in sldiagviewer.
  if (isstruct (msg) && isfield (msg, 'message')), msg = msg.message; endif
  sldiagviewer.diag_log ('record', 'Error', msg);
endfunction
