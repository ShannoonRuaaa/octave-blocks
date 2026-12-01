function varargout = open_system (varargin)
  % OPEN_SYSTEM  Open a loaded system in the Octave Blocks editor.
  %   open_system (NAME)
  %   fig = open_system (NAME)
  %
  % Simulink-compatible wrapper around ob_simulink ('open_system', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  % The editor needs a Qt graphics session.  It edits a copy of the
  % system: use its Save button to write a file, and load_system to read
  % the file back.
  %
  % Inputs:
  %   NAME  name of a loaded system (a block path opens its root system).
  %
  % Outputs:
  %   fig   figure handle of the editor (returned only when requested).
  %
  % Errors: ob_simulink:NotFound when NAME is not loaded, and
  % octave_blocks:QtUnavailable without Qt graphics.
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Sources/Sine Wave', 'm/Sine');
  %   add_block ('simulink/Sinks/Scope', 'm/Scope');
  %   add_line ('m', 'Sine/1', 'Scope/1');
  %   fig = open_system ('m');
  %
  % See also: octave_blocks, new_system, load_system.
  [varargout{1:nargout}] = ob_simulink ('open_system', varargin{:});
endfunction
