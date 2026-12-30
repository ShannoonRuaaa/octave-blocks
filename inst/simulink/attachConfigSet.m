function varargout = attachConfigSet (varargin)
  % ATTACHCONFIGSET  Attach a Simulink.ConfigSet to a loaded model.
  % Simulink-compatible wrapper around ob_simulink ('attachConfigSet', ...).
  if (nargout == 0)
    ob_simulink ('attachConfigSet', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('attachConfigSet', varargin{:});
  endif
endfunction
