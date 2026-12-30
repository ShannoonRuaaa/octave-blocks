function obj = Simulation (model)
  % SIMULATION  Step through a model or Simulink.SimulationInput.
  %   obj = Simulation ('plant');
  %   obj.initialize ();
  %   obj.step ();
  % Each step simulates from the start to the requested time.
  obj = Simulink.Simulation.Controller (model);
endfunction
