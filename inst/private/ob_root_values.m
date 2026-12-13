function values = ob_root_values (flat, signal_map, count)
  % A root block exposes its first output. Compiled hierarchies may
  % reorder channels, add proxies or omit blocks without outputs.
  source = zeros (1, count);
  for item = signal_map
    if (numel (item.path) == 1 && ! isempty (item.outputs))
      source(item.path) = item.outputs(1);
    endif
  endfor
  if (count == columns (flat) && all (source == 1:count))
    values = flat;  % Share the cell array until either view is modified.
  elseif (count > 0 && all (source))
    values = flat(:, source);
  else
    values = cell (rows (flat), count);
    present = find (source);
    if (! isempty (present)), values(:, present) = flat(:, source(present)); endif
  endif
endfunction
