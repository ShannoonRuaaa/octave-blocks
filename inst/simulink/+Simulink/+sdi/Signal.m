classdef Signal
  % SIGNAL  Simulink.sdi.Signal-compatible signal object with summary statistics.
  properties
    ID = 0
    RunID = 0
    Name = ''
    BlockPath = ''
    PortIndex = 1
    Values = struct ('Time', [], 'Data', [])
    DataType = 'double'
    Units = ''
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
      endif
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
