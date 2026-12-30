function varargout = addterms (varargin)
  % ADDTERMS  Attach Ground/Terminator blocks to unconnected ports.
  % Simulink-compatible wrapper around ob_simulink ('addterms', ...).
  if (nargout == 0)
    ob_simulink ('addterms', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('addterms', varargin{:});
  endif
endfunction
