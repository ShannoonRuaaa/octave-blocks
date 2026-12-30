classdef AliasType < handle
  % Simulink.AliasType  Data type alias object for Simulink models.

  properties
    BaseType = 'double'
    Description = ''
    DataScope = 'Auto'
    HeaderFile = ''
  end

  methods
    function obj = AliasType (varargin)
      if (numel (varargin) == 1 && (ischar (varargin{1}) || isstring (varargin{1})))
        obj.BaseType = char (varargin{1});
      else
        for i = 1:2:numel (varargin)
          name = varargin{i};
          if (isprop (obj, name))
            obj.(name) = varargin{i + 1};
          end
        end
      end
    end

    function c = copy (obj)
      c = Simulink.AliasType ('BaseType', obj.BaseType, ...
                              'Description', obj.Description, ...
                              'DataScope', obj.DataScope, ...
                              'HeaderFile', obj.HeaderFile);
    end
  end
end
