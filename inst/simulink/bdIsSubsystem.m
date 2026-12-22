function varargout = bdIsSubsystem (varargin)
  % BDISSUBSYSTEM  Return true if a loaded block diagram is a Subsystem diagram.
  % Simulink-compatible wrapper around ob_simulink ('bdIsSubsystem', ...).
  if (nargout == 0)
    ob_simulink ('bdIsSubsystem', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('bdIsSubsystem', varargin{:});
  endif
endfunction
