function varargout = add_block (varargin)
  % ADD_BLOCK  Add a library block, or a copy of a block, to a system.
  %   add_block (SOURCE, DEST)
  %   add_block (SOURCE, DEST, 'Param', VALUE, ...)
  %   path = add_block (...)
  %
  % Simulink-compatible wrapper around ob_simulink ('add_block', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  % The system is marked dirty.
  %
  % Inputs:
  %   SOURCE  library path such as 'simulink/Sources/Constant', or
  %           'built-in/<BlockType>' (see SIMULINK_API.md, Library blocks),
  %           or the path of a block in a loaded system to copy.
  %   DEST    destination path 'system/Name' (or 'system/Sub/Name').
  %   'Param', VALUE
  %           block dialog parameters (names are case-insensitive, values
  %           are text such as '2' or '[1 3 2]'), plus 'MakeNameUnique',
  %           'on' to add a number to the name instead of failing when DEST
  %           is taken.
  %
  % Outputs:
  %   path    full path of the new block (returned only when requested).
  %
  % Errors: ob_simulink:UnsupportedBlock, ob_simulink:NameInUse,
  % ob_simulink:UnknownParameter, ob_simulink:InvalidParameter and
  % ob_simulink:NotFound (system or parent subsystem not loaded).
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Sources/Constant', 'm/C', 'Value', '3');
  %   p = add_block ('simulink/Math Operations/Gain', 'm/G', 'Gain', '2')
  %   get_param ('m/G', 'Gain')                  % '2'
  %   bdclose ('m');
  %
  % See also: add_line, delete_block, set_param, ob_simulink.
  [varargout{1:nargout}] = ob_simulink ('add_block', varargin{:});
endfunction
