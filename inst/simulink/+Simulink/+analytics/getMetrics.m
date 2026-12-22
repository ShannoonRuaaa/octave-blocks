function m = getMetrics (sig)
  % GETMETRICS  Compute summary and step-response metrics for a signal or timeseries.
  if (isa (sig, 'Simulink.sdi.Signal'))
    t = sig.Values.Time(:); y = sig.Values.Data(:);
  elseif (isstruct (sig) && isfield (sig, 'Values'))
    t = sig.Values.Time(:); y = sig.Values.Data(:);
  elseif (isstruct (sig) && isfield (sig, 'Time') && isfield (sig, 'Data'))
    t = sig.Time(:); y = sig.Data(:);
  else
    y = double (sig(:));
    t = (0:numel (y) - 1)';
  endif
  ymin = min (y); ymax = max (y);
  y0 = y(1); yf = y(end);
  dy = yf - y0;
  overshoot = 0;
  rise_time = NaN;
  settling_time = NaN;
  if (abs (dy) > 1e-12)
    if (dy > 0)
      overshoot = max (0, (ymax - yf) / abs (dy) * 100);
      i10 = find (y >= y0 + 0.1 * dy, 1);
      i90 = find (y >= y0 + 0.9 * dy, 1);
    else
      overshoot = max (0, (yf - ymin) / abs (dy) * 100);
      i10 = find (y <= y0 + 0.1 * dy, 1);
      i90 = find (y <= y0 + 0.9 * dy, 1);
    endif
    if (! isempty (i10) && ! isempty (i90))
      rise_time = t(i90) - t(i10);
    endif
    outside = find (abs (y - yf) > 0.02 * abs (dy));
    if (isempty (outside))
      settling_time = t(1);
    elseif (outside(end) < numel (t))
      settling_time = t(outside(end) + 1);
    else
      settling_time = t(end);
    endif
  endif
  m = struct ('Min', ymin, 'Max', ymax, 'Mean', mean (y), 'Median', median (y), ...
              'Std', std (y), 'RMS', sqrt (mean (y .^ 2)), ...
              'PeakToPeak', ymax - ymin, 'Overshoot', overshoot, ...
              'RiseTime', rise_time, 'SettlingTime', settling_time, ...
              'StartTime', t(1), 'StopTime', t(end), 'NumSamples', numel (y));
endfunction
