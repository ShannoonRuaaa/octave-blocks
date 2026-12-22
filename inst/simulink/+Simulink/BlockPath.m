classdef BlockPath < handle
  % Simulink.BlockPath  Hierarchical block path object matching MATLAB R2026b.

  properties
    SubPath = ''
  end

  properties (Access = private)
    Paths = {}
  end

  methods
    function obj = BlockPath (paths, subpath)
      if (nargin >= 1 && ~isempty (paths))
        if (isobject (paths) && isa (paths, 'Simulink.BlockPath'))
          obj.Paths = paths.convertToCell ();
          obj.SubPath = paths.SubPath;
        elseif (ischar (paths) || isstring (paths))
          obj.Paths = {char(paths)};
        elseif (iscell (paths))
          obj.Paths = cellfun (@char, paths(:), 'UniformOutput', false);
        else
          error ('octave_blocks:InvalidInput', 'Simulink.BlockPath: paths must be char or cell array.');
        end
      end
      if (nargin >= 2 && ~isempty (subpath))
        obj.SubPath = char (subpath);
      end
    end

    function n = getLength (obj)
      n = numel (obj.Paths);
    end

    function blk = getBlock (obj, idx)
      if (idx < 1 || idx > numel (obj.Paths))
        error ('octave_blocks:IndexOutOfBounds', 'Simulink.BlockPath.getBlock: index out of bounds.');
      end
      blk = obj.Paths{idx};
    end

    function c = convertToCell (obj)
      c = obj.Paths(:);
    end
  end
end
