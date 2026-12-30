classdef VariantControl < handle
  % Simulink.VariantControl  Variant control variable specification object.

  properties
    Value = []
    ActivationTime = 'update diagram'
    Condition = ''
  end

  methods
    function obj = VariantControl (varargin)
      for i = 1:2:numel (varargin)
        name = varargin{i};
        if (isprop (obj, name))
          obj.(name) = varargin{i + 1};
        end
      end
    end
  end
end
