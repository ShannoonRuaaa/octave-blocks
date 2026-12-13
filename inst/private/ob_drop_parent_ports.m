function model = ob_drop_parent_ports (model, levels, kind, first, last)
  % Remove parent wires on ports FIRST..LAST of the subsystem at LEVELS and
  % shift higher-numbered ports down.
  parent = ob_model_at (model, levels(1:end-1));
  id = levels(end);
  edges = ob_edges (parent);
  removed = last - first + 1;
  if (removed <= 0), return; endif
  if (strcmp (kind, 'input')), block_col = 3; port_col = 4; else block_col = 1; port_col = 2; endif
  mine = edges(:, block_col) == id;
  edges(mine & edges(:, port_col) >= first & edges(:, port_col) <= last, :) = [];
  mine = edges(:, block_col) == id;
  shift = mine & edges(:, port_col) > last;
  edges(shift, port_col) -= removed;
  parent.edges = edges;
  model = ob_set_model_at (model, levels(1:end-1), parent);
endfunction
