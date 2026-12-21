function state = ob_conditional_output_shapes (model, state, inputs, descriptor)
  % At a body's first evaluation, before it first executes, find the shapes
  % of the ports whose initial output is scalar, so that the held initial
  % output already has the port's width: Simulink expands a scalar
  % InitialOutput to the port dimensions at compile time
  % (simulink-multioutput-reference.json, enabled_vector).  Static shape
  % propagation with the current input shapes (ob_expand_initial_outputs,
  % the rule the C exporters use) settles every port whose path has no
  % block of unknown result shape. Leave other shapes unresolved until
  % the first real execution. Probing a disabled body can call arbitrary
  % user Functions and consume state even if its result is discarded.
  state.shapes_probed = true;
  ports = descriptor.input_ports;
  if (numel (inputs) < ports), return; endif
  shapes = cell (1, ports);
  for port = 1:ports
    if (isnumeric (inputs{port}) || islogical (inputs{port})), shapes{port} = size (inputs{port}); endif
  endfor
  if (! ob_conditional_may_widen (model, shapes))
    % Scalar data through blocks with scalar values: every port is scalar.
    state.output_shaped(:) = true;
    return;
  endif
  [unused, static] = ob_expand_initial_outputs (model, shapes);
  for output = 1:numel (descriptor.output_ids)
    port = descriptor.output_ports(output);
    if (! state.output_shaped(port) && port <= numel (static) && ! isempty (static{port}))
      state = expand (state, port, static{port});
    endif
  endfor
endfunction

function state = expand (state, port, shape)
  % Broadcast a scalar initial (and still initial held) output to SHAPE.
  if (isscalar (state.initial_outputs{port}) && ! isequal (shape, [1 1]))
    state.initial_outputs{port} = repmat (state.initial_outputs{port}, shape);
    if (isscalar (state.outputs{port}))
      state.outputs{port} = repmat (state.outputs{port}, shape);
    endif
  endif
  state.output_shaped(port) = true;
endfunction
