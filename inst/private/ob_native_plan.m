function plan = ob_native_plan (model)
  % Virtual boundaries use the same flattening and numbered port mapping
  % as ob_run. Flat models without Inports already have kernel indices.
  map = [];
  holds = [];
  try
    if (! strcmp (ob_execution_mode (model), 'virtual'))
      error ('Expected virtual execution at the root');
    endif
    if (any (ismember ({model.blocks.type}, {'Subsystem', 'Inport'})))
      [model, map] = ob_compile_model (model);
      holds = model.major_holds;
    else
      ob_validate_model (model, true);
    endif
  catch err
    error ('ob_native:Unsupported', 'ob_native: %s', err.message);
  end_try_catch
  blocks = model.blocks;
  n = numel (blocks);
  if (n == 0)
    error ('ob_native:Unsupported', 'ob_native: expected a nonempty diagram');
  endif
  % Opcode order is shared with the native kernel. A private major-step
  % hold is a Rate Transition sampled at every scheduler boundary.
  kinds = {'Constant', 'Integrator', 'Gain', 'Sum', 'Scope', 'Time', 'Product', ...
           'Unit Delay', 'Discrete Integrator', 'Rate Transition'};
  [supported, op] = ismember ({blocks.type}, kinds);
  % Inports and Outports are identity operations on the flattened graph.
  % Top-level Inports have become External Input and remain unsupported.
  ports = ismember ({blocks.type}, {'Inport', 'Outport'});
  supported &= ! arrayfun (@ob_is_stop, reshape (blocks, 1, []));
  for id = find (ports)
    spec = blocks(id).value;
    if (numel (spec) == 3)
      ob_check_port_shape (spec(1), spec(2:3), [1 1]);
    endif
  endfor
  op(ports) = 5;
  op(holds) = 11;
  supported(ports) = true;
  bad = find (! supported, 1);
  if (! isempty (bad))
    error ('ob_native:Unsupported', 'ob_native: unsupported %s', ob_block_label (blocks, bad));
  endif
  arg = zeros (n, 1);
  for id = find (op <= 3 | op >= 8)
    value = blocks(id).value;
    if (! isa (value, 'double') || ! isscalar (value) || issparse (value) ...
        || ! isreal (value) || ! isfinite (value))
      error ('ob_native:Unsupported', 'ob_native: %s requires a finite real full double scalar', ...
             ob_block_label (blocks, id));
    endif
    arg(id) = value;
  endfor
  % Delayed inputs can form feedback paths. Rate transitions sample
  % the current input, so their direct dependencies must stay ordered.
  try
    [order, edges] = ob_execution_order (model);
  catch err
    error ('ob_native:Unsupported', 'ob_native: %s', err.message);
  end_try_catch
  % Edges are sorted by target, then input port. Validation guarantees
  % contiguous ports, with exactly two for Sum and Product.
  a = b = zeros (n, 1);
  if (! isempty (edges))
    target = edges(:, 2);
    first = [true; target(2:end) != target(1:end-1)];
    a(target(first)) = edges(first, 1);
    b(target(! first)) = edges(! first, 1);
  endif
  plan = struct ('op', double (op(:)), 'arg', arg, 'a', a, 'b', b, 'order', order(:));
  plan.signal_map = map;
  plan.rates = [];
  if (any (op >= 8))
    rates = ob_sample_times (model);
    plan.rates = rates(:);
  endif
endfunction
