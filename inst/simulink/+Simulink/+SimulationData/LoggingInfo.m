function info = LoggingInfo (varargin)
  % LOGGINGINFO  Create a Simulink.SimulationData.LoggingInfo-compatible struct.
  info = struct ('DataLogging', true, 'NameMode', false, 'LoggingName', '', ...
                 'DecimateData', false, 'Decimation', 2, 'LimitDataPoints', false, ...
                 'MaxPoints', 5000);
  for k = 1:2:numel (varargin)
    if (k + 1 <= numel (varargin)), info.(varargin{k}) = varargin{k+1}; endif
  endfor
endfunction
