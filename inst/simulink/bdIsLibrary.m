function varargout = bdIsLibrary (varargin)
  % BDISLIBRARY  Return true if a loaded block diagram is a Library.
  % Simulink-compatible wrapper around ob_simulink ('bdIsLibrary', ...).
  if (nargout == 0)
    ob_simulink ('bdIsLibrary', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('bdIsLibrary', varargin{:});
  endif
endfunction
