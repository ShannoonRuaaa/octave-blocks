classdef VariantExpression < handle
  % Simulink.VariantExpression  Variant condition expression object.

  properties
    Expression = ''
  end

  methods
    function obj = VariantExpression (expr)
      if (nargin >= 1)
        obj.Expression = char (expr);
      end
    end

    function tf = eval (obj)
      if (isempty (obj.Expression))
        tf = false;
      else
        tf = logical (evalin ('base', obj.Expression));
      end
    end
  end
end
