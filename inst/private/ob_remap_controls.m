function wires = ob_remap_controls (wires, id, old, candidate)
  % Data ports precede controls. Match controls by role even when both
  % the data width and execution mode change.
  [first, roles] = controls (old);
  [target, wanted] = controls (candidate);
  original = wires(:, 4);
  remove = false (rows (wires), 1);
  for k = 1:numel (roles)
    mask = wires(:, 3) == id & original == first + k;
    index = find (strcmp (wanted, roles{k}));
    if (isempty (index)), remove(mask) = true;
    else wires(mask, 4) = target + index; endif
  endfor
  wires(remove, :) = [];
endfunction

function [data, roles] = controls (block)
  data = sum (strcmp ({block.value.blocks.type}, 'Inport'));
  mode = ob_execution_mode (block.value);
  if (strcmp (mode, 'virtual')), roles = {};
  elseif (strcmp (mode, 'enabled')), roles = {'enable'};
  elseif (ob_is_combined_mode (mode)), roles = {'enable', 'trigger'};
  elseif (ob_is_resettable_mode (mode)), roles = {'reset'};
  else roles = {'trigger'}; endif
endfunction
