function yes = ob_has_transport_delay (model)
  types = {model.blocks.type};
  yes = any (strcmp (types,'Transport Delay'));
  if (yes), return; endif
  for id = find (strcmp (types,'Subsystem'))
    if (ob_has_transport_delay (model.blocks(id).value)), yes = true; return; endif
  endfor
endfunction
