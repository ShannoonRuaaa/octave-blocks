function ob_simulink_setup ()
  % OB_SIMULINK_SETUP  Opt in to Simulink-named command wrappers.
  %   ob_simulink_setup ()
  %
  % Adds the package's simulink folder (inst/simulink in a source checkout)
  % to the front of the path, so that new_system, load_system, open_system,
  % save_system, close_system, bdclose, bdIsLoaded, add_block, delete_block,
  % add_line, delete_line, set_param, get_param, find_system and sim call
  % ob_simulink.  These names intentionally take precedence over same-named
  % functions already on the path.  Call it after pkg load octave-blocks;
  % in a source checkout, ob_setup ('simulink') adds the package folders
  % and then calls it.  Without it, call ob_simulink (COMMAND, ...)
  % directly.
  %
  % Inputs: none.
  %
  % Outputs: none.
  %
  % Example:
  %   pkg load octave-blocks     % or, in a source checkout: ob_setup ()
  %   ob_simulink_setup ();
  %   new_system ('m');
  %   add_block ('simulink/Sources/Constant', 'm/C');
  %   find_system ('m')                          % {'m'; 'm/C'}
  %   bdclose ('m');
  %
  % See also: ob_simulink, ob_setup.
  addpath (fullfile(fileparts(mfilename('fullpath')),'simulink'));
endfunction
