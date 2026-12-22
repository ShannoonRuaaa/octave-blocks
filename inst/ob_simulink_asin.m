function y = ob_simulink_asin (x)
  % Inverse sine for the Simulink command API's real signals.
  if (isreal (x))
    x(x > 1) = 1;
    x(x < -1) = -1;
  endif
  y = asin (x);
endfunction
