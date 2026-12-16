function y = ob_simulink_sqrt (x)
  % Simulink Sqrt emits positive zero for a real negative zero input.
  y = sqrt (x);
  if (isreal (x)), y(x == 0) = 0; endif
endfunction
