function y = ob_simulink_sqrt (x)
  % Simulink Sqrt emits positive zero for a real negative zero input.
  y = sqrt (x);
  if (isreal (x))
    if (ob_r2026b () && ! isreal (y))
      y = real (y);
      y(x < 0) = NaN;
    endif
    y(x == 0) = 0;
  endif
endfunction
