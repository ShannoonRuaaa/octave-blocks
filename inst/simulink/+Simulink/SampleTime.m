classdef SampleTime
  % Simulink.SampleTime  Sample time descriptor matching MATLAB R2026b.

  properties
    Value = [0 0]
    Description = 'Continuous'
    ColorRGBValue = [0 0 0]
    Annotation = 'Cont'
    OwnerBlock = []
    ComponentSampleTimes = {}
  end

  methods
    function obj = SampleTime (varargin)
      for i = 1:2:numel (varargin)
        name = varargin{i};
        if (isprop (obj, name))
          obj.(name) = varargin{i + 1};
        end
      end
    end
  end
end
