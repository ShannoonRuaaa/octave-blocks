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
  for port = ob_continuous_input_ports (runtime.model, runtime.edges, sampled)
    signal = runtime.model.inputs{port};
    knots = [knots; signal.t(:)];
  endfor
  knots = unique ([knots(knots > span(1) & knots < span(end)); span(end)]);
  nested = [runtime.nested_clocks.rate];
  spacing = min ([runtime.rates(runtime.explicit,1); nested(1:2:end)'; Inf]);
  margin = min (spacing/16, 8*eps(1)*max ([realmin() abs(span)]));
  for stop = knots(:)'
    crossings = 0;
    while (runtime.time < stop)
      target = min ([runtime.next_hits runtime.nested_clocks.next stop]);
      if (stop == span(end) && stop - target <= margin), target = stop; endif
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
