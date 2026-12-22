function varargout = isSimulinkStarted (varargin)
  % ISSIMULINKSTARTED  Return true when the Simulink compatibility session is active.
  % Simulink-compatible wrapper around ob_simulink ('isSimulinkStarted', ...).
  if (nargout == 0)
    ob_simulink ('isSimulinkStarted', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('isSimulinkStarted', varargin{:});
  endif
endfunction
