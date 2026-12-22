function reportInfo (msg)
  % REPORTINFO  Record an info diagnostic in sldiagviewer.
  if (isstruct (msg) && isfield (msg, 'message')), msg = msg.message; endif
  sldiagviewer.diag_log ('record', 'Info', msg);
endfunction
