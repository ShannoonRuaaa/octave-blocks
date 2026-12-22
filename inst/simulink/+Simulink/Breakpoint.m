classdef Breakpoint < handle
  % Simulink.Breakpoint  Breakpoint data object for lookup tables.

  properties
    Value = []
    DataType = 'auto'
    Description = ''
    FieldName = 'Breakpoint'
    DocUnits = ''
  end

  methods
    function obj = Breakpoint (varargin)
      for i = 1:2:numel (varargin)
        name = varargin{i};
        if (isprop (obj, name))
          obj.(name) = varargin{i + 1};
        end
      end
    end
  end
end
