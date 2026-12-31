classdef BlockPath
  % BLOCKPATH  Simulink.SimulationData.BlockPath-compatible path container.
  properties
    Path = {}
    SubPath = ''
  endproperties

  methods
    function obj = BlockPath (path_arg = {}, sub_path = '')
      if (ischar (path_arg))
        obj.Path = {path_arg};
      elseif (iscell (path_arg))
        obj.Path = path_arg(:);
      elseif (isa (path_arg, 'Simulink.SimulationData.BlockPath'))
        obj.Path = path_arg.Path;
        obj.SubPath = path_arg.SubPath;
      endif
      if (nargin >= 2)
        obj.SubPath = sub_path;
      endif
    endfunction

    function n = getLength (obj)
      n = numel (obj.Path);
    endfunction

    function b = getBlock (obj, idx)
      b = obj.Path{idx};
    endfunction

    function c = convertToCell (obj)
      c = obj.Path;
    endfunction

    function validate (obj)
      for k = 1:numel (obj.Path)
        if (ob_simulink ('getSimulinkBlockHandle', obj.Path{k}) < 0)
          error ('ob_simulink:NotFound', 'BlockPath.validate: block ''%s'' not found', obj.Path{k});
        endif
      endfor
    endfunction
  endmethods
endclassdef
