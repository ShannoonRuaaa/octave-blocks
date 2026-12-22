function sys_d = sldiscmdl (model, ts, method)
  % SLDISCMDL  Discretize a continuous-time Simulink model via dlinmod.
  if (nargin < 2 || isempty (ts))
    ts = 0.1;
  end
  if (nargin < 3 || isempty (method))
    method = 'zoh';
  end
  [A, B, C, D] = dlinmod (model, ts);
  sys_d = struct ('A', A, 'B', B, 'C', C, 'D', D, ...
                  'Ts', ts, 'Method', char (method), 'Model', char (model));
endfunction
