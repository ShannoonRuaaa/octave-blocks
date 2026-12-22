function varargout = trim (varargin)
  % TRIM  Find a steady-state operating point (x, u, y, dx) of a loaded model.
  % Simulink-compatible wrapper around ob_simulink ('trim', ...).
  if (nargout == 0)
    ob_simulink ('trim', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('trim', varargin{:});
  endif
endfunction
