function info = buildRapidAcceleratorTarget (sys, varargin)
  % BUILDRAPIDACCELERATORTARGET  Pre-compile the C99 accelerated simulation target for a model.
  info = ob_simulink ('buildRapidAcceleratorTarget', sys, varargin{:});
endfunction
