function plan = ob_native_plan (model)
  % Lower a flat, continuous model to the vector ABI of __ob_rk4_native__.
  % The supported blocks have one scalar output and keep their original
  % IDs. No subsystem expansion or proxy allocation is needed.
  try
    ob_validate_model (model, true);
  catch err
    error ('ob_native:Unsupported', 'ob_native: %s', err.message);
  end_try_catch
  blocks = model.blocks;
  n = numel (blocks);
  if (n == 0 || ! strcmp (ob_execution_mode (model), 'virtual'))
    error ('ob_native:Unsupported', 'ob_native: expected a nonempty flat model with virtual execution');
  endif
  % Opcode order is shared with the native kernel. The first three
  % opcodes carry parameters, the remaining ones use only their inputs.
  kinds = {'Constant', 'Integrator', 'Gain', 'Sum', 'Scope', 'Time', 'Product'};
  [supported, op] = ismember ({blocks.type}, kinds);
  bad = find (! supported, 1);
  if (! isempty (bad))
    error ('ob_native:Unsupported', 'ob_native: unsupported %s', ob_block_label (blocks, bad));
  endif
  arg = zeros (n, 1);
  for id = find (op <= 3)
    value = blocks(id).value;
    if (! isa (value, 'double') || ! isscalar (value) || issparse (value) ...
        || ! isreal (value) || ! isfinite (value))
      error ('ob_native:Unsupported', 'ob_native: %s requires a finite real full double scalar', ...
             ob_block_label (blocks, id));
    endif
    arg(id) = value;
  endfor
  % Validation excludes clocks on these block types. The standard graph
  % sort cuts only integrator dependencies here and rejects algebraic loops.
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
endfunction
