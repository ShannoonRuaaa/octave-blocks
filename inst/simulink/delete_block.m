function varargout = delete_block (varargin)
  % DELETE_BLOCK  Remove a block and its lines.
  %   delete_block (PATH)
  %
  % Simulink-compatible wrapper around ob_simulink ('delete_block', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  % The system is marked dirty.
  %
  % Inputs:
  %   PATH  block path such as 'm/G' or 'm/Sub/G', or a cell array of
  %         paths.  Deleting an In1/Out1 renumbers the remaining ports and
  %         the parent's lines, as Simulink does; deleting an Enable,
  %         Trigger or Reset block changes its subsystem's execution mode.
  %
  % Outputs: none.
  %
  % Errors: ob_simulink:NotFound when the system or block does not exist.
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Sources/Constant', 'm/C');
  %   add_block ('simulink/Sinks/Terminator', 'm/T');
  %   add_line ('m', 'C/1', 'T/1');
  %   delete_block ('m/T');                      % also removes the line
  %   find_system ('m')                          % {'m'; 'm/C'}
  %   bdclose ('m');
  %
  % See also: add_block, delete_line, find_system.
  [varargout{1:nargout}] = ob_simulink ('delete_block', varargin{:});
endfunction
