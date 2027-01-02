function result = ob_major_steps (model, span, options, policy)
  % Run a variable-step solver one accepted step at a time. A Memory block
  % remembers the previous step, and a Stop Simulation block ends the run at
  % the first step at which its input is not zero, so both need the steps.
  %
  % POLICY.bound  largest step; Inf steps from one sample hit to the next
  % POLICY.hits   times at which a source changes; a step ends there
  % POLICY.jumps  times of changes that Simulink locates: steps end just
  %               before, at and just after them
  % POLICY.watch  signals whose change is located in the same way: a struct
  %               array with path and port; other, [] or a second path and
  %               port to subtract; and level, [] to compare the values, or
  %               a number to compare its side, or NaN to see it leave zero;
  %               direction 1 or -1 if only rising or falling counts, else 0
  % POLICY.requested  return only the times in SPAN, which end a step too;
  %               otherwise SPAN is [start stop] and every step is returned
  finish = span(end);
  requested = policy.requested;
  adaptive = any (strcmp (options.solver, {'ode45', 'ode23'})) && ob_has_continuous (model);
  options.zero_crossings = false;
  runtime = ob_runtime_engine ('init', model, span(1), options);
  step = policy.bound;
  if (adaptive && isfinite (step))
    runtime.event_memory.mesh_bound = step;
    runtime.event_memory.adaptive = struct ('align_hits', true, 'single_step', true);
    runtime.event_memory.single_step = true;
  endif
  nested = [runtime.nested_clocks.rate];
  spacing = min ([runtime.rates(runtime.explicit,1); nested(1:2:end)'; Inf]);
  margin = min (spacing/16, 8*eps (1)*max ([realmin() abs(span(:)')]));
  marks = unique ([reshape(policy.hits, 1, []) reshape(policy.jumps, 1, []) finish]);
  marks = marks(marks > span(1) & marks <= finish);
  stamps = {runtime.time};
  samples = {runtime.current};
  row = 2;
  predicted = ! isfield (model, 'simulink_delay45');
  if (any (policy.jumps == span(1)) && ! ob_stop_requested (runtime))
    % A change at the start gives a first step of the same tiny length.
    runtime = ob_runtime_engine ('step', runtime, span(1) + 64 * eps (max (abs (span(1)), eps (1))));
    if (adaptive && isfinite (step)), runtime.event_memory.adaptive = struct ('align_hits', true, 'single_step', true); endif
    if (! requested), stamps{end+1} = runtime.time; samples{end+1} = runtime.current; endif
  endif
  while (runtime.time < finish && ! ob_stop_requested (runtime))
    target = min ([runtime.next_hits runtime.nested_clocks.next marks(marks > runtime.time)]);
    if (requested)
      while (span(row) <= runtime.time), row += 1; endwhile
      target = min (target, span(row));
    endif
    if (finish - target <= margin), target = finish; endif
    if (! adaptive && target - runtime.time > step + min (step/16, 8*eps (finish)))
      target = runtime.time + step;
    endif
    before = runtime;
    watched = watched_signals (before, policy.watch);
    from = read_signals (before, watched);
    runtime = ob_runtime_engine ('step', before, target);
    if (adaptive && runtime.time - before.time > step + min (step/16, 8*eps (finish)))
      % No integrator of an idle subsystem limited the step.
      runtime = ob_runtime_engine ('step', before, before.time + step);
    endif
    change = []; exact = true;
    if (any (policy.jumps == runtime.time))
      change = runtime.time;
      early = change - 64 * eps (change - eps (change)/2);
      if (! isempty (watched) && early > before.time)
        % Another signal may change before the jump does.
        trial = ob_runtime_engine ('step', before, early);
        to = read_signals (trial, watched);
        if (any (crossed (watched, from, to)))
          [earlier, on_level] = first_change (before, trial.time, watched, from, to);
          if (! isempty (earlier)), change = earlier; exact = on_level; endif
        endif
      endif
    elseif (! isempty (watched))
      if (adaptive && predicted && shortened (before, runtime, step, target))
        % The error test saw a change that Simulink hides from the stages.
        [change, exact] = predicted_change (before, min (target, before.time + min (step, before.event_memory.adaptive.step)), watched, from);
      endif
      to = read_signals (runtime, watched);
      if (isempty (change) && any (crossed (watched, from, to)))
        [change, exact] = first_change (before, runtime.time, watched, from, to);
      endif
    endif
    if (isempty (change))
      points = [];
    else
      % These three steps must not shorten the steps that follow.
      if (adaptive && isfinite (step))
        saved = runtime.event_memory.adaptive;
        if (isfield (saved, 'step') && isfield (before.event_memory.adaptive, 'step'))
          % The step that contains the change sets the size of the next one.
          saved.step = before.event_memory.adaptive.step;
          if (shortened (before, runtime, step, target)), saved.step = runtime.time - before.time; endif
        endif
      endif
      gap = 64 * eps (max (abs (change), eps (1)));
      points = [change-64*eps(change-eps(change)/2) change];
      % A signal that is exactly on its level leaves it after the change.
      if (exact), points(3) = change + gap; endif
      if (change - before.time < gap), points = change + gap; endif
      points = points(points > before.time & points <= finish);
      runtime = before;
    endif
    for point = points
      if (point > change && any ([runtime.next_hits runtime.nested_clocks.next] < point)), break; endif
      while (runtime.time < point && ! ob_stop_requested (runtime))
        runtime = ob_runtime_engine ('step', runtime, point);
        if (! requested || any (span == runtime.time))
          stamps{end+1} = runtime.time; samples{end+1} = runtime.current;
        endif
      endwhile
    endfor
    if (! isempty (points))
      if (adaptive && isfinite (step)), runtime.event_memory.adaptive = saved; endif
    elseif (! requested || any (span == runtime.time))
      stamps{end+1} = runtime.time; samples{end+1} = runtime.current;
    endif
    if (numel (stamps) > 1e6), error ('ob_run: solver step limit exceeded at %.17g', runtime.time); endif
  endwhile
  result = ob_runtime_result (runtime, vertcat (stamps{:}), vertcat (samples{:}), options, []);
endfunction

function yes = shortened (before, runtime, step, target)
  yes = false;
  if (isfield (before.event_memory.adaptive, 'step'))
    wanted = min (target - before.time, min (step, before.event_memory.adaptive.step));
    yes = runtime.time - before.time < 0.99 * wanted;
  endif
endfunction

function [change, exact] = predicted_change (before, late, watched, from)
  % The first change that an RK4 step to LATE sees, or [].
  change = []; exact = false;
  before.options.solver = 'rk4';
  before.event_memory = rmfield (before.event_memory, {'mesh_bound', 'adaptive', 'single_step'});
  trial = ob_runtime_engine ('step', before, late);
  to = read_signals (trial, watched);
  if (any (crossed (watched, from, to))), [change, exact] = first_change (before, late, watched, from, to); endif
endfunction

function [change, exact] = first_change (before, late, watched, from, to)
  % The first representable time at which a watched signal has changed, or []
  % if it changes only in the hit at LATE, as a sampled signal does.
  % EXACT: the signal is then on its level, not beyond it.
  early = before.time;
  change = []; exact = false;
  low = from; high = to;
  probe = late - 64 * eps (late);
  previous = NaN;
  for trials = 1:200
    if (! (probe > early && probe < late)), break; endif
    trial = ob_runtime_engine ('step', before, probe);
    values = read_signals (trial, watched);
    if (any (crossed (watched, from, values)))
      change = late = trial.time; high = values;
    elseif (isempty (change))
      % A continuous signal can also arrive exactly at the end of the step.
      k = find (crossed (watched, from, high), 1);
      near = max (abs (high{k}(:) - values{k}(:)));
      if (! isempty (watched(k).level) && near <= 1e-9 * max (abs (high{k}(:) - from{k}(:)))), change = late; endif
      break;
    else
      early = trial.time; low = values;
    endif
    % Interpolate the signal, and look on both sides of the estimate.
    probe = early + (late - early) / 2;
    if (mod (trials, 4) == 0), continue; endif
    k = find (crossed (watched, from, high), 1);
    if (isempty (watched(k).level)), continue; endif
    ends = [low{k}(:) high{k}(:)]; level = watched(k).level;
    if (! (isscalar (level) && rows (ends) == 1)), continue; endif
    estimate = early + (late - early) * (level - ends(1)) / (ends(2) - ends(1));
    if (! (estimate >= early && estimate <= late)), continue; endif
    shift = max (4 * eps (late), abs (estimate - previous));
    previous = estimate;
    if (late - estimate > estimate - early), estimate += shift; else estimate -= shift; endif
    if (estimate > early && estimate < late), probe = estimate; endif
  endfor
  if (isempty (change)), return; endif
  jumped = change - before.time <= 4 * eps (change);
  for k = find (crossed (watched, from, high))
    if (isempty (watched(k).level)), continue; endif
    exact = exact || any (high{k}(:) == watched(k).level & from{k}(:) != watched(k).level);
    jumped = jumped && any (abs (high{k}(:) - from{k}(:)) > 1e-9 * max (abs (to{k}(:) - from{k}(:))));
  endfor
  % What a Memory block remembers changes as soon as any step is taken.
  if (jumped), change = []; endif
endfunction

function watched = watched_signals (runtime, watch)
  % Where the watched signals are now. Those of an idle subsystem are left
  % out, because its next run may start with another context.
  watched = struct ('prefix', {}, 'id', {}, 'other', {}, 'level', {}, 'direction', {});
  for item = reshape (watch, 1, [])
    [prefix, id] = signal_place (runtime, item.path, item.port);
    if (isempty (id)), continue; endif
    other = [];
    if (! isempty (item.other)), [~, other] = signal_place (runtime, item.other{:}); endif
    watched(end+1) = struct ('prefix', prefix, 'id', id, 'other', other, 'level', item.level, 'direction', item.direction);
  endfor
endfunction

function [prefix, id] = signal_place (context, path, port)
  % A zero in PATH enters the conditional subsystem before it.
  prefix = id = [];
  split = find (path == 0, 1);
  while (! isempty (split))
    core = find (cellfun (@(item) isequal (item, path(1:split)), context.block_paths), 1);
    state = context.states{core};
    if (! state.initialized || (state.enable_sign == 0 && ! state.was_enabled && ! state.last_executed)), return; endif
    context = state.child;
    prefix(end+1) = core;
    path = path(split+1:end);
    split = find (path == 0, 1);
  endwhile
  match = find (cellfun (@(item) isequal (item, path), {context.signal_map.path}), 1);
  if (! isempty (match)), id = context.signal_map(match).outputs(port); endif
endfunction

function values = read_signals (runtime, watched)
  values = cell (size (watched));
  for k = 1:numel (watched)
    context = runtime;
    for core = watched(k).prefix, context = context.states{core}.child; endfor
    value = double (context.current{watched(k).id}(:));
    if (! isempty (watched(k).other)), value = value - double (context.current{watched(k).other}(:)); endif
    values{k} = value;
  endfor
endfunction

function yes = crossed (watched, from, to)
  % A signal that starts on its level leaves it without a crossing.
  yes = false (size (watched));
  for k = 1:numel (watched)
    a = from{k}; b = to{k};
    if (isempty (watched(k).level))
      yes(k) = ! isequaln (a, b);
      continue;
    endif
    if (isnan (watched(k).level)), yes(k) = any (a == 0 & b != 0); continue; endif
    a = sign (a - watched(k).level); b = sign (b - watched(k).level);
    changed = a != b & a != 0 & ! isnan (b);
    if (watched(k).direction != 0), changed &= a == -watched(k).direction; endif
    yes(k) = any (changed(:));
  endfor
endfunction
