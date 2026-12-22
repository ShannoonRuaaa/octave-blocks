function varargout = deleteContents (varargin)
  % DELETECONTENTS  Delete all blocks and lines inside a loaded Subsystem.
  % Simulink-compatible wrapper around ob_simulink ('deleteContents', ...).
  if (nargout == 0)
    ob_simulink ('deleteContents', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('deleteContents', varargin{:});
  endif
endfunction
