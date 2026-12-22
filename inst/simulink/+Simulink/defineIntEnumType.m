function defineIntEnumType (className, varargin)
  % Simulink.defineIntEnumType  Register an integer enumeration type in memory.
  % Supports legacy positional syntax:
  %   Simulink.defineIntEnumType('MyEnum', {'A', 'B'}, [0 1], 'DefaultValue', 'A')
  % and R2026a+ "Members" syntax:
  %   Simulink.defineIntEnumType('MyEnum', 'Members', {{'A', 0}, {'B', 1}})
  if (nargin < 2)
    error ('octave_blocks:InvalidInput', 'Simulink.defineIntEnumType: insufficient arguments.');
  end
  persistent reg;
  if (isempty (reg))
    reg = struct ();
  end
  info = struct ('Name', char (className), 'Names', {{}}, 'Values', [], ...
                 'DefaultValue', '', 'StorageType', 'int32', ...
                 'DataScope', 'Auto', 'Description', '', 'HeaderFile', '', ...
                 'AddClassNameToEnumNames', false);
  if (ischar (varargin{1}) || isstring (varargin{1})) && strcmpi (char (varargin{1}), 'Members')
    members = varargin{2};
    nv_start = 3;
    names = cell (1, numel (members));
    vals = zeros (1, numel (members));
    for i = 1:numel (members)
      names{i} = char (members{i}{1});
      vals(i) = double (members{i}{2});
    end
    info.Names = names;
    info.Values = vals;
  else
    info.Names = cellfun (@char, varargin{1}, 'UniformOutput', false);
    info.Values = double (varargin{2});
    nv_start = 3;
  end
  for i = nv_start:2:numel (varargin)
    k = char (varargin{i});
    if (isfield (info, k))
      info.(k) = varargin{i + 1};
    end
  end
  if (isempty (info.DefaultValue) && ~isempty (info.Names))
    info.DefaultValue = info.Names{1};
  end
  reg.(char (className)) = info;
  assignin ('base', sprintf ('OB_ENUM_%s', char (className)), info);
endfunction
