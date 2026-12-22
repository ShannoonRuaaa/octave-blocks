function varargout = add_param (varargin)
  % ADD_PARAM  Add custom user parameters to a loaded model or block.
  % Simulink-compatible wrapper around ob_simulink ('add_param', ...).
  if (nargout == 0)
    ob_simulink ('add_param', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('add_param', varargin{:});
  endif
endfunction
