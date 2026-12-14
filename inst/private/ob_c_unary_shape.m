function shape = ob_c_unary_shape (name, input)
  switch (name)
    case 'vec'
      shape = [prod(input) 1];
    case {'min', 'max', 'sum'}
      % Octave reduces the first nonsingleton dimension.
      shape = [1 1];
      if (input(1) > 1), shape(2) = input(2); endif
    otherwise
      shape = input;
  endswitch
endfunction
