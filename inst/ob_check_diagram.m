function report = ob_check_diagram (model)
  % OB_CHECK_DIAGRAM  Check a fixed-shape diagram before simulation.
  %   report = ob_check_diagram (model)
  % Returns flat block paths, dimensions, clocks and dependency order.
  % Rejects direct algebraic cycles even if the numerical solver could
  % solve them. Uses the static shape rules of the C exporter.
  % Example: report = ob_check_diagram (ob_multirate_example ());
  [flat, map, paths] = ob_compile_model (model);
  [order, edges] = ob_execution_order (flat, false);
  shapes = ob_c_shapes (flat, order, edges, paths);
  report = struct ('paths', {paths}, 'shapes', {shapes}, 'order', order, ...
                   'sample_times', flat.sample_times, 'signal_map', {map});
endfunction
