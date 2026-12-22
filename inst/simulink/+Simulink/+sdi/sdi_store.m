function varargout = sdi_store (action, varargin)
  % SDI_STORE  Internal session registry for headless Simulink.sdi runs and signals.
  key = '__octave_blocks_sdi__';
  if (isappdata (0, key))
    db = getappdata (0, key);
  else
    db = empty_db ();
  endif

  switch action
    case 'get_db'
      varargout{1} = db;
    case 'set_db'
      setappdata (0, key, varargin{1});
    case 'clear'
      db = empty_db ();
      setappdata (0, key, db);
    case 'create_run'
      run_name = varargin{1};
      if (isempty (run_name))
        run_name = sprintf ('Run %d', db.next_run_id);
      endif
      rid = db.next_run_id;
      db.next_run_id += 1;
      entry = struct ('ID', rid, 'Name', run_name, ...
                      'DateCreated', datestr (now (), 'yyyy-mm-dd HH:MM:SS'), ...
                      'SignalIDs', []);
      db.runs(end+1) = entry;
      setappdata (0, key, db);
      varargout = {rid, numel(db.runs)};
    case 'add_signal'
      rid = varargin{1};
      sig_struct = varargin{2};
      ridx = find ([db.runs.ID] == rid, 1);
      if (isempty (ridx))
        error ('ob_simulink:NotFound', 'Simulink.sdi: Run ID %d not found', rid);
      endif
      sid = db.next_sig_id;
      db.next_sig_id += 1;
      sig_struct.ID = sid;
      sig_struct.RunID = rid;
      if (! isfield (sig_struct, 'AbsTol')), sig_struct.AbsTol = 0; endif
      if (! isfield (sig_struct, 'RelTol')), sig_struct.RelTol = 0; endif
      if (! isfield (sig_struct, 'TimeTol')), sig_struct.TimeTol = 0; endif
      db.signals(end+1) = sig_struct;
      db.runs(ridx).SignalIDs(end+1) = sid;
      setappdata (0, key, db);
      varargout{1} = sid;
    case 'set_signal_prop'
      sid = varargin{1};
      pname = varargin{2};
      pval = varargin{3};
      if (! isempty (db.signals))
        pos = find ([db.signals.ID] == sid, 1);
        if (! isempty (pos))
          db.signals(pos).(pname) = pval;
          setappdata (0, key, db);
        endif
      endif
    case 'set_latest_diff'
      db.latest_diff = varargin{1};
      setappdata (0, key, db);
    case 'get_latest_diff'
      varargout{1} = db.latest_diff;
    otherwise
      error ('ob_simulink:Usage', 'sdi_store: unknown action ''%s''', action);
  endswitch
endfunction

function db = empty_db ()
  db = struct ('next_run_id', 1, 'next_sig_id', 1, ...
               'runs', struct ('ID', {}, 'Name', {}, 'DateCreated', {}, 'SignalIDs', {}), ...
               'signals', struct ('ID', {}, 'RunID', {}, 'Name', {}, 'BlockPath', {}, ...
                                  'PortIndex', {}, 'Values', {}, 'DataType', {}, 'Units', {}, ...
                                  'AbsTol', {}, 'RelTol', {}, 'TimeTol', {}), ...
               'latest_diff', []);
endfunction
