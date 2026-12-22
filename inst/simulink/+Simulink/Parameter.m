function p = Parameter (val = [], varargin)
  % PARAMETER  Create a Simulink.Parameter-compatible struct.
  p = struct ('Value', val, 'DataType', 'auto', 'Dimensions', size (val), ...
              'Complexity', 'real', 'Min', [], 'Max', [], 'Unit', '', ...
              'Description', '', 'CoderInfo', struct ('StorageClass', 'Auto'));
  if (mod (numel (varargin), 2) != 0)
    error ('ob_simulink:Usage', 'Simulink.Parameter: supply optional Value followed by Name, Value pairs');
  endif
  for k = 1:2:numel (varargin)
    if (! isfield (p, varargin{k}))
      error ('ob_simulink:UnknownParameter', 'Simulink.Parameter: unknown property ''%s''', varargin{k});
    endif
    p.(varargin{k}) = varargin{k+1};
  endfor
endfunction
