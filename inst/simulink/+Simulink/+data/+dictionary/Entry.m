classdef Entry < handle
  % ENTRY  Simulink.data.dictionary.Entry-compatible entry handle.
  properties
    Name = ''
    DataSource = ''
    Section = []
  endproperties

  methods
    function obj = Entry (sec, name, source = '')
      obj.Section = sec;
      obj.Name = name;
      obj.DataSource = source;
    endfunction

    function val = getValue (obj)
      val = obj.Section.get_raw_value (obj.Name);
    endfunction

    function setValue (obj, val)
      obj.Section.set_raw_value (obj.Name, val);
    endfunction

    function deleteEntry (obj)
      obj.Section.deleteEntry (obj.Name);
    endfunction
  endmethods
endclassdef
