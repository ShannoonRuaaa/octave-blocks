classdef ModelOperatingPoint
  % MODELOPERATINGPOINT  Simulink.op.ModelOperatingPoint-compatible operating point snapshot.
  properties
    ModelName = ''
    SnapshotTime = 0
    LoggedStates = {}
  endproperties

  methods
    function obj = ModelOperatingPoint (model_name = '', t_snap = 0)
      obj.ModelName = model_name;
      obj.SnapshotTime = t_snap;
      if (! isempty (model_name) && ob_simulink ('bdIsLoaded', model_name))
        xinit = Simulink.BlockDiagram.getInitialState (model_name);
        for k = 1:numel (xinit.signals)
          s = xinit.signals(k);
          obj.LoggedStates{end+1} = Simulink.op.ModelBlockOperatingPoint ( ...
            s.blockName, s.values, s.stateName, s.label);
        endfor
      endif
    endfunction

    function paths = getBlockPaths (obj)
      n = numel (obj.LoggedStates);
      paths = cell (n, 1);
      for k = 1:n
        paths{k} = obj.LoggedStates{k}.BlockPath;
      endfor
    endfunction

    function entry = get (obj, block_path)
      for k = 1:numel (obj.LoggedStates)
        if (strcmp (obj.LoggedStates{k}.BlockPath, block_path))
          entry = obj.LoggedStates{k};
          return;
        endif
      endfor
      error ('ob_simulink:NotFound', 'ModelOperatingPoint.get: block ''%s'' not found', block_path);
    endfunction

    function obj = set (obj, block_path, vals)
      for k = 1:numel (obj.LoggedStates)
        if (strcmp (obj.LoggedStates{k}.BlockPath, block_path))
          obj.LoggedStates{k}.Values = vals;
          return;
        endif
      endfor
      obj.LoggedStates{end+1} = Simulink.op.ModelBlockOperatingPoint (block_path, vals);
    endfunction
  endmethods
endclassdef
