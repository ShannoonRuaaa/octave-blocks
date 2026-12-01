function varargout = add_line (varargin)
  % ADD_LINE  Connect a block output port to a block input port.
  %   add_line (SYS, 'SRC/PORT', 'DST/PORT')
  %   id = add_line (SYS, 'SRC/PORT', 'DST/PORT')
  %
  % Simulink-compatible wrapper around ob_simulink ('add_line', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  % The system is marked dirty.
  %
  % Inputs:
  %   SYS         system or subsystem holding both blocks, e.g. 'm' or
  %               'm/Sub'.
  %   'SRC/PORT'  source block name and output port number, e.g. 'C/1'.
  %   'DST/PORT'  destination block name and input port number, e.g. 'G/1'.
  %               A subsystem's control inputs are named 'Sub/Enable',
  %               'Sub/Trigger' or 'Sub/Reset'.
  %
  % Outputs:
  %   id          text 'SYS:SRC/PORT->DST/PORT' naming the line (returned
  %               only when requested; Simulink returns a numeric handle).
  %
  % Errors: ob_simulink:NotFound (unknown system, block or port) and
  % ob_simulink:Usage (endpoints not written 'Block/port').
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Sources/Constant', 'm/C');
  %   add_block ('simulink/Math Operations/Gain', 'm/G', 'Gain', '2');
  %   add_block ('simulink/Sinks/Out1', 'm/y');
  %   add_line ('m', 'C/1', 'G/1');
  %   add_line ('m', 'G/1', 'y/1');
  %   out = sim ('m', 'StopTime', '1');
  %   out.yout(end)                              % 2
  %   bdclose ('m');
  %
  % See also: delete_line, add_block, ob_simulink.
  [varargout{1:nargout}] = ob_simulink ('add_line', varargin{:});
endfunction
