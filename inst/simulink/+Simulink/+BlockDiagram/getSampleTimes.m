function varargout = getSampleTimes (varargin)
  % GETSAMPLETIMES  Return compiled sample-time descriptors of a model.
  % Simulink-compatible wrapper around ob_simulink ('getSampleTimes', ...).
  if (nargout == 0)
    ob_simulink ('getSampleTimes', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('getSampleTimes', varargin{:});
  endif
endfunction
