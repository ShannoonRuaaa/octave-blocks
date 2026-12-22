function varargout = linmod (varargin)
  % LINMOD  Linearize a loaded Simulink model around an operating point.
  % Simulink-compatible wrapper around ob_simulink ('linmod', ...).
  if (nargout == 0)
    ob_simulink ('linmod', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('linmod', varargin{:});
  endif
endfunction
