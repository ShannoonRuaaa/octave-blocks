classdef Section < handle
  % SECTION  Simulink.data.dictionary.Section-compatible section handle.
  properties
    Name = 'Design Data'
    Dictionary = []
  endproperties

  methods
    function obj = Section (dict, name)
      obj.Dictionary = dict;
      obj.Name = name;
    endfunction

    function entry = addEntry (obj, name, value)
      if (obj.exist (name))
        error ('ob_simulink:NameInUse', 'Section.addEntry: entry ''%s'' already exists', name);
      endif
      obj.set_raw_value (name, value);
      entry = Simulink.data.dictionary.Entry (obj, name, obj.Dictionary.FileName);
    endfunction

    function entry = getEntry (obj, name)
      if (! obj.exist (name))
        error ('ob_simulink:NotFound', 'Section.getEntry: entry ''%s'' not found', name);
      endif
      entry = Simulink.data.dictionary.Entry (obj, name, obj.Dictionary.FileName);
    endfunction

    function assignin (obj, name, value)
      obj.set_raw_value (name, value);
    endfunction

    function val = evalin (obj, expr)
      store = obj.Dictionary.get_section_store (obj.Name);
      f = fieldnames (store);
      for k = 1:numel (f)
        if (! isvarname (f{k}))
          error ('ob_simulink:InvalidParameter', 'Invalid dictionary variable name');
        endif
      endfor
      % Bind entries as arguments so names like store, k and expr are legal.
      values = struct2cell (store);
      evaluate = str2func (['@(' strjoin(f, ',') ') ' expr]);
      val = evaluate (values{:});
    endfunction

    function tf = exist (obj, name)
      store = obj.Dictionary.get_section_store (obj.Name);
      tf = isfield (store, name);
    endfunction

    function entries = find (obj, varargin)
      store = obj.Dictionary.get_section_store (obj.Name);
      f = fieldnames (store);
      entries = [];
      for k = 1:numel (f)
        ok = true;
        for j = 1:2:numel (varargin)
          if (j + 1 > numel (varargin)), break; endif
          if (strcmpi (varargin{j}, 'Name') && ! strcmp (f{k}, varargin{j+1}))
            ok = false; break;
          elseif (strcmpi (varargin{j}, '-regexp') && j + 2 <= numel (varargin))
            if (isempty (regexp (f{k}, varargin{j+2}, 'once'))), ok = false; break; endif
          endif
        endfor
        if (ok)
          e = Simulink.data.dictionary.Entry (obj, f{k}, obj.Dictionary.FileName);
          if (isempty (entries)), entries = e; else entries(end+1) = e; endif
        endif
      endfor
    endfunction

    function deleteEntry (obj, name)
      store = obj.Dictionary.get_section_store (obj.Name);
      if (isfield (store, name))
        store = rmfield (store, name);
        obj.Dictionary.set_section_store (obj.Name, store);
      endif
    endfunction

    function exportToFile (obj, filename)
      store = obj.Dictionary.get_section_store (obj.Name);
      save ('-binary', filename, '-struct', 'store');
    endfunction

    function [imported, existing] = importFromFile (obj, filename)
      s = load (filename);
      f = fieldnames (s);
      imported = {}; existing = {};
      for k = 1:numel (f)
        if (obj.exist (f{k}))
          existing{end+1} = f{k};
        else
          obj.set_raw_value (f{k}, s.(f{k}));
          imported{end+1} = f{k};
        endif
      endfor
    endfunction

    function val = get_raw_value (obj, name)
      store = obj.Dictionary.get_section_store (obj.Name);
      val = store.(name);
    endfunction

    function set_raw_value (obj, name, val)
      store = obj.Dictionary.get_section_store (obj.Name);
      if (! isvarname (name)), error ('ob_simulink:InvalidParameter', 'Invalid dictionary variable name'); endif
      store.(name) = val;
      obj.Dictionary.set_section_store (obj.Name, store);
    endfunction
  endmethods
endclassdef
