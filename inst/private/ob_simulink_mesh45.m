function result = ob_simulink_mesh45 (model, span, options, bound, jumps, endings, controls)
  % Advance to each discrete hit without imposing an output grid on ode45.
  runtime = ob_runtime_engine ('init', model, span(1), options);
  finish = span(end);
  runtime.event_memory.mesh_bound = bound;
  runtime.event_memory.adaptive = struct ('align_hits', true);
  paths = controls.sources;
  % A root or virtual mapping is stable throughout the run. Only paths
  % crossing a conditional boundary need the active child context.
  dynamic = cellfun (@(p) any (p == 0), paths);
  fixed = active_guards (runtime, paths(! dynamic));
  paths = paths(dynamic);
  if (! isempty (fixed)), runtime.event_memory.guard_ids = fixed; endif
  controls = controls.times;
  stamps = {runtime.time};
  samples = {runtime.current};
  nested = [runtime.nested_clocks.rate];
  spacing = min ([runtime.rates(runtime.explicit,1); nested(1:2:end)'; Inf]);
  margin = min (spacing/16, 8*eps(1)*max ([realmin() abs(span)]));
  jumps = jumps(jumps > span(1) & jumps < finish);
  % Preserve departures at StartTime and arrivals at StopTime. A final
  % arrival needs its left limit to rearm a previously fired trigger.
  controls = controls(controls >= span(1) & controls <= finish);
  jumps = [unique([jumps(:); controls(:)]); Inf];
  next_jump = 1;
  while (runtime.time < finish)
    hits = [runtime.next_hits runtime.nested_clocks.next];
    target = min ([hits finish]);
    if (finish-target <= margin), target = finish; endif
    jump = jumps(next_jump);
    % Preserve which side the clock is on when decimal tick arithmetic
    % places it just before or after a repeated timestamp.
    close_hit = target < finish && abs (jump-target) <= ...
        min (spacing/16, 8*eps(1)*max ([realmin() abs(span(1)) abs(target)]));
    located = jump <= target || close_hit;
    if (located)
      next_jump += 1;
      % Bracket each input jump or control root on both sides. Floating-point
      % spacing differs across a power of two.
      before = jump - 64*eps (jump-eps (jump)/2);
      after = jump + 64*eps (jump);
      % At zero, eps(0) is subnormal and can leave a linear input at
      % zero even after a departure. Use the solver's time scale.
      if (jump == 0)
        after = eps (min (bound, finish-span(1)));
        before = -after;
      endif
      scheduled = target;
      if (close_hit)
        if (target < jump)
          points = [target target+64*eps(target)];
        elseif (target > jump)
          points = [target-32*eps(target) target];
        else
          points = [before jump after];
        endif
        target = min ([hits(hits > scheduled) finish scheduled+spacing]);
      else
        points = [before jump after];
      endif
      points = points(points > runtime.time & points < min (target,jumps(next_jump)));
    else
      points = target;
    endif
    for point = points
      previous = runtime.time;
      % A final switch to zero is located inside an accepted trial.
      % Keep speculative stages on this side of the next scheduled hit.
      locate_end = located && ! close_hit && any (endings == jump) ...
                   && (point == before || (point == after && previous == jump));
      if (locate_end)
        runtime.event_memory.adaptive.horizon = scheduled;
        if (point == after), runtime.event_memory.adaptive.step = trial; endif
      endif
      % A state crossing returns early so the rest of the interval
      % starts with the updated controls and active integrators.
      count = 0;
      while (runtime.time < point)
        if (! isempty (paths))
          runtime.event_memory.guard_ids = [fixed active_guards(runtime, paths)];
        endif
        runtime = ob_runtime_engine ('step', runtime, point);
        stamps{end+1} = [runtime.event_memory.times; runtime.time];
        samples{end+1} = [runtime.event_memory.values; runtime.current];
        count += 1;
        if (count > 1000)
          error ('ob_run: adaptive control event limit exceeded; possible chattering');
        endif
      endwhile
      if (locate_end)
        runtime.event_memory.adaptive = rmfield (runtime.event_memory.adaptive, 'horizon');
        if (point == after), trial = runtime.event_memory.adaptive.trial; endif
      endif
      if (located && point == points(1))
        if (! isempty (runtime.event_memory.times)), previous = runtime.event_memory.times(end); endif
        trial = min (runtime.event_memory.adaptive.trial, scheduled-previous);
      endif
    endfor
    if (located && ! isempty (points))
      % Bracketing steps should not force the solver to restart at a
      % machine-precision step size after the discontinuity.
      runtime.event_memory.adaptive.step = trial;
      runtime.event_memory.adaptive.recovery = trial;
    endif
  endwhile
  times = vertcat (stamps{:});
  values = vertcat (samples{:});
  result = ob_runtime_result (runtime, times, values, options, []);
endfunction

function groups = active_guards (runtime, paths)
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
