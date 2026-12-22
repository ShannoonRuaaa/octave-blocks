function info = slbuild (sys, varargin)
  % SLBUILD  Pre-compile the C99 accelerated simulation target for a model.
  info = ob_simulink ('slbuild', sys, varargin{:});
endfunction
