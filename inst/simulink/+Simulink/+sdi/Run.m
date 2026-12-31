classdef Run
  % RUN  Simulink.sdi.Run-compatible simulation run container.
  properties
    ID = 0
    Name = ''
    DateCreated = ''
    SignalIDs = []
  endproperties

  methods
    function obj = Run (entry)
      if (nargin >= 1 && isstruct (entry))
        obj.ID = entry.ID;
        obj.Name = entry.Name;
        obj.DateCreated = entry.DateCreated;
        obj.SignalIDs = entry.SignalIDs;
      endif
    endfunction

    function n = SignalCount (obj)
      n = numel (obj.SignalIDs);
    endfunction

    function ids = getAllSignalIDs (obj)
      ids = obj.SignalIDs(:)';
    endfunction

    function sid = getSignalIDByIndex (obj, idx)
      sid = obj.SignalIDs(idx);
    endfunction

    function sig = getSignalByIndex (obj, idx)
      sig = Simulink.sdi.getSignal (obj.SignalIDs(idx));
    endfunction

    function ids = getSignalIDsByName (obj, name)
      ids = [];
      for k = 1:numel (obj.SignalIDs)
        s = Simulink.sdi.getSignal (obj.SignalIDs(k));
        if (strcmp (s.Name, name))
          ids(end+1) = s.ID;
        endif
      endfor
    endfunction

    function sigs = getSignalsByName (obj, name)
      ids = obj.getSignalIDsByName (name);
      sigs = cell (1, numel (ids));
      for k = 1:numel (ids)
        sigs{k} = Simulink.sdi.getSignal (ids(k));
      endfor
      if (numel (sigs) == 1), sigs = sigs{1}; endif
    endfunction

    function ds = export (obj)
      ds = Simulink.sdi.exportRun (obj.ID);
    endfunction
  endmethods

  methods (Static)
    function run_obj = create (name = '')
      rid = Simulink.sdi.createRun (name);
      run_obj = Simulink.sdi.getRun (rid);
    endfunction

    function run_obj = getLatest ()
      ids = Simulink.sdi.getAllRunIDs ();
      if (isempty (ids))
        run_obj = [];
      else
        run_obj = Simulink.sdi.getRun (ids(end));
      endif
    endfunction
  endmethods
endclassdef
