function varargout = bdIsLoaded (varargin)
  % BDISLOADED  True if a system is loaded in the session.
  %   tf = bdIsLoaded (NAME)
  %
  % Simulink-compatible wrapper around ob_simulink ('bdIsLoaded', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  %
  % Inputs:
  %   NAME  system name (a valid identifier, not a block path).
  %
  % Outputs:
  %   tf    logical true when NAME was created by new_system or read by
  %         load_system and has not been closed; false otherwise.
  %
  % Errors: ob_simulink:InvalidName when NAME is not a valid identifier.
  %
  % Example:
  %   new_system ('m');
  %   bdIsLoaded ('m')                           % true
  %   bdclose ('m');
  %   bdIsLoaded ('m')                           % false
  %
  % See also: new_system, load_system, find_system, bdclose.
  varargout = cell (1, max (1, nargout));
  [varargout{:}] = ob_simulink ('bdIsLoaded', varargin{:});
endfunction
