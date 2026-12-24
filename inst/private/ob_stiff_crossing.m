function [times, solution, crossed] = ob_stiff_crossing (rhs, start, finish, initial, settings, guard, turns)
  % Stop IDA on the first accepted step containing a control change.
  % Work in elapsed time so restarting close to a clock hit remains
  % possible even when the absolute times differ by only a few ulps.
  previous = start;
  x = initial;
  slope = settings.InitialSlope;
  baseline = guard (start,initial);
  crossed = false;
  root = []; value = [];
  settings.OutputFcn = @inspect;
  [elapsed, solution] = ode15s (@(s,y) rhs (start+s,y), [0 finish-start], initial, settings);
  times = start + elapsed;
  if (crossed)
    keep = times < root;
    times = [times(keep); root];
    solution = [solution(keep,:); value'];
  endif

  function stop = inspect (s, y, flag)
    stop = false;
    if (! isempty (flag) || crossed), return; endif
    t = min (start+s,finish);
    h = t-previous;
    if (h <= 0), return; endif
    y = y(:);
    next = rhs (t,y);
    % Cubic Hermite interpolation from the accepted endpoints and
    % their derivatives, in normalized step coordinates.
    delta = y-x;
    dense = [h*slope, 3*delta-h*(2*slope+next), h*(slope+next)-2*delta];
    probes = [];
    if (! isempty (turns)), probes = turns (previous,h,x,dense); endif
    lo = previous;
    for z = [probes 1]
      hi = previous+h*z;
      if (z == 1), hi = t; candidate = y;
      else candidate = x + dense*[z;z^2;z^3]; endif
      if (hi <= lo), continue; endif
      if (any (guard (hi,candidate) != baseline))
        while (hi-lo > 8*eps (max (abs ([previous t]))))
          mid = lo+(hi-lo)/2;
          q = (mid-previous)/h;
          trial = x + dense*[q;q^2;q^3];
          if (any (guard (mid,trial) != baseline))
            hi = mid; candidate = trial;
          else
            lo = mid;
          endif
        endwhile
        root = hi; value = candidate;
        crossed = true; stop = true;
        return;
      endif
      lo = hi;
    endfor
    previous = t; x = y; slope = next;
  endfunction
endfunction
