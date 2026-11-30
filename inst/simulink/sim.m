function varargout = sim (varargin)
  % SIM  Simulate a system.
  %   out = sim (NAME)
  %   out = sim (NAME, TIMESPAN)
  %   out = sim (NAME, TIMESPAN, OPTIONS)
  %   out = sim (NAME, 'Param', VALUE, ...)
  %   [t, x, y] = sim (NAME[, TIMESPAN[, OPTIONS]])
  %
  % Simulink-compatible wrapper around ob_simulink ('sim', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  % sim does not change the system or mark it dirty.
  %
  % Inputs:
  %   NAME      loaded system name.
  %   TIMESPAN  stop time, [start stop], or a vector of output times.
  %   OPTIONS   struct of configuration overrides (fields named as below).
  %   'Param', VALUE
  %             configuration overrides for this run: StartTime, StopTime,
  %             Solver, FixedStep, RelTol, AbsTol, MaxStep, ZeroCrossControl,
  %             SaveFormat, ReturnWorkspaceOutputs, SimulationMode
  %             ('normal', 'accelerator' or 'rapid-accelerator'), and
  %             LoadExternalInput ('on' feeds the root In1 ports from
  %             ExternalInput, a [t u] matrix or a structure with time).
  %             SaveOutput, SaveTime and SrcWorkspace are ignored.
  %
  % Outputs:
  %   out       struct (Simulink returns a Simulink.SimulationOutput):
  %             tout     column of output times;
  %             yout     root Out1 signals in port order, in the SaveFormat:
  %                      'Array' (default; one column per signal element),
  %                      'Structure', 'StructureWithTime' or 'Dataset' (a
  %                      Dataset-like struct, see ob_simulink); [] without
  %                      root Out1 blocks;
  %             VAR      one field per To Workspace VariableName;
  %             logsout  Scope logs (an Octave Blocks extension);
  %             who      sorted names of the logged variables;
  %             ErrorMessage, SimulationMetadata (ModelInfo, TimingInfo,
  %             Solver, Accelerated, ExecutionInfo, ...) and result (the
  %             full ob_run result).
  %   t, x, y   legacy outputs, only with ReturnWorkspaceOutputs 'off' and
  %             no name/value pairs: tout, [] (states are not returned) and
  %             yout.  Otherwise more than one output is an
  %             ob_simulink:Usage error.
  %
  % Errors: ob_simulink:NotFound, ob_simulink:UnknownParameter,
  % ob_simulink:InvalidParameter, ob_simulink:UnsupportedSolver and
  % ob_simulink:Usage; see SIMULINK_API.md.
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Sources/Step', 'm/Step');
  %   add_block ('simulink/Continuous/Transfer Fcn', 'm/P', ...
  %              'Denominator', '[1 1]');
  %   add_block ('simulink/Sinks/Out1', 'm/y');
  %   add_line ('m', 'Step/1', 'P/1');
  %   add_line ('m', 'P/1', 'y/1');
  %   out = sim ('m', 'StopTime', '5');
  %   plot (out.tout, out.yout);
  %   out = sim ('m', [0 2]);                    % start and stop times
  %   bdclose ('m');
  %
  % See also: set_param, ob_run, ob_simulink.
  varargout = cell (1, max (1, nargout));
  [varargout{:}] = ob_simulink ('sim', varargin{:});
endfunction
