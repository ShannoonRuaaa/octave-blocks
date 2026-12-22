classdef Signal
  % SIGNAL  Simulink.Signal-compatible signal specification object.
  properties
    DataType = 'auto'
    Dimensions = -1
    DimensionsMode = 'auto'
    Complexity = 'auto'
    SampleTime = -1
    InitialValue = ''
    Min = []
    Max = []
    DocUnits = ''
    Unit = ''
    Description = ''
    CoderInfo = struct ('StorageClass', 'Auto', 'Alias', '', 'Alignment', -1)
  endproperties

  methods
    function obj = Signal (varargin)
      for k = 1:2:numel (varargin)
        if (k + 1 <= numel (varargin) && isprop (obj, varargin{k}))
          obj.(varargin{k}) = varargin{k+1};
        endif
      endfor
    endfunction
  endmethods
endclassdef
