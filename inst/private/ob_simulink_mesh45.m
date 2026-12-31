function result = ob_simulink_mesh45 (model, span, options, bound, jumps, endings, controls, requested = false)
  % Advance to each discrete hit without imposing an output grid on ode23 or ode45.
  runtime = ob_runtime_engine ('init', model, span(1), options);
  finish = span(end);
  runtime.event_memory.mesh_bound = bound;
  runtime.event_memory.adaptive = struct ('align_hits', true);
  delayed = isfield (model,'simulink_delay45');
  paths = {};
  if (isfield (model,'simulink_delay_guards'))
    paths = model.simulink_delay_guards;
  elseif (! delayed)
    paths = controls.sources;
  endif
  % Only paths crossing a conditional boundary require re-resolution
  % after a hit. Requested rows and automatic logging use the same guards.
  dynamic = cellfun (@(p) any (p == 0), paths);
  fixed = ob_active_guards (runtime, paths(! dynamic));
  paths = paths(dynamic);
  if (! isempty (fixed)), runtime.event_memory.guard_ids = fixed; endif
  if (delayed)
    % Commit each accepted point before any subsequent trial reads history.
    % The command solver may step farther than a delay. Stage reads then
    % extrapolate from the last two accepted samples in ob_delay_output.
    runtime.event_memory.single_step = true;
    runtime.event_memory.adaptive.single_step = true;
    if (requested && isempty (jumps))
      % Each requested time is a solver boundary. Commit every interior
      % step to delay history, but return only the requested rows.
      values = cell (numel (span), numel (runtime.current));
      values(1,:) = runtime.current;
      for row = 2:numel (span)
        count = 0;
        while (runtime.time < span(row))
          if (! isempty (paths))
            runtime.event_memory.guard_ids = [fixed ob_active_guards(runtime, paths)];
          endif
          runtime = ob_runtime_engine ('step', runtime, span(row));
          if (++count > 1e6), error ('ob_run: adaptive delay step limit exceeded'); endif
        endwhile
        values(row,:) = runtime.current;
      endfor
      result = ob_runtime_result (runtime, span(:), values, options, []);
      return;
    endif
  endif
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
  row = 2;
  while (runtime.time < finish)
    hits = [runtime.next_hits runtime.nested_clocks.next];
    target = min ([hits finish]);
    if (requested)
      while (span(row) <= runtime.time), row += 1; endwhile
      target = min (target,span(row));
    endif
    % mesh_bound limits a single trial. Treating that bound as a scheduled
    % hit would stretch shorter error-controlled steps to the full bound.
    if (delayed && numel (stamps) > 1e6)
      error ('ob_run: adaptive delay step limit exceeded at %.17g', runtime.time);
    endif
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
        if (requested)
          target = min (target,span(row+(span(row) <= scheduled)));
        endif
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
        if (delayed), previous = runtime.time; endif
        if (! isempty (paths))
          runtime.event_memory.guard_ids = [fixed ob_active_guards(runtime, paths)];
        endif
        runtime = ob_runtime_engine ('step', runtime, point);
        stamps{end+1} = [runtime.event_memory.times; runtime.time];
        samples{end+1} = [runtime.event_memory.values; runtime.current];
        if (delayed && ! located), break; endif
        count += 1;
        if (delayed && numel (stamps) > 1e6)
          error ('ob_run: adaptive delay step limit exceeded at %.17g', runtime.time);
        elseif (count > 1000 && ! delayed)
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
        full_trial = locate_end && trial >= bound;
      endif
    endfor
    if (located && ! isempty (points))
      % A full trial across a table ending already reached the step
      % bound. Otherwise the next requested hit limits recovery.
      if (requested && numel (span) > 2 && ! close_hit && full_trial)
        trial = bound;
      elseif (requested && numel (span) > 2 && ! close_hit && scheduled > jump)
        trial = min (trial,scheduled-jump);
      endif
      % Bracketing steps should not force the solver to restart at a
      % machine-precision step size after the discontinuity.
      runtime.event_memory.adaptive.step = trial;
      runtime.event_memory.adaptive.recovery = trial;
    endif
  endwhile
  times = vertcat (stamps{:});
  values = vertcat (samples{:});
  if (requested)
    [found,ids] = ismember (span(:),times);
    if (! all (found)), error ('ob_run: missed a requested delay output'); endif
    times = span(:);
    values = values(ids,:);
  endif
  result = ob_runtime_result (runtime, times, values, options, []);
endfunction
