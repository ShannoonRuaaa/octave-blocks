function elem = Variable (var_name, values, varargin)
  % VARIABLE  Design-study element varying a workspace variable across values.
  if (! iscell (values))
    values = num2cell (values);
  endif
  ws = 'global-workspace';
  for k = 1:2:numel (varargin)
    if (k + 1 <= numel (varargin) && strcmpi (varargin{k}, 'Workspace')), ws = varargin{k+1}; endif
  endfor
  elem = struct ('Kind', 'Variable', 'Name', var_name, 'Values', {values}, 'Workspace', ws);
endfunction
