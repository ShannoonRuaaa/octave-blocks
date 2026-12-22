function y = ob_simulink_upper (x, hi)
  % Apply the upper Saturation limit with scalar expansion.
  if (! isscalar (x) && ! isscalar (hi) && ! size_equal (x, hi))
    error ('ob_simulink:InvalidParameter', 'Saturation input and upper limit sizes must match');
  endif
  y = ifelse (hi < x, hi, x);
endfunction
