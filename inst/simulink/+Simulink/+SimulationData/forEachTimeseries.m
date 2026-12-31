function out = forEachTimeseries (fcn, data)
  % FOREACHTIMESERIES  Apply a function handle to each timeseries-like leaf in a struct/Dataset.
  if (isa (data, 'Simulink.SimulationData.Dataset'))
    out = Simulink.SimulationData.Dataset ();
    out.Name = data.Name;
    for k = 1:data.numElements ()
      e = data.getElement (k);
      if (isstruct (e) && isfield (e, 'Values'))
        e.Values = Simulink.SimulationData.forEachTimeseries (fcn, e.Values);
      else
        e = Simulink.SimulationData.forEachTimeseries (fcn, e);
      endif
      out = out.addElement (e);
    endfor
  elseif (isstruct (data) && isfield (data, 'Time') && isfield (data, 'Data'))
    out = fcn (data);
  elseif (isstruct (data))
    out = data;
    f = fieldnames (data);
    for k = 1:numel (f)
      out.(f{k}) = Simulink.SimulationData.forEachTimeseries (fcn, data.(f{k}));
    endfor
  else
    out = fcn (data);
  endif
endfunction
