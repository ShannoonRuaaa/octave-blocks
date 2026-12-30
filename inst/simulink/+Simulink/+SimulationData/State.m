function st = State (varargin)
  % STATE  Create a Simulink.SimulationData.State-compatible struct.
  st = struct ('Name', '', 'BlockPath', Simulink.SimulationData.BlockPath (), ...
               'Label', 'CSTATE', 'Values', []);
  for k = 1:2:numel (varargin)
    if (k + 1 <= numel (varargin)), st.(varargin{k}) = varargin{k+1}; endif
  endfor
endfunction
