function ob_check_port_shape (port, expected, actual)
  if (! isequal (expected, actual))
    error ('octave_blocks:PortShape', 'Inport %d expects shape %dx%d, received %dx%d', ...
           port, expected(1), expected(2), actual(1), actual(2));
  endif
endfunction
