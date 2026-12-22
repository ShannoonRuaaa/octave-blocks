function varargout = detachConfigSet (varargin)
  % DETACHCONFIGSET  Detach an inactive Simulink.ConfigSet from a loaded model.
  % Simulink-compatible wrapper around ob_simulink ('detachConfigSet', ...).
  if (nargout == 0)
    ob_simulink ('detachConfigSet', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('detachConfigSet', varargin{:});
  endif
endfunction
