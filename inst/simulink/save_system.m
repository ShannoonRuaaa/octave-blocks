function varargout = save_system (varargin)
  % SAVE_SYSTEM  Save a system to an Octave Blocks .mat file.
  %   save_system (NAME)
  %   save_system (NAME, FILE)
  %   file = save_system (...)
  %
  % Simulink-compatible wrapper around ob_simulink ('save_system', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  % The file holds the model and its run settings (times, solver,
  % tolerances; not SaveFormat or ReturnWorkspaceOutputs).  Saving clears
  % the dirty flag and makes FILE the system's file.
  %
  % Inputs:
  %   NAME  loaded system name.
  %   FILE  file to write; '.mat' is added when it has no extension, and
  %         other extensions (.slx, .mdl) are rejected with
  %         ob_simulink:UnsupportedFile.  Default: the file the system was
  %         loaded from or last saved to, otherwise NAME.mat in the current
  %         folder.
  %
  % Outputs:
  %   file  the file name used, as given or defaulted (returned only when
  %         requested).
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Sources/Constant', 'm/C');
  %   file = save_system ('m', fullfile (tempdir (), 'm.mat'));
  %   get_param ('m', 'Dirty')                   % 'off'
  %   bdclose ('m');
  %
  % See also: load_system, close_system.
  [varargout{1:nargout}] = ob_simulink ('save_system', varargin{:});
endfunction
