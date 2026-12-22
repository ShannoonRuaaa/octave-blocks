classdef ModelBlockOperatingPoint
  % MODELBLOCKOPERATINGPOINT  State entry inside a Simulink.op.ModelOperatingPoint.
  properties
    BlockPath = ''
    StateName = ''
    Label = 'CSTATE'
    Values = []
  endproperties

  methods
    function obj = ModelBlockOperatingPoint (bpath = '', vals = [], state_name = '', lbl = 'CSTATE')
      obj.BlockPath = bpath;
      obj.Values = vals;
      obj.StateName = state_name;
      obj.Label = lbl;
    endfunction
  endmethods
endclassdef
