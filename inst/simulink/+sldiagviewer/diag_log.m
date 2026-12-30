function varargout = diag_log (action, varargin)
  % DIAG_LOG  Internal session log for sldiagviewer.
  key = '__octave_blocks_diagviewer__';
  if (isappdata (0, key))
    st = getappdata (0, key);
  else
    st = struct ('entries', struct ('Severity', {}, 'Message', {}, 'Stage', {}, 'ModelName', {}, 'Timestamp', {}), ...
                 'stage', '', 'model', '', 'diary_on', false, 'diary_file', '');
  endif
  switch action
    case 'get'
      varargout{1} = st;
    case 'set'
      setappdata (0, key, varargin{1});
    case 'push_stage'
      st.stage = varargin{1};
      st.model = varargin{2};
      setappdata (0, key, st);
    case 'record'
      sev = varargin{1};
      msg = varargin{2};
      entry = struct ('Severity', sev, 'Message', msg, 'Stage', st.stage, ...
                      'ModelName', st.model, 'Timestamp', datestr (now (), 'yyyy-mm-dd HH:MM:SS'));
      st.entries(end+1) = entry;
      setappdata (0, key, st);
      if (st.diary_on && ! isempty (st.diary_file))
        fid = fopen (st.diary_file, 'a');
        if (fid >= 0)
          fprintf (fid, '[%s] %s (%s): %s\n', entry.Timestamp, sev, st.stage, msg);
          fclose (fid);
        endif
      endif
    case 'clear'
      st.entries = struct ('Severity', {}, 'Message', {}, 'Stage', {}, 'ModelName', {}, 'Timestamp', {});
      setappdata (0, key, st);
  endswitch
endfunction
