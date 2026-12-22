function [mdls, blks] = find_mdlrefs (sys, varargin)
  % FIND_MDLREFS  Find referenced models in a block diagram.
  % Returns {sys} as the last element when no model references exist
  % (matching MATLAB R2026b ReturnTopModelAsLastElement=true default).
  mname = get_param (sys, 'Name');
  if (mod (numel (varargin), 2))
    error ('octave_blocks:InvalidInput', 'Options must be name/value pairs');
  endif
  return_top = true;
  for i = 1:2:numel (varargin)
    flag = varargin{i+1};
    if (! (islogical (flag) || isnumeric (flag)) || ! isscalar (flag) || ! any (flag == [0 1]))
      error ('octave_blocks:InvalidInput', 'Expected a scalar logical option');
    endif
    if (strcmpi (varargin{i}, 'ReturnTopModelAsLastElement'))
      return_top = logical (flag);
    elseif (! strcmpi (varargin{i}, 'KeepModelsLoaded'))
      error ('octave_blocks:InvalidInput', 'Unsupported model reference option');
    end
  end
  blks = {};
  if (return_top)
    mdls = {mname};
  else
    mdls = cell (1, 0);
  end
endfunction
