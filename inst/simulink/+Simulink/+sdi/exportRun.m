function ds = exportRun (run_id)
  % EXPORTRUN  Export an SDI run as a Simulink.SimulationData.Dataset.
  r = Simulink.sdi.getRun (run_id);
  ds = Simulink.SimulationData.Dataset ();
  ds.Name = r.Name;
  sids = r.getAllSignalIDs ();
  for k = 1:numel (sids)
    s = Simulink.sdi.getSignal (sids(k));
    elem = Simulink.SimulationData.Signal ('Name', s.Name, ...
             'BlockPath', Simulink.SimulationData.BlockPath (s.BlockPath), ...
             'PortIndex', s.PortIndex, 'Values', s.Values);
    ds = ds.addElement (elem);
  endfor
endfunction
