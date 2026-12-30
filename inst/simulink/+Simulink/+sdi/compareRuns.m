function dr = compareRuns (run_id1, run_id2, varargin)
  % Compare same-name signals in insertion order, pairing each signal once.
  r1 = Simulink.sdi.getRun (run_id1);
  r2 = Simulink.sdi.getRun (run_id2);
  unused = r2.getAllSignalIDs ();
  % Cache names once. Each getSignal otherwise searches the session registry.
  names = cell (size (unused));
  for k = 1:numel (unused)
    s2 = Simulink.sdi.getSignal (unused(k));
    names{k} = s2.Name;
  endfor
  results = {};
  for id = r1.getAllSignalIDs ()
    s1 = Simulink.sdi.getSignal (id);
    pos = find (strcmp (names, s1.Name), 1);
    if (isempty (pos))
      results{end+1} = unmatched (s1.Name, id, 0);
    else
      results{end+1} = Simulink.sdi.compareSignals (id, unused(pos), varargin{:});
      unused(pos) = [];
      names(pos) = [];
    endif
  endfor
  for id = unused
    s2 = Simulink.sdi.getSignal (id);
    results{end+1} = unmatched (s2.Name, 0, id);
  endfor
  dr = Simulink.sdi.DiffRunResult (run_id1, run_id2, results);
  Simulink.sdi.sdi_store ('set_latest_diff', dr);
endfunction

function res = unmatched (name, id1, id2)
  res = Simulink.sdi.DiffSignalResult (struct ( ...
      'BaselineSignalID', id1, 'CompareToSignalID', id2, ...
      'Name', name, 'Status', 'Unmatched', 'MaxDifference', Inf));
endfunction
