function varargout = new_system (varargin)
  % NEW_SYSTEM  Create an empty system in the session.
  %   new_system (NAME)
  %   name = new_system (NAME)
  %
  % Simulink-compatible wrapper around ob_simulink ('new_system', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  %
  % Inputs:
  %   NAME  name of the new system: a valid identifier that is not already
  %         loaded.  The system starts with Simulink's configuration
  %         defaults (StartTime '0.0', StopTime '10.0', Solver
  %         'VariableStepAuto', ...), except SaveFormat 'Array'.
  %
  % Outputs:
  %   name  NAME (returned only when requested; Simulink returns a handle).
  %
  % Errors: ob_simulink:InvalidName and ob_simulink:NameInUse.
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Sources/Step', 'm/Step');
  %   add_block ('simulink/Sinks/Out1', 'm/y');
  %   add_line ('m', 'Step/1', 'y/1');
  %   out = sim ('m', 'StopTime', '2');
  %   plot (out.tout, out.yout);
  %   bdclose ('m');
  %
  % See also: load_system, add_block, bdclose, ob_simulink.
  [varargout{1:nargout}] = ob_simulink ('new_system', varargin{:});
endfunction
