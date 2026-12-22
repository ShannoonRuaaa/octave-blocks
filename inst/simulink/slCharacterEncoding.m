function varargout = slCharacterEncoding (varargin)
  % SLCHARACTERENCODING  Get or set the session character encoding (default UTF-8).
  % Simulink-compatible wrapper around ob_simulink ('slCharacterEncoding', ...).
  if (nargout == 0)
    ob_simulink ('slCharacterEncoding', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('slCharacterEncoding', varargin{:});
  endif
endfunction
