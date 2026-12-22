function varargout = bdIsDirty (varargin)
  % BDISDIRTY  Return true if a loaded block diagram has unsaved edits.
  % Simulink-compatible wrapper around ob_simulink ('bdIsDirty', ...).
  if (nargout == 0)
    ob_simulink ('bdIsDirty', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('bdIsDirty', varargin{:});
  endif
endfunction
