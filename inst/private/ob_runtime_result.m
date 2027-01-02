function result = ob_runtime_result (runtime, t, values, options, fallback)
  % Shared result layout for requested output grids and accepted solver hits.
  result = struct ('t', t(:), 'values', {values}, 'order', runtime.order, ...
                  'solver', options.solver, 'solver_options', options, ...
                  'integration_steps', runtime.integration_steps);
  result.flat_values = values;
  result.signal_map = runtime.signal_map;
  result.block_paths = runtime.block_paths;
  result.compiled_model = runtime.model;
  result.inputs = runtime.model.inputs;
  result.sample_hits = runtime.sample_hits;
  result.sample_times = runtime.rates;
  result.events = runtime.events;
  result.values = ob_root_values (values, runtime.signal_map, runtime.root_block_count);
  result.accelerated = false;
  result.accelerate_fallback = fallback;
  if (isfield (runtime, 'stops'))
    % The Stop Simulation block that ended the run, or [].
    [~, result.stop_path] = ob_stop_requested (runtime);
    result.stop_time = runtime.time;
  endif
endfunction
