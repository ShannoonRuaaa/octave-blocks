function sys_lin = linearize (model, varargin)
  % LINEARIZE  Compute linear state-space model via linmod wrapper.
  if (! isempty (varargin))
    error ('octave_blocks:InvalidInput', 'linearize supports only a model name');
  endif
  [A, B, C, D] = linmod (model);
  sys_lin = struct ('A', A, 'B', B, 'C', C, 'D', D, ...
                    'Ts', 0, 'Model', char (model));
endfunction
