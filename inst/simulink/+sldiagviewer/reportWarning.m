function reportWarning (msg)
  % REPORTWARNING  Record a warning diagnostic in sldiagviewer.
  if (isstruct (msg) && isfield (msg, 'message')), msg = msg.message; endif
  sldiagviewer.diag_log ('record', 'Warning', msg);
endfunction
