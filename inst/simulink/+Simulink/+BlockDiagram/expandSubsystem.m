function varargout = expandSubsystem (varargin)
  % EXPANDSUBSYSTEM  Expand a virtual Subsystem inline into its parent diagram.
  % Simulink-compatible wrapper around ob_simulink ('expandSubsystem', ...).
  if (nargout == 0)
    ob_simulink ('expandSubsystem', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('expandSubsystem', varargin{:});
  endif
endfunction
