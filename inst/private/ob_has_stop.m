function yes = ob_has_stop (model)
  % Does the model hold a Stop Simulation block? Such a block is a Scope
  % whose value is the text 'stop'.
  yes = false;
  if (! isstruct (model) || ! isfield (model, 'blocks') || ! all (isfield (model.blocks, {'type', 'value'}))), return; endif
  for block = reshape (model.blocks, 1, [])
    if (strcmp (block.type, 'Scope')), yes = ob_is_stop (block);
    elseif (any (strcmp (block.type, {'Subsystem', 'Conditional Subsystem'}))), yes = ob_has_stop (block.value); endif
    if (yes), return; endif
  endfor
endfunction
