function varargout = delete_param (varargin)
  % DELETE_PARAM  Delete custom user parameters from a loaded model or block.
  % Simulink-compatible wrapper around ob_simulink ('delete_param', ...).
  if (nargout == 0)
    ob_simulink ('delete_param', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('delete_param', varargin{:});
  endif
endfunction
