function dr = compareRuns (run_id1, run_id2, varargin)
  % COMPARERUNS  Compare all matching signals between two SDI runs.
  abs_tol = 0; rel_tol = 0; time_tol = 0;
  for k = 1:2:numel (varargin)
    if (k + 1 > numel (varargin)), break; endif
    switch lower (varargin{k})
      case 'abstol', abs_tol = varargin{k+1};
      case 'reltol', rel_tol = varargin{k+1};
      case 'timetol', time_tol = varargin{k+1};
    endswitch
  endfor
  r1 = Simulink.sdi.getRun (run_id1);
  r2 = Simulink.sdi.getRun (run_id2);
  sids1 = r1.getAllSignalIDs ();
  results = {};
  for k = 1:numel (sids1)
    s1 = Simulink.sdi.getSignal (sids1(k));
    m = r2.getSignalIDsByName (s1.Name);
    if (! isempty (m))
      results{end+1} = Simulink.sdi.compareSignals (s1.ID, m(1), abs_tol, rel_tol, time_tol);
    endif
  endfor
  dr = Simulink.sdi.DiffRunResult (run_id1, run_id2, results);
  Simulink.sdi.sdi_store ('set_latest_diff', dr);
endfunction
