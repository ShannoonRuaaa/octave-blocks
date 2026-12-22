function varargout = gcs (varargin)
  % GCS  Return the path of the current system.
  % Simulink-compatible wrapper around ob_simulink ('gcs', ...).
  if (nargout == 0)
    ob_simulink ('gcs', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('gcs', varargin{:});
  endif
endfunction
