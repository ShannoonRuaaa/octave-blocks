classdef ModelWorkspace < handle
  % Simulink.ModelWorkspace  In-memory per-model workspace container.

  properties
    DataSource = 'Model File'
    FileName = ''
  end

  properties (Access = private)
    Vars
  end

  methods
    function obj = ModelWorkspace (varargin)
      obj.Vars = struct ();
      for i = 1:2:numel (varargin)
        name = varargin{i};
        if (any (strcmp (name, {'DataSource', 'FileName'})))
          obj.(name) = varargin{i + 1};
        else
          error ('octave_blocks:InvalidInput', 'Unsupported workspace property');
        end
      end
    end

    function assignin (obj, name, val)
      if (! isvarname (name))
        error ('octave_blocks:InvalidInput', 'Expected a valid variable name');
      end
      obj.Vars.(name) = val;
    end

    function val = getVariable (obj, name)
      if (~isfield (obj.Vars, name))
        error ('octave_blocks:UndefinedVariable', ...
               'Variable ''%s'' not found in ModelWorkspace.', name);
      end
      val = obj.Vars.(name);
    end

    function tf = hasVariable (obj, name)
      tf = isfield (obj.Vars, name);
    end

    function val = evalin (obj, expr)
      names = fieldnames (obj.Vars);
      values = struct2cell (obj.Vars);
      evaluate = str2func (['@(' strjoin(names, ',') ') ' expr]);
      val = evaluate (values{:});
    end

    function clear (obj, varargin)
      if (isempty (varargin))
        obj.Vars = struct ();
      else
        for i = 1:numel (varargin)
          if (isfield (obj.Vars, varargin{i}))
            obj.Vars = rmfield (obj.Vars, varargin{i});
          end
        end
      end
    end

    function info = whos (obj)
      names = fieldnames (obj.Vars);
      info = repmat (struct ('name', '', 'size', [0 0], 'class', ''), numel (names), 1);
      for i = 1:numel (names)
        v = obj.Vars.(names{i});
        info(i).name = names{i};
        info(i).size = size (v);
        info(i).class = class (v);
      end
    end
  end
end
