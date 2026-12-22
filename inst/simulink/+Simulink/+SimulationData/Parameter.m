function p = Parameter (varargin)
  % PARAMETER  Create a Simulink.SimulationData.Parameter-compatible struct.
  p = struct ('Name', '', 'BlockPath', Simulink.SimulationData.BlockPath (), ...
              'ParameterName', '', 'Values', []);
  for k = 1:2:numel (varargin)
    if (k + 1 <= numel (varargin)), p.(varargin{k}) = varargin{k+1}; endif
  endfor
endfunction
