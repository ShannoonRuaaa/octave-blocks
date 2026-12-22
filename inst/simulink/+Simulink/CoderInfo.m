classdef CoderInfo < handle
  % Simulink.CoderInfo  Code generation storage metadata for parameters/signals.

  properties
    StorageClass = 'Auto'
    Alias = ''
    CustomStorageClass = 'Default'
    Identifier = ''
  end

  methods
    function obj = CoderInfo (varargin)
      for i = 1:2:numel (varargin)
        name = varargin{i};
        if (isprop (obj, name))
          obj.(name) = varargin{i + 1};
        end
      end
    end

    function c = copy (obj)
      c = Simulink.CoderInfo ('StorageClass', obj.StorageClass, ...
                              'Alias', obj.Alias, ...
                              'CustomStorageClass', obj.CustomStorageClass, ...
                              'Identifier', obj.Identifier);
    end
  end
end
