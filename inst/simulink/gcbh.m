function varargout = gcbh (varargin)
  % GCBH  Return the numeric handle of the current block (-1 if none).
  % Simulink-compatible wrapper around ob_simulink ('gcbh', ...).
  if (nargout == 0)
    ob_simulink ('gcbh', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('gcbh', varargin{:});
  endif
endfunction
