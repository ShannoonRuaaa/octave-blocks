classdef NumericType < handle
  % Simulink.NumericType  Numeric / fixed-point data type specification object.

  properties
    DataTypeMode = 'Fixed-point: binary point scaling'
    Signedness = 'Signed'
    WordLength = 16
    FractionLength = 15
    Slope = 2^-15
    Bias = 0
    Description = ''
    DataScope = 'Auto'
    HeaderFile = ''
    IsAlias = false
  end

  methods
    function obj = NumericType (varargin)
      for i = 1:2:numel (varargin)
        name = varargin{i};
        if (isprop (obj, name))
          obj.(name) = varargin{i + 1};
        end
      end
    end

    function tf = isfixed (obj)
      tf = strncmpi (obj.DataTypeMode, 'Fixed-point', 11);
    end

    function tf = isfloat (obj)
      tf = strcmpi (obj.DataTypeMode, 'Double') || strcmpi (obj.DataTypeMode, 'Single');
    end

    function tf = isscaleddouble (obj)
      tf = strncmpi (obj.DataTypeMode, 'Scaled double', 13);
    end

    function s = tostring (obj)
      if (strcmpi (obj.DataTypeMode, 'Double'))
        s = 'double';
      elseif (strcmpi (obj.DataTypeMode, 'Single'))
        s = 'single';
      elseif (strcmpi (obj.DataTypeMode, 'Boolean'))
        s = 'boolean';
      elseif (obj.isfixed ())
        if (strcmpi (obj.Signedness, 'Unsigned'))
          pfx = 'ufix';
        else
          pfx = 'sfix';
        end
        if (obj.Bias ~= 0)
          s = sprintf ('%s%d_En%d', pfx, obj.WordLength, obj.FractionLength);
        else
          s = sprintf ('fixdt(%d,%d,%d)', strcmpi (obj.Signedness, 'Signed'), ...
                       obj.WordLength, obj.FractionLength);
        end
      else
        s = obj.DataTypeMode;
      end
    end
  end
end
