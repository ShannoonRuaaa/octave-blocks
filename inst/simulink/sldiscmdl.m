function sys_d = sldiscmdl (model, ts, method)
  % SLDISCMDL  Discretize a continuous-time Simulink model via dlinmod.
  if (nargin < 2 || isempty (ts))
    ts = 0.1;
  end
  if (nargin < 3 || isempty (method))
    method = 'zoh';
  end
  validateattributes (ts, {'numeric'}, {'real', 'scalar', 'positive', 'finite'});
  if (! strcmpi (method, 'zoh'))
    error ('octave_blocks:InvalidInput', 'Only zero-order hold discretization is supported');
  endif
  [A, B, C, D] = dlinmod (model, ts);
  sys_d = struct ('A', A, 'B', B, 'C', C, 'D', D, ...
                  'Ts', ts, 'Method', char (method), 'Model', char (model));
endfunction
