function varargout = allBlockDiagrams (varargin)
  % ALLBLOCKDIAGRAMS  List loaded block diagrams, optionally filtered by type.
  % Simulink-compatible wrapper around ob_simulink ('allBlockDiagrams', ...).
  if (nargout == 0)
    ob_simulink ('allBlockDiagrams', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('allBlockDiagrams', varargin{:});
  endif
endfunction
