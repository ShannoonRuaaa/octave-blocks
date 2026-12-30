function groups = ob_active_guards (runtime, paths)
  % Resolve virtual paths in the owning context. Revisit conditional
  % boundaries after each hit, since the parent may reset or suspend.
  groups = struct ('prefix', {}, 'ids', {});
  for item = reshape (paths, 1, [])
    path = item{1}; context = runtime; prefix = [];
    while (any (path == 0))
      split = find (path == 0, 1);
      core = find (cellfun (@(p) isequal (p,path(1:split)), context.block_paths));
      state = context.states{core};
      if (! state.initialized || ! state.was_enabled), break; endif
      context = state.child;
      prefix(end+1) = core;
      path = path(split+1:end);
    endwhile
    if (any (path == 0)), continue; endif
    match = cellfun (@(p) isequal (p,path), {context.signal_map.path});
    id = context.signal_map(match).outputs;
    group = find (cellfun (@(p) isequal (p,prefix), {groups.prefix}), 1);
    if (isempty (group))
      groups(end+1) = struct ('prefix',prefix,'ids',id);
    else
      groups(group).ids = union (groups(group).ids,id);
    endif
  endfor
endfunction
