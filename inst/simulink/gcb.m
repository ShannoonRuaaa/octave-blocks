function varargout = gcb (varargin)
  % GCB  Return the path of the current block.
  % Simulink-compatible wrapper around ob_simulink ('gcb', ...).
  if (nargout == 0)
    ob_simulink ('gcb', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('gcb', varargin{:});
  endif
endfunction
