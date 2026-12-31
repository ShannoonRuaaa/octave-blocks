function paths = sltrace (block_arg, direction = 'both')
  % SLTRACE  Trace upstream and/or downstream connected blocks in a loaded model.
  bpath = ob_simulink ('getfullname', block_arg);
  root = ob_simulink ('bdroot', bpath);
  model = ob_simulink ('get_model', root);
  parts = strsplit (bpath, '/');
  bname = parts{end};
  names = {model.blocks.name};
  start_id = find (strcmp (names, bname), 1);
  if (isempty (start_id))
    paths = {};
    return;
  endif
  edges = model.edges;
  visited = false (1, numel (model.blocks));
  visited(start_id) = true;
  if (any (strcmpi (direction, {'upstream', 'both'})))
    q = start_id;
    while (! isempty (q))
      cur = q(1); q(1) = [];
      srcs = edges(edges(:, 3) == cur, 1);
      for s = srcs(:)'
        if (! visited(s)), visited(s) = true; q(end+1) = s; endif
      endfor
    endwhile
  endif
  if (any (strcmpi (direction, {'downstream', 'both'})))
    q = start_id;
    while (! isempty (q))
      cur = q(1); q(1) = [];
      dsts = edges(edges(:, 1) == cur, 3);
      for d = dsts(:)'
        if (! visited(d)), visited(d) = true; q(end+1) = d; endif
      endfor
    endwhile
  endif
  visited(start_id) = false;
  ids = find (visited);
  paths = cell (numel (ids), 1);
  for k = 1:numel (ids)
    paths{k} = [root '/' names{ids(k)}];
  endfor
endfunction
