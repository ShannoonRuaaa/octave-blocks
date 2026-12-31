function outs = parsim (sim_in, varargin)
  % PARSIM  Run multiple simulations specified by an array of Simulink.SimulationInput objects.
  outs = ob_simulink ('parsim', sim_in, varargin{:});
endfunction
