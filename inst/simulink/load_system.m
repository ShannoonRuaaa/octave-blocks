function varargout = load_system (varargin)
  % LOAD_SYSTEM  Load an Octave Blocks model file as a system.
  %   load_system (FILE)
  %   name = load_system (FILE)
  %
  % Simulink-compatible wrapper around ob_simulink ('load_system', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  %
  % Inputs:
  %   FILE  Octave Blocks .mat model file ('.mat' is added when FILE has no
  %         extension).  The system is named after the file's base name; if
  %         a system of that name is already loaded, nothing is read.  The
  %         run settings saved with the model (times, solver, tolerances)
  %         become its configuration parameters.  Simulink .slx and .mdl
  %         files are rejected with ob_simulink:UnsupportedFile.
  %
  % Outputs:
  %   name  the system name (returned only when requested).
  %
  % Example:
  %   file = fullfile (tempdir (), 'ob_demo.mat');
  %   new_system ('ob_demo');
  %   add_block ('simulink/Sources/Constant', 'ob_demo/C');
  %   save_system ('ob_demo', file);
  %   bdclose ('ob_demo');
  %   name = load_system (file)                  % 'ob_demo'
  %   find_system (name)                         % {'ob_demo'; 'ob_demo/C'}
  %   bdclose (name);
  %
  % See also: save_system, new_system, close_system.
  [varargout{1:nargout}] = ob_simulink ('load_system', varargin{:});
endfunction
