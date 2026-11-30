function varargout = bdclose (varargin)
  % BDCLOSE  Unload systems, discarding unsaved changes.
  %   bdclose (NAME)
  %   bdclose ('all')
  %   bdclose ()
  %
  % Simulink-compatible wrapper around ob_simulink ('bdclose', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  %
  % Inputs:
  %   NAME  system name, or a path inside a system (its root system is
  %         closed).  'all', or no input, closes every loaded system.
  %         Unsaved changes are always discarded (use close_system to keep
  %         them), and a name that is not loaded is ignored.
  %
  % Outputs: none.
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Sources/Constant', 'm/C');
  %   bdclose ('m');                             % no save, no error
  %   bdIsLoaded ('m')                           % false
  %   bdclose ('all');
  %
  % See also: close_system, save_system, bdIsLoaded.
  [varargout{1:nargout}] = ob_simulink ('bdclose', varargin{:});
endfunction
