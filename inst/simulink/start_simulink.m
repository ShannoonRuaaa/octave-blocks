function varargout = start_simulink (varargin)
  % START_SIMULINK  Start the Simulink compatibility session.
  % Simulink-compatible wrapper around ob_simulink ('start_simulink', ...).
  if (nargout == 0)
    ob_simulink ('start_simulink', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('start_simulink', varargin{:});
  endif
endfunction
