function res = compareSignals (sig_id1, sig_id2, varargin)
  % COMPARESIGNALS  Compare two SDI signals using baseline Signal tolerances (or optional overrides).
  s1 = Simulink.sdi.getSignal (sig_id1);
  s2 = Simulink.sdi.getSignal (sig_id2);
  abs_tol = s1.AbsTol; rel_tol = s1.RelTol; time_tol = s1.TimeTol;
  if (! isempty (varargin) && ischar (varargin{1}))
    for k = 1:2:numel (varargin)
      if (k + 1 > numel (varargin)), break; endif
      switch lower (varargin{k})
        case 'abstol', abs_tol = varargin{k+1};
        case 'reltol', rel_tol = varargin{k+1};
        case 'timetol', time_tol = varargin{k+1};
      endswitch
    endfor
  else
    if (numel (varargin) >= 1 && ! isempty (varargin{1})), abs_tol = varargin{1}; endif
    if (numel (varargin) >= 2 && ! isempty (varargin{2})), rel_tol = varargin{2}; endif
    if (numel (varargin) >= 3 && ! isempty (varargin{3})), time_tol = varargin{3}; endif
  endif
  t1 = s1.Values.Time(:); d1 = s1.Values.Data;
  t2 = s2.Values.Time(:); d2 = s2.Values.Data;
  if (isequal (t1, t2))
    t = t1;
    y1 = d1;
    y2 = d2;
  else
    t = unique ([t1; t2]);
    t = t(t >= max (t1(1), t2(1)) & t <= min (t1(end), t2(end)));
    y1 = interp1 (t1, d1, t, 'linear');
    y2 = interp1 (t2, d2, t, 'linear');
  endif
  diff_data = y2 - y1;
  abs_err = abs (diff_data);
  tol = abs_tol + rel_tol * abs (y1);
  max_diff = max (abs_err(:));
  if (isempty (max_diff)), max_diff = 0; endif
  matched = all (abs_err(:) <= tol(:));
  status = 'OutOfTolerance';
  if (matched), status = 'WithinTolerance'; endif
  res = Simulink.sdi.DiffSignalResult (struct ( ...
          'BaselineSignalID', sig_id1, 'CompareToSignalID', sig_id2, ...
          'Name', s1.Name, 'Match', matched, 'Status', status, ...
          'AbsTol', abs_tol, 'RelTol', rel_tol, 'TimeTol', time_tol, ...
          'MaxDifference', max_diff, ...
          'Diff', struct ('Time', t, 'Data', diff_data)));
endfunction
