function varargout = getConfigSet (varargin)
  % GETCONFIGSET  Return a named Simulink.ConfigSet attached to a loaded model.
  % Simulink-compatible wrapper around ob_simulink ('getConfigSet', ...).
  if (nargout == 0)
    ob_simulink ('getConfigSet', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('getConfigSet', varargin{:});
  endif
endfunction
