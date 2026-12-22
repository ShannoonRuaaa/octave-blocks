classdef Signal < handle
  % SIGNAL  Simulink.sdi.Signal-compatible handle object with tolerances and summary statistics.
  properties
    ID = 0
    RunID = 0
    Name = ''
    BlockPath = ''
    PortIndex = 1
    Values = struct ('Time', [], 'Data', [])
    DataType = 'double'
    Units = ''
    AbsTol = 0
    RelTol = 0
    TimeTol = 0
  endproperties

  methods
    function obj = Signal (s)
      if (nargin >= 1 && isstruct (s))
        obj.ID = s.ID;
        obj.RunID = s.RunID;
        obj.Name = s.Name;
        obj.BlockPath = s.BlockPath;
        obj.PortIndex = s.PortIndex;
        obj.Values = s.Values;
        obj.DataType = s.DataType;
        obj.Units = s.Units;
        if (isfield (s, 'AbsTol')), obj.AbsTol = s.AbsTol; endif
        if (isfield (s, 'RelTol')), obj.RelTol = s.RelTol; endif
        if (isfield (s, 'TimeTol')), obj.TimeTol = s.TimeTol; endif
      endif
    endfunction

    function set.AbsTol (obj, val)
      obj.AbsTol = val;
      if (obj.ID > 0), Simulink.sdi.sdi_store ('set_signal_prop', obj.ID, 'AbsTol', val); endif
    endfunction

    function set.RelTol (obj, val)
      obj.RelTol = val;
      if (obj.ID > 0), Simulink.sdi.sdi_store ('set_signal_prop', obj.ID, 'RelTol', val); endif
    endfunction

    function set.TimeTol (obj, val)
      obj.TimeTol = val;
      if (obj.ID > 0), Simulink.sdi.sdi_store ('set_signal_prop', obj.ID, 'TimeTol', val); endif
    endfunction

    function v = min (obj)
      v = min (obj.Values.Data(:));
    endfunction

    function v = max (obj)
      v = max (obj.Values.Data(:));
    endfunction

    function v = mean (obj)
      v = mean (obj.Values.Data(:));
    endfunction

    function v = median (obj)
      v = median (obj.Values.Data(:));
    endfunction

    function v = std (obj)
      v = std (obj.Values.Data(:));
    endfunction

    function v = rms (obj)
      d = obj.Values.Data(:);
      v = sqrt (mean (d .^ 2));
    endfunction

    function [lo, hi] = bounds (obj)
      d = obj.Values.Data(:);
      lo = min (d);
      hi = max (d);
    endfunction

    function ds = export (obj)
      ds = Simulink.SimulationData.Dataset ();
      ds = ds.addElement (Simulink.SimulationData.Signal ('Name', obj.Name, ...
            'BlockPath', Simulink.SimulationData.BlockPath (obj.BlockPath), ...
            'PortIndex', obj.PortIndex, 'Values', obj.Values));
    endfunction
  endmethods
endclassdef
