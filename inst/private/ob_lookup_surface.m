function model = ob_lookup_surface (x, y, table, method)
  % MODEL = ob_lookup_surface (X, Y, TABLE, METHOD)
  % Interpolate each column along x, then interpolate the adjacent column
  % results using the piecewise linear basis functions along y.
  if (! isequal (size (table), [numel(x) numel(y)]))
    error ('ob_simulink:InvalidParameter', 'Lookup_n-D table size must match the two breakpoint vectors');
  endif
  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'x', .05, .3);
  [model, v] = ob_builder_block (model, 'Inport', 2, 'y', .05, .7);
  basis = eye (numel (y));
  for k = 1:numel (y)
    level = k / (1 + numel (y));
    [model, a] = ob_builder_block (model, 'Subsystem', ob_lookup_table_1d (x, table(:, k), method), 'Column', .25, level, u);
    [model, b] = ob_builder_block (model, 'Subsystem', ob_lookup_table_1d (y, basis(:, k), method), 'Weight', .45, level, v);
    if (ob_r2026b ())
      % The elements of two vectors pair; a Product would multiply matrices.
      [model, term] = ob_builder_block (model, 'Function', [], 'times', .6, level, [a b]);
    else
      [model, term] = ob_builder_block (model, 'Product', [], 'Weighted column', .6, level, [a b]);
    endif
    if (k == 1), total = term;
    else [model, total] = ob_builder_block (model, 'Sum', [], 'Sum', .75, level, [total term]); endif
  endfor
  model = ob_builder_block (model, 'Outport', 1, 'Value', .95, .5, total);
endfunction
