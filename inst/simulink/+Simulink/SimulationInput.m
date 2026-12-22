classdef SimulationInput
  % SIMULATIONINPUT  Simulink.SimulationInput-compatible simulation configuration object.
  properties
    ModelName = ''
    BlockParameters = struct ('BlockPath', {}, 'Name', {}, 'Value', {})
    ModelParameters = struct ('Name', {}, 'Value', {})
    Variables = struct ('Name', {}, 'Value', {}, 'Workspace', {})
    ExternalInput = []
    InitialState = []
    PreSimFcn = []
    PostSimFcn = []
    UserString = ''
    UserData = []
    VariantConfiguration = ''
  endproperties

  methods
    function obj = SimulationInput (model_name = '')
      if (nargin >= 1)
        if (! ischar (model_name))
          error ('ob_simulink:Usage', 'Simulink.SimulationInput: model name must be a string');
        endif
        obj.ModelName = model_name;
      endif
    endfunction

    function obj = setBlockParameter (obj, block_path, varargin)
      if (mod (numel (varargin), 2) != 0 || isempty (varargin))
        error ('ob_simulink:Usage', 'setBlockParameter: supply BlockPath followed by Name, Value pairs');
      endif
      for k = 1:2:numel (varargin)
        pname = varargin{k};
        pval = varargin{k+1};
        updated = false;
        for j = 1:numel (obj.BlockParameters)
          if (strcmp (obj.BlockParameters(j).BlockPath, block_path) && strcmp (obj.BlockParameters(j).Name, pname))
            obj.BlockParameters(j).Value = pval;
            updated = true;
            break;
          endif
        endfor
        if (! updated)
          obj.BlockParameters(end+1) = struct ('BlockPath', block_path, 'Name', pname, 'Value', pval);
        endif
      endfor
    endfunction

    function obj = setModelParameter (obj, varargin)
      if (mod (numel (varargin), 2) != 0 || isempty (varargin))
        error ('ob_simulink:Usage', 'setModelParameter: supply Name, Value pairs');
      endif
      for k = 1:2:numel (varargin)
        pname = varargin{k};
        pval = varargin{k+1};
        updated = false;
        for j = 1:numel (obj.ModelParameters)
          if (strcmp (obj.ModelParameters(j).Name, pname))
            obj.ModelParameters(j).Value = pval;
            updated = true;
            break;
          endif
        endfor
        if (! updated)
          obj.ModelParameters(end+1) = struct ('Name', pname, 'Value', pval);
        endif
      endfor
    endfunction

    function obj = setVariable (obj, name, value, varargin)
      ws = 'global-workspace';
      for k = 1:2:numel (varargin)
        if (k + 1 <= numel (varargin) && strcmpi (varargin{k}, 'Workspace'))
          ws = varargin{k+1};
        endif
      endfor
      updated = false;
      for j = 1:numel (obj.Variables)
        if (strcmp (obj.Variables(j).Name, name))
          obj.Variables(j).Value = value;
          obj.Variables(j).Workspace = ws;
          updated = true;
          break;
        endif
      endfor
      if (! updated)
        obj.Variables(end+1) = struct ('Name', name, 'Value', {value}, 'Workspace', ws);
      endif
    endfunction

    function obj = setExternalInput (obj, val)
      obj.ExternalInput = val;
    endfunction

    function obj = setInitialState (obj, val)
      obj.InitialState = val;
    endfunction

    function obj = setPreSimFcn (obj, fcn)
      obj.PreSimFcn = fcn;
    endfunction

    function obj = setPostSimFcn (obj, fcn)
      obj.PostSimFcn = fcn;
    endfunction

    function obj = setUserString (obj, str)
      obj.UserString = str;
    endfunction

    function obj = setUserData (obj, data)
      obj.UserData = data;
    endfunction

    function obj = setVariantConfiguration (obj, cfg)
      obj.VariantConfiguration = cfg;
    endfunction

    function cfg = getVariantConfiguration (obj)
      cfg = obj.VariantConfiguration;
    endfunction

    function obj = loadVariablesFromMATFile (obj, filename)
      if (! exist (filename, 'file'))
        error ('ob_simulink:NotFound', 'loadVariablesFromMATFile: file ''%s'' not found', filename);
      endif
      s = load (filename);
      f = fieldnames (s);
      for k = 1:numel (f)
        obj = obj.setVariable (f{k}, s.(f{k}));
      endfor
    endfunction

    function obj = removeProperty (obj, prop_name)
      switch prop_name
        case 'BlockParameters'
          obj.BlockParameters = struct ('BlockPath', {}, 'Name', {}, 'Value', {});
        case 'ModelParameters'
          obj.ModelParameters = struct ('Name', {}, 'Value', {});
        case 'Variables'
          obj.Variables = struct ('Name', {}, 'Value', {}, 'Workspace', {});
        case 'ExternalInput'
          obj.ExternalInput = [];
        case 'InitialState'
          obj.InitialState = [];
        case 'PreSimFcn'
          obj.PreSimFcn = [];
        case 'PostSimFcn'
          obj.PostSimFcn = [];
        case 'UserString'
          obj.UserString = '';
        case 'UserData'
          obj.UserData = [];
        otherwise
          error ('ob_simulink:InvalidParameter', 'removeProperty: unknown property ''%s''', prop_name);
      endswitch
    endfunction

    function applyToModel (obj)
      if (isempty (obj.ModelName))
        error ('ob_simulink:Usage', 'applyToModel: ModelName is empty');
      endif
      for k = 1:numel (obj.BlockParameters)
        bp = obj.BlockParameters(k);
        ob_simulink ('set_param', bp.BlockPath, bp.Name, bp.Value);
      endfor
      for k = 1:numel (obj.ModelParameters)
        mp = obj.ModelParameters(k);
        ob_simulink ('set_param', obj.ModelName, mp.Name, mp.Value);
      endfor
      for k = 1:numel (obj.Variables)
        assignin ('base', obj.Variables(k).Name, obj.Variables(k).Value);
      endfor
    endfunction

    function obj = validate (obj)
      if (isempty (obj.ModelName))
        error ('ob_simulink:Usage', 'validate: ModelName is empty');
      endif
      if (! ob_simulink ('bdIsLoaded', obj.ModelName))
        error ('ob_simulink:NotFound', 'validate: model ''%s'' is not loaded', obj.ModelName);
      endif
    endfunction

    function showContents (obj)
      printf ('Simulink.SimulationInput for model ''%s'':\n', obj.ModelName);
      printf ('  BlockParameters: %d\n', numel (obj.BlockParameters));
      printf ('  ModelParameters: %d\n', numel (obj.ModelParameters));
      printf ('  Variables:       %d\n', numel (obj.Variables));
    endfunction
  endmethods
endclassdef
