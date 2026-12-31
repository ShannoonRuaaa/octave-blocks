classdef ConfigSetRef < handle
  % Simulink.ConfigSetRef  Reference to an external Simulink.ConfigSet object.

  properties
    Name = 'Reference'
    SourceName = ''
    Description = ''
  end

  methods
    function obj = ConfigSetRef ()
      % Zero-argument constructor matching MathWorks Simulink.ConfigSetRef.
    end

    function refresh (obj)
      % Refresh cached link against SourceName in base workspace.
      if (! isempty (obj.SourceName) && ! isvarname (obj.SourceName))
        error ('octave_blocks:InvalidInput', 'Expected a configuration variable name');
      end
      if (~isempty (obj.SourceName) && evalin ('base', sprintf ('exist(''%s'', ''var'')', obj.SourceName)) ~= 1)
        warning ('octave_blocks:ConfigSetRefMissingSource', ...
                 'ConfigSetRef source ''%s'' not found in base workspace.', obj.SourceName);
      end
    end

    function c = copy (obj)
      c = Simulink.ConfigSetRef ();
      c.Name = obj.Name;
      c.SourceName = obj.SourceName;
      c.Description = obj.Description;
    end
  end
end
