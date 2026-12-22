function varargout = findop (varargin)
  % FINDOP  Find an operating point struct of a loaded model.
  % Simulink-compatible wrapper around ob_simulink ('findop', ...).
  if (nargout == 0)
    ob_simulink ('findop', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('findop', varargin{:});
  endif
endfunction
