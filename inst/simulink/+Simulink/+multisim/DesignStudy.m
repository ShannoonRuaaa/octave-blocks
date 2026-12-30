classdef DesignStudy
  % DESIGNSTUDY  simulink.multisim.DesignStudy-compatible parameter sweep builder.
  properties
    ModelName = ''
    DesignElements = {}
  endproperties

  methods
    function obj = DesignStudy (model_name = '', varargin)
      obj.ModelName = model_name;
      obj.DesignElements = varargin;
    endfunction

    function sim_in = createSimulationInputs (obj)
      runs = {Simulink.SimulationInput(obj.ModelName)};
      for k = 1:numel (obj.DesignElements)
        runs = apply_node (runs, obj.DesignElements{k});
      endfor
      n = numel (runs);
      sim_in(1:n) = Simulink.SimulationInput (obj.ModelName);
      for k = 1:n
        sim_in(k) = runs{k};
      endfor
    endfunction
  endmethods
endclassdef

function out_runs = apply_node (in_runs, node)
  switch node.Kind
    case 'Exhaustive'
      out_runs = in_runs;
      for k = 1:numel (node.Elements)
        out_runs = apply_node (out_runs, node.Elements{k});
      endfor
    case 'Sequential'
      elems = node.Elements;
      if (isempty (elems)), out_runs = in_runs; return; endif
      nvals = numel (elems{1}.Values);
      out_runs = {};
      for r = 1:numel (in_runs)
        for v = 1:nvals
          si = in_runs{r};
          for e = 1:numel (elems)
            si = apply_single (si, elems{e}, elems{e}.Values{v});
          endfor
          out_runs{end+1} = si;
        endfor
      endfor
    otherwise
      out_runs = {};
      for r = 1:numel (in_runs)
        for v = 1:numel (node.Values)
          out_runs{end+1} = apply_single (in_runs{r}, node, node.Values{v});
        endfor
      endfor
  endswitch
endfunction

function si = apply_single (si, elem, val)
  switch elem.Kind
    case 'BlockParameter'
      if (isnumeric (val)), val = num2str (val); endif
      si = si.setBlockParameter (elem.BlockPath, elem.Name, val);
    case 'ModelParameter'
      if (isnumeric (val)), val = num2str (val); endif
      si = si.setModelParameter (elem.Name, val);
    case 'Variable'
      si = si.setVariable (elem.Name, val, 'Workspace', elem.Workspace);
    case 'ExternalInput'
      si = si.setExternalInput (val);
  endswitch
endfunction
