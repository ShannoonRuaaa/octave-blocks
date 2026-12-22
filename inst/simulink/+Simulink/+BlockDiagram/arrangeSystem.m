function varargout = arrangeSystem (varargin)
  % ARRANGESYSTEM  Auto-layout blocks left-to-right by topological depth.
  % Simulink-compatible wrapper around ob_simulink ('arrangeSystem', ...).
  if (nargout == 0)
    ob_simulink ('arrangeSystem', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('arrangeSystem', varargin{:});
  endif
endfunction
