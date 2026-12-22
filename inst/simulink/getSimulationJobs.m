function jobs = getSimulationJobs ()
  % GETSIMULATIONJOBS  Return all batchsim jobs recorded in this session.
  reg = '__octave_blocks_sim_jobs__';
  if (isappdata (0, reg))
    jobs = getappdata (0, reg);
  else
    jobs = struct ('ID', {}, 'State', {}, 'Outputs', {}, 'NumSimulations', {}, 'fetchOutputs', {});
  endif
endfunction
