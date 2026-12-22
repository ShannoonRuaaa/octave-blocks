function diary (arg = 'on')
  % DIARY  Enable, disable, or set the log file for sldiagviewer diagnostics.
  st = sldiagviewer.diag_log ('get');
  if (strcmpi (arg, 'off'))
    st.diary_on = false;
  elseif (strcmpi (arg, 'on'))
    st.diary_on = true;
    if (isempty (st.diary_file)), st.diary_file = 'sldiagviewer_diary.txt'; endif
  else
    st.diary_file = arg;
    st.diary_on = true;
  endif
  sldiagviewer.diag_log ('set', st);
endfunction
