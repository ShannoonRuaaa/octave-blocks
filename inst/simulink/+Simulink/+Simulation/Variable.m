function v = Variable (name = '', value = [], varargin)
  % VARIABLE  Create a Simulink.Simulation.Variable struct.
  ws = 'global-workspace';
  for k = 1:2:numel (varargin)
    if (k + 1 <= numel (varargin) && strcmpi (varargin{k}, 'Workspace'))
      ws = varargin{k+1};
    endif
  endfor
  v = struct ('Name', name, 'Value', value, 'Workspace', ws);
endfunction
