function dd = open (filepath)
  % OPEN  Open an existing Simulink data dictionary (.sldd) file and return its handle.
  existing = Simulink.data.dictionary.dict_registry ('get', filepath);
  if (! isempty (existing))
    dd = existing;
    return;
  endif
  dd = Simulink.data.Dictionary (filepath, false);
  Simulink.data.dictionary.dict_registry ('put', filepath, dd);
endfunction
