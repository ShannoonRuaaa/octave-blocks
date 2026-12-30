function defineIntEnumType (className, varargin)
  % Simulink.defineIntEnumType  Register an integer enumeration type in memory.
  % Supports legacy positional syntax:
  %   Simulink.defineIntEnumType('MyEnum', {'A', 'B'}, [0 1], 'DefaultValue', 'A')
  % and R2026a+ "Members" syntax:
  %   Simulink.defineIntEnumType('MyEnum', 'Members', {{'A', 0}, {'B', 1}})
  if (nargin < 3 || mod (numel (varargin), 2) || ! isvarname (className))
    error ('octave_blocks:InvalidInput', 'Simulink.defineIntEnumType: insufficient arguments.');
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
    if (isfield (info, k) && ! any (strcmp (k, {'Names','Name','Values'})))
      info.(k) = varargin{i + 1};
    else
      error ('octave_blocks:InvalidInput', 'Unsupported enumeration option');
    end
  end
  if (isempty (info.DefaultValue) && ~isempty (info.Names))
    info.DefaultValue = info.Names{1};
  end
  if (isempty (info.Names) || numel (unique (info.Names)) != numel (info.Names) ...
      || ! all (cellfun (@isvarname, info.Names)) ...
      || ! any (strcmp (info.Names, info.DefaultValue)) ...
      || ! any (strcmp (info.StorageType, {'int8','uint8','int16','uint16','int32','uint32'})))
    error ('octave_blocks:InvalidInput', 'Invalid enumeration names, default or storage type');
  endif
  validateattributes (info.Values, {'numeric'}, {'vector','real','integer','finite', ...
      'numel', numel(info.Names), '>=', double(intmin(info.StorageType)), ...
      '<=', double(intmax(info.StorageType))});
  key = ['OB_ENUM_' char(className)];
  if (evalin ('base', sprintf ('exist (''%s'', ''var'')', key)))
    error ('octave_blocks:NameInUse', 'Enumeration variable already exists');
  endif
  assignin ('base', sprintf ('OB_ENUM_%s', char (className)), info);
endfunction
