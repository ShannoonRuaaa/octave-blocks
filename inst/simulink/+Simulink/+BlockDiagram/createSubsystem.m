function varargout = createSubsystem (varargin)
  % CREATESUBSYSTEM  Group selected blocks into a new virtual Subsystem.
  % Simulink-compatible wrapper around ob_simulink ('createSubsystem', ...).
  if (nargout == 0)
    ob_simulink ('createSubsystem', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('createSubsystem', varargin{:});
  endif
endfunction
