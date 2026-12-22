function sig = Signal (varargin)
  % SIGNAL  Create a Simulink.SimulationData.Signal-compatible struct.
  sig = struct ('Name', '', 'PropagatedName', '', ...
                'BlockPath', Simulink.SimulationData.BlockPath (), ...
                'PortType', 'outport', 'PortIndex', 1, 'Values', []);
  for k = 1:2:numel (varargin)
    if (k + 1 <= numel (varargin)), sig.(varargin{k}) = varargin{k+1}; endif
  endfor
endfunction
