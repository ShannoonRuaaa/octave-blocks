function out = defaultModelTemplate (new_template)
  % DEFAULTMODELTEMPLATE  Get or set the default Simulink model template path for this session.
  key = '__octave_blocks_default_template__';
  if (nargin >= 1)
    setappdata (0, key, new_template);
  endif
  if (isappdata (0, key))
    out = getappdata (0, key);
  else
    out = 'default_model.sltx';
  endif
endfunction
