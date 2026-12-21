function refined = ob_rk4_boundaries (boundaries, maxstep)
  % Use the same end-point rounding rule as ob_integrate_events. These
  % internal steps do not dispatch clocks or advance discrete state.
  maxstep = double (maxstep);
  refined = boundaries(1);
  for endpoint = boundaries(2:end)
    cursor = refined(end);
    if ((endpoint - cursor) / maxstep > 1e6)
      error ('ob_run: RK4 maxstep needs more than 1e6 steps per segment');
    endif
    while (cursor < endpoint)
      finish = min (endpoint, cursor + min (maxstep, endpoint - cursor));
      slack = min ((finish-cursor)/16, 8*eps(1)*max ([realmin() abs(cursor) abs(endpoint)]));
      if (endpoint - finish <= slack), finish = endpoint; endif
      if (finish <= cursor), error ('ob_run: RK4 maxstep cannot advance time'); endif
      refined(end+1) = cursor = finish;
    endwhile
  endfor
endfunction
