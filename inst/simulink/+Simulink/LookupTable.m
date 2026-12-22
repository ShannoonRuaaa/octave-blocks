classdef LookupTable < handle
  % Simulink.LookupTable  N-D lookup table data object matching MATLAB R2026b.
  % Zero-argument constructor; set lt.Table.Value and lt.Breakpoints.

  properties
    Table = struct ('Value', [], 'DataType', 'auto', 'Description', '', ...
                    'Dimensions', [0 0], 'FieldName', 'Table', ...
                    'Max', [], 'Min', [], 'Unit', '')
    Breakpoints = {}
    BreakpointsSpecification = 'Explicit values'
    CoderInfo = struct ('StorageClass', 'Auto')
    StructTypeInfo = struct ('Name', '')
    SupportTunableSize = false
  end

  methods
    function obj = LookupTable ()
      % Zero-argument constructor matching MathWorks Simulink.LookupTable.
    end

    function y = evaluate (obj, x)
      if (numel (obj.Breakpoints) == 1)
        bp = obj.Breakpoints{1};
        if (ischar (bp) || isstring (bp))
          if (! isvarname (bp) || ! evalin ('caller', sprintf ('exist (''%s'', ''var'')', bp)))
            error ('octave_blocks:InvalidInput', 'Expected the name of a breakpoint variable');
          endif
          bp_obj = evalin ('caller', char (bp));
          xv = bp_obj.Breakpoints.Value;
        elseif (isobject (bp) && isprop (bp, 'Breakpoints'))
          xv = bp.Breakpoints.Value;
        elseif (isobject (bp) || isstruct (bp))
          xv = bp.Value;
        else
          xv = bp;
        end
        validateattributes (xv, {'numeric'}, {'vector', 'real', 'finite', 'increasing'});
        if (numel (xv) < 2 || ! isvector (obj.Table.Value) || numel (obj.Table.Value) != numel (xv))
          error ('octave_blocks:InvalidInput', 'Expected one table value per breakpoint and at least two points');
        endif
        y = interp1 (xv, obj.Table.Value, x, 'linear', 'extrap');
      else
        error ('octave_blocks:UnsupportedFeature', ...
               'Simulink.LookupTable.evaluate currently supports 1-D tables.');
      end
    end
  end
end
