function result = ob_simulink_mesh45 (model, span, options, bound)
  % Advance to each discrete hit without imposing an output grid on ode45.
  runtime = ob_runtime_engine ('init', model, span(1), options);
  finish = span(end);
  runtime.event_memory.mesh_bound = bound;
  runtime.event_memory.adaptive = struct ('align_hits', true);
  stamps = {runtime.time};
  samples = {runtime.current};
  spacing = min ([runtime.rates(runtime.explicit,1); Inf]);
  margin = min (spacing/16, 8*eps(1)*max ([realmin() abs(span)]));
  while (runtime.time < finish)
    target = min ([runtime.next_hits finish]);
    if (finish-target <= margin), target = finish; endif
    runtime = ob_runtime_engine ('step', runtime, target);
    stamps{end+1} = [runtime.event_memory.times; target];
    samples{end+1} = [runtime.event_memory.values; runtime.current];
  endwhile
  times = vertcat (stamps{:});
  values = vertcat (samples{:});
  result = ob_runtime_result (runtime, times, values, options, []);
endfunction
