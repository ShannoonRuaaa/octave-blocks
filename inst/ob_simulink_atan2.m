function z = ob_simulink_atan2 (y, x)
  % Simulink Trigonometry defines the origin as +0 for all zero signs.
  z = atan2 (y, x);
  z((x == 0) & (y == 0)) = 0;
endfunction
