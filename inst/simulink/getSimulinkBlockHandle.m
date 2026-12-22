function varargout = getSimulinkBlockHandle (varargin)
  % GETSIMULINKBLOCKHANDLE  Return numeric handle(s) for block or diagram path(s).
  % Simulink-compatible wrapper around ob_simulink ('getSimulinkBlockHandle', ...).
  if (nargout == 0)
    ob_simulink ('getSimulinkBlockHandle', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('getSimulinkBlockHandle', varargin{:});
  endif
endfunction
