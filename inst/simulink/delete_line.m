function varargout = delete_line (varargin)
  % DELETE_LINE  Remove the line between two ports.
  %   delete_line (SYS, 'SRC/PORT', 'DST/PORT')
  %
  % Simulink-compatible wrapper around ob_simulink ('delete_line', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  % The system is marked dirty.
  %
  % Inputs:
  %   SYS         system or subsystem holding both blocks, e.g. 'm'.
  %   'SRC/PORT'  source block name and output port number, e.g. 'C/1'.
  %   'DST/PORT'  destination block name and input port number (or
  %               'Sub/Enable', 'Sub/Trigger', 'Sub/Reset'), as in add_line.
  %
  % Outputs: none.
  %
  % Errors: ob_simulink:NotFound when the block, port or line does not
  % exist, and ob_simulink:Usage for malformed endpoints.
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Sources/Constant', 'm/C');
  %   add_block ('simulink/Sinks/Out1', 'm/y');
  %   add_line ('m', 'C/1', 'y/1');
  %   delete_line ('m', 'C/1', 'y/1');
  %   bdclose ('m');
  %
  % See also: add_line, delete_block.
  [varargout{1:nargout}] = ob_simulink ('delete_line', varargin{:});
endfunction
