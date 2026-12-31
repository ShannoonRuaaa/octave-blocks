function knots = ob_repeat_knots (signal, start_time, end_time)
  % The original table already supplies the first cycle's boundaries.
  step = signal.repeat_step;
  first = signal.t(1);
  lo = max (numel (signal.t), floor ((start_time - first) / step));
  hi = ceil ((end_time - first) / step);
  if (! isfinite (hi) || hi > flintmax () - 1 || hi - lo > 1e6)
    error ('ob_run: repeating input exceeds clock precision or 1e6 segments per integration interval');
  endif
  knots = first + (lo:hi) * step;
  knots = knots(knots > start_time & knots < end_time);
endfunction
