classdef Breakpoint < handle
  % Simulink.Breakpoint  Shared breakpoint data object matching MATLAB R2026b.
  % Zero-argument constructor; access data via bp.Breakpoints.Value.

  properties
    Breakpoints = struct ('Value', [], 'DataType', 'auto', 'Description', '', ...
                          'Dimensions', [0 0], 'FieldName', 'BP', ...
                          'Max', [], 'Min', [], 'TunableSizeName', 'N', 'Unit', '')
    CoderInfo = struct ('StorageClass', 'Auto')
    StructTypeInfo = struct ('Name', '')
    SupportTunableSize = false
  end

  methods
    function obj = Breakpoint ()
      % Zero-argument constructor matching MathWorks Simulink.Breakpoint.
    end
  end
end
