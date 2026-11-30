function varargout = set_param (varargin)
  % SET_PARAM  Set model configuration or block parameters.
  %   set_param (OBJ, 'Param', VALUE, ...)
  %
  % Simulink-compatible wrapper around ob_simulink ('set_param', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  %
  % Inputs:
  %   OBJ    system name ('m') or block path ('m/G' or 'm/Sub/G').
  %   'Param', VALUE
  %          one or more pairs.  Names are case-insensitive; VALUE is text
  %          or a number (stored as text).
  %          - system: StartTime, StopTime, Solver, FixedStep, RelTol,
  %            AbsTol, MaxStep, ZeroCrossControl, SaveFormat,
  %            ReturnWorkspaceOutputs and SimulationMode; 'Dirty', 'off'
  %            clears the dirty flag.
  %          - block: its dialog parameters, plus Name and Position
  %            ([left top right bottom]).  Setting an In1/Out1 Port
  %            renumbers the other ports.  Block parameters are Octave
  %            expressions evaluated in the base workspace, here and again
  %            at sim.
  %   Every change marks the system dirty; on error it is left unchanged.
  %
  % Outputs: none.
  %
  % Errors: ob_simulink:UnknownParameter, ob_simulink:InvalidParameter,
  % ob_simulink:UnsupportedSolver, ob_simulink:NotFound and
  % ob_simulink:Usage.
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Sources/Constant', 'm/C');
  %   add_block ('simulink/Sinks/Out1', 'm/y');
  %   add_line ('m', 'C/1', 'y/1');
  %   set_param ('m/C', 'Value', '4');
  %   set_param ('m', 'StopTime', '1', 'Solver', 'ode4');
  %   out = sim ('m');
  %   out.yout(end)                              % 4
  %   bdclose ('m');
  %
  % See also: get_param, sim, ob_simulink.
  [varargout{1:nargout}] = ob_simulink ('set_param', varargin{:});
endfunction
