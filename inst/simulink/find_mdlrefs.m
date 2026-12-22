function [mdls, blks] = find_mdlrefs (sys, varargin)
  % FIND_MDLREFS  Find referenced models in a block diagram.
  % Returns {sys} as the last element when no model references exist
  % (matching MATLAB R2026b ReturnTopModelAsLastElement=true default).
  if (ischar (sys) || isstring (sys))
    mname = char (sys);
  else
    mname = get_param (sys, 'Name');
  end
  return_top = true;
  for i = 1:2:numel (varargin)
    if (strcmpi (char (varargin{i}), 'ReturnTopModelAsLastElement'))
      return_top = logical (varargin{i + 1});
    end
  end
  blks = {};
  if (return_top)
    mdls = {mname};
  else
    mdls = cell (1, 0);
  end
endfunction
