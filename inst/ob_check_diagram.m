function [report, dimensions, inputs] = ob_check_diagram (model, path = [])
  % OB_CHECK_DIAGRAM  Check a fixed-shape diagram before simulation.
  %   report = ob_check_diagram (model)
  %   [report, dimensions] = ob_check_diagram (model, path)
  %   [report, dimensions, inputs] = ob_check_diagram (model, path)
  % INPUTS gives incoming signal dimensions in destination port order.
  % A cell array of paths returns matching cell arrays from one compilation.
  % PATH is a row of block indices from the root to the selected block.
  % DIMENSIONS has one [rows columns] row per output of that block.
  % Returns block paths, dimensions, clocks and dependency order. Each
  % conditional core has a child report at children{core_id}, with paths
  % relative to the subsystem. Core shapes [0 0] have no numeric value.
  % Use the signal_map outputs for dimensions of individual output ports.
  % Rejects direct algebraic cycles even if the numerical solver could
  % solve them. Uses the static shape rules of the C exporter.
  % Example: report = ob_check_diagram (ob_multirate_example ());
  [unit.flat, unit.signal_map, unit.paths] = ob_compile_model (model);
  [unit.order, unit.edges, unit.stateful] = ob_execution_order (unit.flat, false);
  types = {unit.flat.blocks.type};
  if (any (ismember (types, {'Conditional Subsystem', 'Multiple Function'})))
    unit = ob_c_conditional_unit (model, {}, 'ob_', true, unit);
  else
    unit.shapes = ob_c_shapes (unit.flat, unit.order, unit.edges, unit.paths);
    unit.children = cell (1, numel (types));
  endif
  report = diagram_report (unit);
  if (iscell (path))
    dimensions = inputs = cell (size (path));
    for k = 1:numel (path)
      [dimensions{k}, inputs{k}] = query_ports (model, report, path{k}, nargout >= 3);
    endfor
  else
    [dimensions, inputs] = query_ports (model, report, path, nargout >= 3);
  endif
endfunction

function [dimensions, inputs] = query_ports (model, report, path, include_inputs)
  dimensions = zeros (0, 2);
  inputs = zeros (0, 2);
  if (! isempty (path))
    validateattributes (path, {'numeric'}, {'row','real','finite','positive','integer'});
    path = double (path);
    dimensions = port_dimensions (report, path);
    if (include_inputs)
      parent = path(1:end-1);
      edges = ob_edges (ob_model_at (model, parent));
      incoming = edges(edges(:,3) == path(end), :);
      for k = 1:rows (incoming)
        source = port_dimensions (report, [parent incoming(k,1)]);
        inputs(incoming(k,4),:) = source(incoming(k,2),:);
      endfor
    endif
  endif
endfunction

function dimensions = port_dimensions (report, path)
  % Virtual subsystem paths are already in the local signal map. A
  % conditional core owns a separate map and ends in a synthetic zero.
  for item = report.signal_map
    if (isequal (item.path, path))
      dimensions = reshape ([report.shapes{item.outputs}], 2, [])';
      return;
    endif
  endfor
  for id = find (! cellfun (@isempty, report.children))
    prefix = report.paths{id}(1:end-1);
    n = numel (prefix);
    if (numel (path) > n && isequal (path(1:n), prefix))
      dimensions = port_dimensions (report.children{id}, path(n+1:end));
      return;
    endif
  endfor
  error ('octave_blocks:UnknownBlockPath', 'No block at path %s', mat2str (path));
endfunction

function report = diagram_report (unit)
  report = struct ('paths', {unit.paths}, 'shapes', {unit.shapes}, 'order', unit.order, ...
                   'sample_times', unit.flat.sample_times, 'signal_map', {unit.signal_map});
  report.children = cell (size (unit.children));
  for id = find (! cellfun (@isempty, unit.children))
    report.children{id} = diagram_report (unit.children{id});
  endfor
endfunction
