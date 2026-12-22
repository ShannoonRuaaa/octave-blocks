function varargout = MDLInfo (varargin)
  % MDLINFO  Read metadata and description from a saved model file without loading it.
  % Simulink-compatible wrapper around ob_simulink ('MDLInfo', ...).
  if (nargout == 0)
    ob_simulink ('MDLInfo', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('MDLInfo', varargin{:});
  endif
endfunction
