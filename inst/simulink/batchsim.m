function job = batchsim (sim_in, varargin)
  % BATCHSIM  Execute simulations and return a Simulink.Simulation.Job-compatible struct.
  outs = ob_simulink ('parsim', sim_in, varargin{:});
  reg = '__octave_blocks_sim_jobs__';
  if (isappdata (0, reg))
    jobs = getappdata (0, reg);
  else
    jobs = struct ('ID', {}, 'State', {}, 'Outputs', {}, 'NumSimulations', {}, 'fetchOutputs', {});
  endif
  id = numel (jobs) + 1;
  job = struct ('ID', id, 'State', 'finished', 'Outputs', outs, ...
                'NumSimulations', numel (sim_in), ...
                'fetchOutputs', @() outs);
  jobs(id) = job;
  setappdata (0, reg, jobs);
endfunction
