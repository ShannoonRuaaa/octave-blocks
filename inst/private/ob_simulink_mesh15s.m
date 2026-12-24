function result = ob_simulink_mesh15s (model, span, options, bound)
  % IDA restarts at scheduled hits. Evaluate each accepted interior
  % point with the preceding discrete state, then commit the hit once.
  runtime = ob_runtime_engine ('init', model, span(1), options);
  runtime.event_memory.mesh_bound = bound;
  stamps = {runtime.time};
  samples = {runtime.current};
  knots = [];
  for input = runtime.model.inputs(:)'
    knots = [knots; input{1}.t(:)];
  endfor
  knots = unique ([knots(knots > span(1) & knots < span(end)); span(end)]);
  for stop = knots(:)'
    while (runtime.time < stop)
      target = min ([runtime.next_hits runtime.nested_clocks.next stop]);
      runtime = ob_runtime_engine ('step', runtime, target);
      stamps{end+1} = [runtime.event_memory.times; runtime.time];
      samples{end+1} = [runtime.event_memory.values; runtime.current];
    endwhile
  endfor
  result = ob_runtime_result (runtime, vertcat (stamps{:}), vertcat (samples{:}), options, []);
endfunction
