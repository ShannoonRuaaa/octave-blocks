function grp = Exhaustive (varargin)
  % EXHAUSTIVE  Combine design-study elements as a Cartesian product.
  grp = struct ('Kind', 'Exhaustive', 'Elements', {varargin});
endfunction
