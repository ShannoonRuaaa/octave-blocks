function varargout = slIsFileChangedOnDisk (varargin)
  % SLISFILECHANGEDONDISK  Return true if a loaded model file changed on disk.
  % Simulink-compatible wrapper around ob_simulink ('slIsFileChangedOnDisk', ...).
  if (nargout == 0)
    ob_simulink ('slIsFileChangedOnDisk', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('slIsFileChangedOnDisk', varargin{:});
  endif
endfunction
