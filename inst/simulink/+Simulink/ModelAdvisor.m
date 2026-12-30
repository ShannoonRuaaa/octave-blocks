classdef ModelAdvisor < handle
  % Simulink.ModelAdvisor  Headless static model check runner.

  properties
    System = ''
    CheckResults = {}
  end

  methods
    function obj = ModelAdvisor (sys)
      if (nargin >= 1)
        obj.System = char (sys);
      end
    end

    function res = run (obj)
      loops = Simulink.BlockDiagram.getAlgebraicLoops (obj.System);
      blks = find_system (obj.System, 'Type', 'block');
      r1 = struct ('CheckID', 'ob.check.algebraic_loops', ...
                   'Passed', isempty (loops), ...
                   'Detail', sprintf ('%d algebraic loop(s) found', numel (loops)));
      r2 = struct ('CheckID', 'ob.check.nonempty_model', ...
                   'Passed', ~isempty (blks), ...
                   'Detail', sprintf ('%d block(s) present', numel (blks)));
      obj.CheckResults = {r1, r2};
      res = obj.CheckResults;
    end
  end

  methods (Static)
    function obj = getModelAdvisor (sys)
      obj = Simulink.ModelAdvisor (sys);
    end
  end
end
