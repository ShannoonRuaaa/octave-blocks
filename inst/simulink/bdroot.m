function varargout = bdroot (varargin)
  % BDROOT  Return the root block diagram name for a path, handle, or gcs.
  % Simulink-compatible wrapper around ob_simulink ('bdroot', ...).
  if (nargout == 0)
    ob_simulink ('bdroot', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('bdroot', varargin{:});
  endif
endfunction
