function varargout = setActiveConfigSet (varargin)
  % SETACTIVECONFIGSET  Activate an attached Simulink.ConfigSet on a loaded model.
  % Simulink-compatible wrapper around ob_simulink ('setActiveConfigSet', ...).
  if (nargout == 0)
    ob_simulink ('setActiveConfigSet', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('setActiveConfigSet', varargin{:});
  endif
endfunction
