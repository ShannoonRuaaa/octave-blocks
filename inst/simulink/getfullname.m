function varargout = getfullname (varargin)
  % GETFULLNAME  Convert a Simulink handle or path to a full block path.
  % Simulink-compatible wrapper around ob_simulink ('getfullname', ...).
  if (nargout == 0)
    ob_simulink ('getfullname', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('getfullname', varargin{:});
  endif
endfunction
