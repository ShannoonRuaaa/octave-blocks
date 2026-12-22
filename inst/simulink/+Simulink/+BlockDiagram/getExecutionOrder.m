function varargout = getExecutionOrder (varargin)
  % GETEXECUTIONORDER  Return compiled topological execution order of a model.
  % Simulink-compatible wrapper around ob_simulink ('getExecutionOrder', ...).
  if (nargout == 0)
    ob_simulink ('getExecutionOrder', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('getExecutionOrder', varargin{:});
  endif
endfunction
