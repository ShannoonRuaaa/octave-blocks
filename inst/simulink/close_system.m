function varargout = close_system (varargin)
  % CLOSE_SYSTEM  Close a system, optionally saving it first.
  %   close_system (NAME)
  %   close_system (NAME, SAVE)
  %   close_system (NAME, FILE)
  %   close_system ('sys/Block')
  %
  % Simulink-compatible wrapper around ob_simulink ('close_system', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  %
  % Inputs:
  %   NAME  loaded system name.  A block path such as 'm/Sub' only closes
  %         that block's window, so the system stays loaded.  A system that
  %         is not loaded is ignored.
  %   SAVE  0 (false, 'off') discards the changes; 1 (true, 'on') saves the
  %         system first, to its file or to NAME.mat when it has none.
  %   FILE  .mat file to save the system to before closing.
  %   Like Simulink, close_system (NAME) on a modified (dirty) system does
  %   not close it and raises ob_simulink:UnsavedChanges.
  %
  % Outputs: none.
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Sources/Constant', 'm/C');
  %   close_system ('m', 0);                     % discard the change
  %   bdIsLoaded ('m')                           % false
  %
  % See also: bdclose, save_system, load_system.
  [varargout{1:nargout}] = ob_simulink ('close_system', varargin{:});
endfunction
