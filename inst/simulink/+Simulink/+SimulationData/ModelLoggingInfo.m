classdef ModelLoggingInfo
  % MODELLOGGINGINFO  Simulink.SimulationData.ModelLoggingInfo-compatible container.
  properties
    Model = ''
    OverrideMode = false
    Signals = []
  endproperties

  methods
    function obj = ModelLoggingInfo (model_name = '')
      obj.Model = model_name;
    endfunction

    function idx = findSignal (obj, block_path, port_idx = 1)
      idx = [];
      for k = 1:numel (obj.Signals)
        bp = obj.Signals(k).BlockPath;
        bstr = '';
        if (isa (bp, 'Simulink.SimulationData.BlockPath') && bp.getLength () > 0)
          bstr = bp.getBlock (1);
        elseif (ischar (bp))
          bstr = bp;
        endif
        if (strcmp (bstr, block_path) && obj.Signals(k).OutputPortIndex == port_idx)
          idx(end+1) = k;
        endif
      endfor
    endfunction
  endmethods

  methods (Static)
    function obj = createFromModel (model_name)
      obj = Simulink.SimulationData.ModelLoggingInfo (model_name);
      handles = ob_simulink ('findBlocksOfType', model_name, 'Outport');
      sigs = [];
      for k = 1:numel (handles)
        bpath = ob_simulink ('getfullname', handles(k));
        s = Simulink.SimulationData.SignalLoggingInfo (bpath, 1);
        if (isempty (sigs)), sigs = s; else sigs(end+1) = s; endif
      endfor
      obj.Signals = sigs;
    endfunction
  endmethods
endclassdef
