function cs = ConfigSet (name = 'Configuration', varargin)
  % CONFIGSET  Create a Simulink.ConfigSet-compatible struct.
  params = struct ('StartTime', '0.0', 'StopTime', '10.0', 'SolverType', 'Variable-step', ...
                   'Solver', 'VariableStepAuto', 'FixedStep', 'auto', 'MaxStep', 'auto', ...
                   'RelTol', '1e-3', 'AbsTol', 'auto', 'SaveFormat', 'Array', ...
                   'SimulationMode', 'normal');
  if (mod (numel (varargin), 2) != 0)
    error ('ob_simulink:Usage', 'Simulink.ConfigSet: supply Name followed by Param, Value pairs');
  endif
  for k = 1:2:numel (varargin)
    params.(varargin{k}) = varargin{k+1};
  endfor
  cs = struct ('Name', name, 'Type', 'ConfigSet', 'Params', params);
endfunction
