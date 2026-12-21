function y = ob_simulink_lower (x, lo)
  % Apply the lower Saturation limit with scalar expansion, retaining NaN
  % and the signal's sign at a zero tie.
  if (! isscalar (x) && ! isscalar (lo) && ! size_equal (x, lo))
    error ('ob_simulink:InvalidParameter', 'Saturation input and lower limit sizes must match');
  endif
  y = ifelse (lo > x, lo, x);
endfunction
