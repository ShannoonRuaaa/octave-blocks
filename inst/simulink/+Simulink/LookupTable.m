classdef LookupTable < handle
  % Simulink.LookupTable  N-D lookup table data object.

  properties
    Table = struct ('Value', [], 'DataType', 'auto', 'FieldName', 'Table')
    Breakpoints = {}
    BreakpointsSpecification = 'Explicit values'
    StructTypeInfo = struct ('Name', '')
    SupportTunableSize = false
    Description = ''
  end

  methods
    function obj = LookupTable (varargin)
      for i = 1:2:numel (varargin)
        name = varargin{i};
        if (isprop (obj, name))
          obj.(name) = varargin{i + 1};
        end
      end
    end

    function y = evaluate (obj, x)
      if (numel (obj.Breakpoints) == 1)
        bp = obj.Breakpoints{1};
        if (isobject (bp) || isstruct (bp))
          xv = bp.Value;
        else
          xv = bp;
        end
        y = interp1 (xv, obj.Table.Value, x, 'linear', 'extrap');
      else
        error ('octave_blocks:UnsupportedFeature', ...
               'Simulink.LookupTable.evaluate currently supports 1-D tables.');
      end
    end
  end
end
