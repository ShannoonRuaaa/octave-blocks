function varargout = connectBlocks (varargin)
  % CONNECTBLOCKS  Connect two blocks in a diagram by port indices.
  % Simulink-compatible wrapper around ob_simulink ('connectBlocks', ...).
  if (nargout == 0)
    ob_simulink ('connectBlocks', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('connectBlocks', varargin{:});
  endif
endfunction
