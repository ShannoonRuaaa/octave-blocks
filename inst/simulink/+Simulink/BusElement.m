classdef BusElement
  % BUSELEMENT  Simulink.BusElement-compatible bus field descriptor.
  properties
    Name = 'a'
    Complexity = 'real'
    Dimensions = 1
    DataType = 'double'
    Min = []
    Max = []
    DimensionsMode = 'Fixed'
    SamplingMode = 'Sample based'
    SampleTime = -1
    DocUnits = ''
    Unit = ''
    Description = ''
  endproperties

  methods
    function obj = BusElement (varargin)
      for k = 1:2:numel (varargin)
        if (k + 1 <= numel (varargin) && isprop (obj, varargin{k}))
          obj.(varargin{k}) = varargin{k+1};
        endif
      endfor
    endfunction
  endmethods
endclassdef
