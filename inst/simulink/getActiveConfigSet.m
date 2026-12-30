function varargout = getActiveConfigSet (varargin)
  % GETACTIVECONFIGSET  Return the active Simulink.ConfigSet of a loaded model.
  % Simulink-compatible wrapper around ob_simulink ('getActiveConfigSet', ...).
  if (nargout == 0)
    ob_simulink ('getActiveConfigSet', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('getActiveConfigSet', varargin{:});
  endif
endfunction
