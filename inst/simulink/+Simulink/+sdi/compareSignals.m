function res = compareSignals (sig_id1, sig_id2, varargin)
  % COMPARESIGNALS  Compare two SDI signals using baseline Signal tolerances (or optional overrides).
  s1 = Simulink.sdi.getSignal (sig_id1);
  s2 = Simulink.sdi.getSignal (sig_id2);
  abs_tol = s1.AbsTol; rel_tol = s1.RelTol; time_tol = s1.TimeTol;
  if (! isempty (varargin) && ischar (varargin{1}))
    for k = 1:2:numel (varargin)
      if (k + 1 > numel (varargin)), error ('ob_simulink:InvalidParameter', 'Missing tolerance value'); endif
      switch lower (varargin{k})
        case 'abstol', abs_tol = varargin{k+1};
        case 'reltol', rel_tol = varargin{k+1};
        case 'timetol', time_tol = varargin{k+1};
        otherwise, error ('ob_simulink:InvalidParameter', 'Unknown tolerance');
      endswitch
    endfor
  else
    if (numel (varargin) > 3), error ('ob_simulink:InvalidParameter', 'Too many tolerances'); endif
    if (numel (varargin) >= 1 && ! isempty (varargin{1})), abs_tol = varargin{1}; endif
    if (numel (varargin) >= 2 && ! isempty (varargin{2})), rel_tol = varargin{2}; endif
    if (numel (varargin) >= 3 && ! isempty (varargin{3})), time_tol = varargin{3}; endif
  endif
  t1 = s1.Values.Time(:); d1 = s1.Values.Data;
  t2 = s2.Values.Time(:); d2 = s2.Values.Data;
  [matched, max_diff, t, diff_data] = Simulink.sdi.compare_samples ( ...
      t1, d1, t2, d2, abs_tol, rel_tol, time_tol);
  status = 'OutOfTolerance';
  if (matched), status = 'WithinTolerance'; endif
  res = Simulink.sdi.DiffSignalResult (struct ( ...
          'BaselineSignalID', sig_id1, 'CompareToSignalID', sig_id2, ...
          'Name', s1.Name, 'Match', matched, 'Status', status, ...
          'AbsTol', abs_tol, 'RelTol', rel_tol, 'TimeTol', time_tol, ...
          'MaxDifference', max_diff, ...
          'Diff', struct ('Time', t, 'Data', diff_data)));
endfunction
