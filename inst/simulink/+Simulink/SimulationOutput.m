function out = SimulationOutput (data = struct (), metadata = struct ())
  % SIMULATIONOUTPUT  Create a Simulink.SimulationOutput-compatible struct.
  if (! isstruct (data))
    error ('ob_simulink:Usage', 'Simulink.SimulationOutput: data must be a struct');
  endif
  out = data;
  if (! isfield (out, 'ErrorMessage')), out.ErrorMessage = ''; endif
  if (! isfield (out, 'SimulationMetadata')), out.SimulationMetadata = metadata; endif
  if (! isfield (out, 'who'))
    f = setdiff (fieldnames (out), {'ErrorMessage', 'SimulationMetadata', 'who', 'result', 'get', 'find', 'set'});
    out.who = sort (f(:)');
  endif
endfunction
