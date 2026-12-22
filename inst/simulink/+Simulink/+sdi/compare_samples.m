function [matched, max_diff, t, delta] = compare_samples (t1, y1, t2, y2, atol, rtol, ttol)
  % Shared SDI checks for sampled vectors and time-by-channel matrices.
  for v = {atol, rtol, ttol}
    x = v{1};
    if (! isnumeric (x) || ! isscalar (x) || ! isreal (x) || ! isfinite (x) || x < 0)
      error ('ob_simulink:InvalidParameter', 'SDI tolerances must be finite nonnegative scalars');
    endif
  endfor
  if (ttol != 0)
    error ('ob_simulink:InvalidParameter', 'SDI comparison supports only zero TimeTol');
  endif
  matched = false;
  max_diff = Inf;
  t = delta = [];
  if (isempty (y1) || isempty (y2) || ! ismatrix (y1) || ! ismatrix (y2) ...
      || rows (y1) != numel (t1) || rows (y2) != numel (t2) ...
      || columns (y1) != columns (y2) || any (! isfinite ([t1; t2])) ...
      || any (diff (t1) < 0) || any (diff (t2) < 0))
    return;
  endif
  if (isequal (t1, t2))
    t = t1;
  else
    if (numel (t1) < 2 || numel (t2) < 2 || t1(1) != t2(1) || t1(end) != t2(end))
      % Comparing only the intersection could hide a missing or truncated run.
      return;
    endif
    t = unique ([t1; t2]);
    y1 = interp1 (t1, y1, t, 'linear');
    y2 = interp1 (t2, y2, t, 'linear');
  endif
  delta = double (y2) - double (y1);
  if (any (! isfinite (delta(:)))), return; endif
  max_diff = max (abs (delta(:)));
  matched = all (abs (delta(:)) <= double (atol) + double (rtol) * abs (double (y1(:))));
endfunction
