function y = ob_simulink_log (x)
  % Natural logarithm for the Simulink command API's real signals.
  y = log (x);
  if (isreal (x))
    y = real (y);
    y(x < 0) = NaN;
  endif
endfunction
