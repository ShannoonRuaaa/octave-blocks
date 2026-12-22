function varargout = findBlocks (varargin)
  % FINDBLOCKS  Find block handles matching parameter filters and FindOptions.
  % Simulink-compatible wrapper around ob_simulink ('findBlocks', ...).
  if (nargout == 0)
    ob_simulink ('findBlocks', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('findBlocks', varargin{:});
  endif
endfunction
