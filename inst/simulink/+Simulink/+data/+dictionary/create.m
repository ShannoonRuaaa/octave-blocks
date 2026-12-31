function dd = create (filepath)
  % CREATE  Create a new Simulink data dictionary (.sldd) file and return its handle.
  [d, n, e] = fileparts (filepath);
  if (isempty (e)), e = '.sldd'; endif
  if (isempty (d)), d = pwd (); endif
  full_p = fullfile (d, [n e]);
  if (exist (full_p, 'file'))
    error ('ob_simulink:NameInUse', 'Simulink.data.dictionary.create: file ''%s'' already exists', full_p);
  endif
  dd = Simulink.data.Dictionary (full_p, true);
  Simulink.data.dictionary.dict_registry ('put', full_p, dd);
endfunction
