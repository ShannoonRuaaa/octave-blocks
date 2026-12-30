function closeAll (filepath = '', varargin)
  % CLOSEALL  Close one or all open Simulink data dictionaries.
  save_flag = false;
  if (strcmpi (filepath, '-save'))
    save_flag = true; filepath = '';
  elseif (any (strcmpi (varargin, '-save')))
    save_flag = true;
  endif
  dicts = Simulink.data.dictionary.dict_registry ('all');
  if (isempty (filepath))
    for k = 1:numel (dicts)
      if (save_flag), dicts{k}.saveChanges (); endif
    endfor
    Simulink.data.dictionary.dict_registry ('clear');
  else
    d = Simulink.data.dictionary.dict_registry ('get', filepath);
    if (! isempty (d))
      if (save_flag), d.saveChanges (); endif
      d.close ();
    endif
  endif
endfunction
