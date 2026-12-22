function yes = ob_has_continuous (model)
  yes = any (ismember ({model.blocks.type}, {'Integrator', 'Limited Integrator'}));
  if (yes), return; endif
  % Compiled models retain nonvirtual bodies as Conditional Subsystem.
  for id = reshape (find (ismember ({model.blocks.type}, {'Subsystem', 'Conditional Subsystem'})), 1, [])
    if (ob_has_continuous (model.blocks(id).value)), yes = true; return; endif
  endfor
endfunction
