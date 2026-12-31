classdef Dataset
  % DATASET  Simulink.SimulationData.Dataset-compatible signal collection.
  properties
    Name = ''
    Elements = {}
  endproperties

  methods
    function obj = Dataset (varargin)
      for k = 1:numel (varargin)
        item = varargin{k};
        if (isa (item, 'Simulink.SimulationData.Dataset'))
          for j = 1:item.numElements ()
            obj = obj.addElement (item.getElement (j));
          endfor
        elseif (isstruct (item) && isfield (item, 'Elements') && isfield (item, 'Name'))
          obj.Name = item.Name;
          for j = 1:numel (item.Elements)
            obj = obj.addElement (item.Elements(j));
          endfor
        else
          obj = obj.addElement (item);
        endif
      endfor
    endfunction

    function n = numElements (obj)
      n = numel (obj.Elements);
    endfunction

    function obj = addElement (obj, elem, name = '')
      if (nargin >= 3 && ! isempty (name) && isstruct (elem))
        elem.Name = name;
      endif
      obj.Elements{end+1} = elem;
    endfunction

    function elem = getElement (obj, key)
      if (isnumeric (key))
        elem = obj.Elements{key};
        return;
      endif
      names = obj.getElementNames ();
      matches = find (strcmp (names, key));
      if (isempty (matches))
        error ('ob_simulink:NotFound', 'Dataset.getElement: element ''%s'' not found', key);
      elseif (numel (matches) == 1)
        elem = obj.Elements{matches(1)};
      else
        elem = Simulink.SimulationData.Dataset ();
        elem.Name = obj.Name;
        for m = matches
          elem = elem.addElement (obj.Elements{m});
        endfor
      endif
    endfunction

    function elem = get (obj, key)
      elem = obj.getElement (key);
    endfunction

    function obj = setElement (obj, idx, elem, name = '')
      if (nargin >= 4 && ! isempty (name) && isstruct (elem))
        elem.Name = name;
      endif
      obj.Elements{idx} = elem;
    endfunction

    function obj = removeElement (obj, idx)
      obj.Elements(idx) = [];
    endfunction

    function names = getElementNames (obj)
      n = numel (obj.Elements);
      names = cell (1, n);
      for k = 1:n
        e = obj.Elements{k};
        if (isstruct (e) && isfield (e, 'Name'))
          names{k} = e.Name;
        else
          names{k} = '';
        endif
      endfor
    endfunction

    function sub = find (obj, varargin)
      sub = Simulink.SimulationData.Dataset ();
      sub.Name = obj.Name;
      if (numel (varargin) == 1)
        key = varargin{1};
        names = obj.getElementNames ();
        for k = 1:numel (obj.Elements)
          if (strcmp (names{k}, key))
            sub = sub.addElement (obj.Elements{k});
          endif
        endfor
        return;
      endif
      for k = 1:numel (obj.Elements)
        e = obj.Elements{k};
        ok = true;
        for j = 1:2:numel (varargin)
          if (j + 1 > numel (varargin)), break; endif
          prop = varargin{j};
          val = varargin{j+1};
          if (! isstruct (e) || ! isfield (e, prop) || ! isequal (e.(prop), val))
            ok = false;
            break;
          endif
        endfor
        if (ok), sub = sub.addElement (e); endif
      endfor
    endfunction

    function out = concat (obj, other)
      out = obj;
      for k = 1:other.numElements ()
        out = out.addElement (other.getElement (k));
      endfor
    endfunction
  endmethods
endclassdef
