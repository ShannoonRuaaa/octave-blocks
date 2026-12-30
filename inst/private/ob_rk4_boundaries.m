function refined = ob_rk4_boundaries (boundaries, maxstep)
  % Use the same end-point rounding rule as ob_integrate_events. These
  % internal steps do not dispatch clocks or advance discrete state.
  maxstep = double (maxstep);
  cap = max (64, numel (boundaries));
  refined = zeros (1, cap);
  n = 1;
  refined(1) = boundaries(1);
  for endpoint = boundaries(2:end)
    cursor = refined(n);
    if ((endpoint - cursor) / maxstep > 1e6)
      error ('ob_run: RK4 maxstep needs more than 1e6 steps per segment');
    endif
    while (cursor < endpoint)
      finish = min (endpoint, cursor + min (maxstep, endpoint - cursor));
      slack = min ((finish-cursor)/16, 8*eps(1)*max ([realmin() abs(cursor) abs(endpoint)]));
      if (endpoint - finish <= slack), finish = endpoint; endif
      if (finish <= cursor), error ('ob_run: RK4 maxstep cannot advance time'); endif
      n += 1;
      if (n > cap)
        cap = 2 * cap;
        refined(cap) = 0;
      endif
      refined(n) = cursor = finish;
    endwhile
  endfor
  refined = refined(1:n);
endfunction
