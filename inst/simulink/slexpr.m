function s = slexpr (expr)
  % SLEXPR  Create a Simulink expression wrapper object (matches Simulink.data.Expression).
  if (nargin < 1)
    expr = '';
  end
  if (~ischar (expr) && ~isstring (expr))
    error ('octave_blocks:InvalidInput', 'slexpr: expression must be a string.');
  end
  s = struct ('ExpressionString', char (expr));
endfunction
