function opts = FindOptions (varargin)
  % FINDOPTIONS  Create a Simulink.FindOptions struct for Simulink.findBlocks.
  opts = struct ('SearchDepth', -1, 'RegExp', false, 'CaseSensitive', true, ...
                 'FollowLinks', false, 'LookUnderMasks', 'graphical', 'Variants', 'ActiveVariants');
  if (mod (numel (varargin), 2) != 0)
    error ('ob_simulink:Usage', 'Simulink.FindOptions: supply Name, Value pairs');
  endif
  for k = 1:2:numel (varargin)
    if (! isfield (opts, varargin{k}))
      error ('ob_simulink:UnknownParameter', 'Simulink.FindOptions: unknown option ''%s''', varargin{k});
    endif
    opts.(varargin{k}) = varargin{k+1};
  endfor
endfunction
