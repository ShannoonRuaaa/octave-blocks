classdef Simulation < handle
  % SIMULATION  Steppable Simulink Simulation controller object.
  properties
    ModelName = ''
    SimulationInput = []
    Status = 'inactive'
    Time = 0
    StopTime = 10
    StepSize = 0.1
    SimulationOutput = []
  endproperties

  methods
    function obj = Simulation (arg)
      if (isa (arg, 'Simulink.SimulationInput'))
        obj.SimulationInput = arg;
        obj.ModelName = arg.ModelName;
      elseif (ischar (arg))
        obj.ModelName = arg;
        obj.SimulationInput = Simulink.SimulationInput (arg);
      else
        error ('ob_simulink:Usage', 'Simulation: expected model name or Simulink.SimulationInput');
      endif
    endfunction

    function setBlockParameter (obj, block_path, varargin)
      obj.SimulationInput = obj.SimulationInput.setBlockParameter (block_path, varargin{:});
    endfunction

    function setModelParameter (obj, varargin)
      obj.SimulationInput = obj.SimulationInput.setModelParameter (varargin{:});
    endfunction

    function setVariable (obj, name, value, varargin)
      obj.SimulationInput = obj.SimulationInput.setVariable (name, value, varargin{:});
    endfunction

    function setExternalInput (obj, val)
      obj.SimulationInput = obj.SimulationInput.setExternalInput (val);
    endfunction

    function setInitialState (obj, val)
      obj.SimulationInput = obj.SimulationInput.setInitialState (val);
    endfunction

    function initialize (obj)
      obj.SimulationInput.validate ();
      obj.Time = str2double (ob_simulink ('get_param', obj.ModelName, 'StartTime'));
      obj.StopTime = str2double (ob_simulink ('get_param', obj.ModelName, 'StopTime'));
      fs = ob_simulink ('get_param', obj.ModelName, 'FixedStep');
      if (! strcmpi (fs, 'auto'))
        obj.StepSize = str2double (fs);
      else
        obj.StepSize = max (1e-3, (obj.StopTime - obj.Time) / 100);
      endif
      obj.Status = 'initialized';
    endfunction

    function start (obj)
      if (strcmp (obj.Status, 'inactive')), obj.initialize (); endif
      obj.Status = 'running';
      obj.SimulationOutput = sim (obj.SimulationInput);
      if (! isempty (obj.SimulationOutput.tout))
        obj.Time = obj.SimulationOutput.tout(end);
      endif
      obj.Status = 'stopped';
    endfunction

    function step (obj)
      if (strcmp (obj.Status, 'inactive')), obj.initialize (); endif
      next_t = min (obj.StopTime, obj.Time + obj.StepSize);
      si = obj.SimulationInput.setModelParameter ('StopTime', num2str (next_t));
      obj.SimulationOutput = sim (si);
      obj.Time = next_t;
      if (obj.Time >= obj.StopTime)
        obj.Status = 'stopped';
      else
        obj.Status = 'paused';
      endif
    endfunction

    function pause (obj)
      if (any (strcmp (obj.Status, {'running', 'initialized'})))
        obj.Status = 'paused';
      endif
    endfunction

    function resume (obj)
      if (strcmp (obj.Status, 'paused'))
        obj.start ();
      endif
    endfunction

    function stop (obj)
      obj.Status = 'stopped';
    endfunction

    function terminate (obj)
      obj.Status = 'inactive';
    endfunction
  endmethods
endclassdef
