classdef Bus
  % BUS  Simulink.Bus-compatible structured signal type definition.
  properties
    Description = ''
    DataScope = 'Auto'
    HeaderFile = ''
    Alignment = -1
    Elements = []
  endproperties

  methods
    function obj = Bus (varargin)
      for k = 1:2:numel (varargin)
        if (k + 1 <= numel (varargin) && isprop (obj, varargin{k}))
          obj.(varargin{k}) = varargin{k+1};
        endif
      endfor
    endfunction
  endmethods

  methods (Static)
    function info = createObject (src, varargin)
      % CREATEOBJECT  Create Simulink.Bus object(s) in base workspace from a MATLAB/Octave struct.
      if (! isstruct (src))
        error ('ob_simulink:Usage', 'Simulink.Bus.createObject: expected a struct input');
      endif
      b = Simulink.Bus ();
      fnames = fieldnames (src);
      elems = [];
      for k = 1:numel (fnames)
        fn = fnames{k};
        val = src.(fn);
        el = Simulink.BusElement ();
        el.Name = fn;
        if (isstruct (val))
          sub_info = Simulink.Bus.createObject (val);
          el.DataType = ['Bus: ' sub_info.busName];
          el.Dimensions = size (val);
          if (isscalar (val)), el.Dimensions = 1; endif
        else
          el.DataType = class (val);
          if (isscalar (val))
            el.Dimensions = 1;
          elseif (isvector (val))
            el.Dimensions = numel (val);
          else
            el.Dimensions = size (val);
          endif
          if (! isreal (val)), el.Complexity = 'complex'; endif
        endif
        if (isempty (elems)), elems = el; else elems(end+1) = el; endif
      endfor
      b.Elements = elems;
      idx = 1;
      while (evalin ('base', sprintf ('exist (''slBus%d'', ''var'')', idx)))
        idx += 1;
      endwhile
      bus_name = sprintf ('slBus%d', idx);
      assignin ('base', bus_name, b);
      info = struct ('busName', bus_name);
    endfunction

    function s = createMATLABStruct (bus_arg, varargin)
      % CREATEMATLABSTRUCT  Create a zero-initialized struct matching a Simulink.Bus definition.
      if (ischar (bus_arg))
        b = evalin ('base', bus_arg);
      elseif (isa (bus_arg, 'Simulink.Bus'))
        b = bus_arg;
      else
        error ('ob_simulink:Usage', 'Simulink.Bus.createMATLABStruct: expected a Bus name or Simulink.Bus object');
      endif
      s = struct ();
      for k = 1:numel (b.Elements)
        el = b.Elements(k);
        dt = el.DataType;
        dims = el.Dimensions;
        if (isscalar (dims)), sz = [dims, 1]; else sz = dims; endif
        if (strncmp (dt, 'Bus:', 4))
          sub_name = strtrim (dt(5:end));
          val = Simulink.Bus.createMATLABStruct (sub_name);
        elseif (strcmp (dt, 'logical') || strcmp (dt, 'boolean'))
          val = false (sz);
        else
          val = zeros (sz, dt);
        endif
        if (strcmpi (el.Complexity, 'complex') && isnumeric (val))
          val = complex (val);
        endif
        s.(el.Name) = val;
      endfor
    endfunction

    function cell_info = objectToCell (bus_names)
      % OBJECTTOCELL  Convert one or more named Simulink.Bus objects in base workspace to cell format.
      if (ischar (bus_names)), bus_names = {bus_names}; endif
      cell_info = cell (1, numel (bus_names));
      for k = 1:numel (bus_names)
        b = evalin ('base', bus_names{k});
        ecell = cell (numel (b.Elements), 1);
        for j = 1:numel (b.Elements)
          el = b.Elements(j);
          ecell{j} = {el.Name, el.Dimensions, el.DataType, el.SampleTime, el.Complexity, el.SamplingMode};
        endfor
        cell_info{k} = {bus_names{k}, b.HeaderFile, b.Description, b.DataScope, num2str(b.Alignment), ecell};
      endfor
    endfunction

    function cellToObject (cell_info)
      % CELLTOOBJECT  Create Simulink.Bus object(s) in base workspace from objectToCell cell format.
      for k = 1:numel (cell_info)
        entry = cell_info{k};
        bname = entry{1};
        b = Simulink.Bus ();
        b.HeaderFile = entry{2};
        b.Description = entry{3};
        if (numel (entry) >= 4 && ! isempty (entry{4})), b.DataScope = entry{4}; endif
        if (numel (entry) >= 5 && ! isempty (entry{5})), b.Alignment = str2double (entry{5}); endif
        ecell = entry{end};
        elems = [];
        for j = 1:numel (ecell)
          e = ecell{j};
          el = Simulink.BusElement ();
          el.Name = e{1};
          el.Dimensions = e{2};
          el.DataType = e{3};
          if (numel (e) >= 4), el.SampleTime = e{4}; endif
          if (numel (e) >= 5), el.Complexity = e{5}; endif
          if (numel (e) >= 6), el.SamplingMode = e{6}; endif
          if (isempty (elems)), elems = el; else elems(end+1) = el; endif
        endfor
        b.Elements = elems;
        assignin ('base', bname, b);
      endfor
    endfunction
  endmethods
endclassdef
