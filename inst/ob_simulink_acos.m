function y = ob_simulink_acos (x)
  % Inverse cosine for the Simulink command API's real signals.
  if (isreal (x))
    x(x > 1) = 1;
    x(x < -1) = -1;
  endif
  y = acos (x);
endfunction
