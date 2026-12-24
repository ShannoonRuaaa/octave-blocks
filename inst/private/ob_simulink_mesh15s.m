function result = ob_simulink_mesh15s (model, span, options, bound, paths)
  % IDA restarts at scheduled hits. Evaluate each accepted interior
  % point with the preceding discrete state, then commit the hit once.
  runtime = ob_runtime_engine ('init', model, span(1), options);
  runtime.event_memory.mesh_bound = bound;
  stamps = {runtime.time};
  samples = {runtime.current};
  knots = [];
  % A periodic sampler reads the table only at its own hits. Its clock
  % covers every cycle, including offsets and the final partial one.
  % Restarting IDA for intervening rows would discard solver history.
  sampled = runtime.transitions & runtime.explicit;
  edges = runtime.edges;
  continuous = false (1,numel (runtime.types));
  continuous(edges(! sampled(edges(:,2)),1)) = true;
  for id = find (continuous & strcmp (runtime.types,'External Input'))
    signal = runtime.model.inputs{runtime.model.blocks(id).value};
    knots = [knots; signal.t(:)];
  endfor
  knots = unique ([knots(knots > span(1) & knots < span(end)); span(end)]);
  for stop = knots(:)'
    crossings = 0;
    while (runtime.time < stop)
      target = min ([runtime.next_hits runtime.nested_clocks.next stop]);
      if (! isempty (paths))
        runtime.event_memory.guard_ids = ob_active_guards (runtime, paths);
      endif
      runtime = ob_runtime_engine ('step', runtime, target);
      if (runtime.time < target)
        crossings += 1;
        if (crossings > 1000)
          error ('ob_run: adaptive control event limit exceeded; possible chattering');
        endif
      else
        crossings = 0;
      endif
      stamps{end+1} = [runtime.event_memory.times; runtime.time];
      samples{end+1} = [runtime.event_memory.values; runtime.current];
    endwhile
  endfor
  result = ob_runtime_result (runtime, vertcat (stamps{:}), vertcat (samples{:}), options, []);
endfunction
