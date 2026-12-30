function varargout = replace_block (varargin)
  % REPLACE_BLOCK  Replace matching blocks in a system while preserving connections.
  % Simulink-compatible wrapper around ob_simulink ('replace_block', ...).
  if (nargout == 0)
    ob_simulink ('replace_block', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('replace_block', varargin{:});
  endif
endfunction
