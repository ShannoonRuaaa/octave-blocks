classdef Dictionary < handle
  % DICTIONARY  Simulink.data.Dictionary-compatible persistent data dictionary handle.
  properties
    FileName = ''
    DataSources = {}
    HasUnsavedChanges = false
    Sections = struct ()
  endproperties

  methods
    function obj = Dictionary (filepath, create_new = false)
      [d, n, e] = fileparts (filepath);
      if (isempty (e)), e = '.sldd'; endif
      if (isempty (d)), d = pwd (); endif
      obj.FileName = fullfile (d, [n e]);
      obj.Sections = struct ('Design_Data', struct (), 'Configurations', struct (), 'Other_Data', struct ());
      if (create_new)
        obj.saveChanges ();
      elseif (exist (obj.FileName, 'file'))
        s = load (obj.FileName);
        if (isfield (s, 'ob_sldd'))
          obj.Sections = s.ob_sldd.Sections;
          if (isfield (s.ob_sldd, 'DataSources')), obj.DataSources = s.ob_sldd.DataSources; endif
        else
          error ('ob_simulink:UnsupportedFile', 'Not an Octave Blocks data dictionary');
        endif
      else
        error ('ob_simulink:NotFound', 'Simulink.data.dictionary.open: file ''%s'' not found', obj.FileName);
      endif
      obj.HasUnsavedChanges = false;
    endfunction

    function sec = getSection (obj, name)
      sec = Simulink.data.dictionary.Section (obj, name);
    endfunction

    function store = get_section_store (obj, name)
      key = regexprep (name, '\s+', '_');
      if (isfield (obj.Sections, key))
        store = obj.Sections.(key);
      else
        store = struct ();
      endif
    endfunction

    function set_section_store (obj, name, store)
      key = regexprep (name, '\s+', '_');
      obj.Sections.(key) = store;
      obj.HasUnsavedChanges = true;
    endfunction

    function saveChanges (obj)
      ob_sldd = struct ('Sections', obj.Sections, 'DataSources', {obj.DataSources});
      save ('-binary', obj.FileName, 'ob_sldd');
      obj.HasUnsavedChanges = false;
    endfunction

    function discardChanges (obj)
      if (exist (obj.FileName, 'file'))
        s = load (obj.FileName);
        if (isfield (s, 'ob_sldd'))
          obj.Sections = s.ob_sldd.Sections;
          if (isfield (s.ob_sldd, 'DataSources')), obj.DataSources = s.ob_sldd.DataSources; endif
        endif
      endif
      obj.HasUnsavedChanges = false;
    endfunction

    function addDataSource (obj, src_file)
      if (! any (strcmp (obj.DataSources, src_file)))
        obj.DataSources{end+1} = src_file;
        obj.HasUnsavedChanges = true;
      endif
    endfunction

    function removeDataSource (obj, src_file)
      obj.DataSources(strcmp (obj.DataSources, src_file)) = [];
      obj.HasUnsavedChanges = true;
    endfunction

    function close (obj)
      Simulink.data.dictionary.dict_registry ('remove', obj.FileName);
    endfunction
  endmethods
endclassdef
