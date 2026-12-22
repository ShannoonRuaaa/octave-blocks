function y = ob_simulink_log10 (x)
  % Base-10 logarithm for the Simulink command API's real signals.
  y = log10 (x);
  if (isreal (x))
    y = real (y);
    y(x < 0) = NaN;
  endif
endfunction
