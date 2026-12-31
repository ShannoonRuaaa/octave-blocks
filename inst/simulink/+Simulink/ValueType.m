classdef ValueType < handle
  % Simulink.ValueType  Value type specification object matching MATLAB R2026b.

  properties
    DataType = 'double'
    Dimensions = 1
    DimensionsMode = 'Fixed'
    Complexity = 'real'
    Min = []
    Max = []
    Unit = ''
    Description = ''
  end

  methods
    function obj = ValueType ()
      % Zero-argument constructor matching MathWorks Simulink.ValueType.
    end

    function c = copy (obj)
      c = Simulink.ValueType ();
      c.DataType = obj.DataType;
      c.Dimensions = obj.Dimensions;
      c.DimensionsMode = obj.DimensionsMode;
      c.Complexity = obj.Complexity;
      c.Min = obj.Min;
      c.Max = obj.Max;
      c.Unit = obj.Unit;
      c.Description = obj.Description;
    end
  end
end
