function varargout = findBlocksOfType (varargin)
  % FINDBLOCKSOFTYPE  Find block handles of a given BlockType.
  % Simulink-compatible wrapper around ob_simulink ('findBlocksOfType', ...).
  if (nargout == 0)
    ob_simulink ('findBlocksOfType', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('findBlocksOfType', varargin{:});
  endif
endfunction
