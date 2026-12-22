function varargout = dlinmod (varargin)
  % DLINMOD  Extract discrete-time state-space linearization of a loaded model.
  % Simulink-compatible wrapper around ob_simulink ('dlinmod', ...).
  if (nargout == 0)
    ob_simulink ('dlinmod', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('dlinmod', varargin{:});
  endif
endfunction
