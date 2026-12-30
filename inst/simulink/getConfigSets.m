function varargout = getConfigSets (varargin)
  % GETCONFIGSETS  List names of all Simulink.ConfigSets attached to a loaded model.
  % Simulink-compatible wrapper around ob_simulink ('getConfigSets', ...).
  if (nargout == 0)
    ob_simulink ('getConfigSets', varargin{:});
  else
    varargout = cell (1, nargout);
    [varargout{:}] = ob_simulink ('getConfigSets', varargin{:});
  endif
endfunction
