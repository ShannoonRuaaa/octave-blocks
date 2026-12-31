function [code, generated, summary, meta] = ob_engine_program (model, compiled, plan, options, build = struct (), graph = [])
  % Program for the precompiled engine (accelerate = 'engine').
  %
  %   [code, generated, summary, meta] = ob_engine_program (model, compiled, plan, options, build)
  %
  % model     the model passed to ob_accelerate (unused beyond the plan; kept
  %           for symmetry with generate)
  % compiled  struct (flat, signal_map, paths) from ob_compile_model
  % plan      ob_accelerate_plan's plan (exporter, ids, names, translations)
  % options   normalized solver options
  % build     optional struct: t (output times), scale (Transport Delay
  %           capacity scale, default 1), external_shapes (struct array
  %           id/shape of the plan's user Functions, from ob_accelerate_shapes;
  %           required when plan.ids is not empty) and libm_rule (default true;
  %           test-only false disables the constant-libm refusal R9 and the
  %           translated-power refusal R12)
  %
  % code is the MEX input described in ob_engine_source (program format 2:
  % header, ops, pool, init, cont, steps, ode, clocks, clock_times, close,
  % inherited, holds, resets, inputs, delays, delay_time, delay_shortest,
  % ext, ext_args, names, vm, folds);
  % generated holds the shapes, offsets and sample times that ob_accelerate's
  % result assembly needs (the same fields as the per-model export's);
  % summary lists the opcodes, function ids, VM ops and VM C calls used
  % (coverage tests); meta
  % holds delay_capacity (the Transport Delay history capacities, as the
  % per-model ob_delay_capacity table; empty without delays) and
  % delay_shortest (the shortest delay, empty without delays), calls (plan
  % ids and names: the host order of the user Functions), translated (the
  % ids of the blocks translate_functions computes in C) and, per fold row,
  % fold_blocks (the translated block's id), fold_names (its function name)
  % and fold_locations (its path, for R13).  User Functions
  % (plan.ids, Function blocks without a C mapping) are evaluated by Octave
  % through the engine's host call (E_EXTERNAL records, the ext, ext_args
  % and names tables), with the output shapes of build.external_shapes, as
  % ob_codegen's external_shapes.  A block of plan.translations whose output
  % and inputs are 1x1 (ob_codegen split_translations) is computed from its
  % translated C expression instead (an E_TRANSLATED record: postfix code in
  % vm, the host call for a NaN or Inf value; see vm_parse).  The capacities are
  % ob_codegen delay_info's for record times build.t and capacity scale
  % build.scale; histories over 2^28 bytes raise ob_codegen:CapacityExceeded
  % with ob_codegen's message (ob_accelerate words it as for accelerate =
  % true).
  %
  % The program mirrors ob_codegen's flat export: the same front end
  % (ob_execution_order, ob_c_adjacency, ob_c_shapes), the same value and
  % state offsets (stateful blocks of ob_execution_order and Rate
  % Transitions, in id order), one record per block in execution order,
  % the initial states in stateful id order (a Limited Integrator's clipped
  % initial condition), the Integrators and Limited Integrators in id order,
  % the Step times in id order, the clocks (blocks with a positive sample
  % period) in id order, the inherited Unit Delays and Discrete Integrators,
  % the Rate Transitions with period 0 (major-step holds marked) and the
  % resettable Limited Integrators in id order, the root input tables
  % (one per port, External Input blocks read them), and the Transport
  % Delays in id order (not stateful: a history instead of a state).
  % Every pool value is the block's own double, which the per-model C
  % prints with %.17g (exact, -0 kept; an infinite Limited Integrator bound
  % is HUGE_VAL there).
  %
  % Models outside the subset raise octave_blocks:accelerate_unsupported
  % with the prefix "ob_accelerate: model is outside the accelerate='engine'
  % subset: " (a block with an empty output included: every record writes
  % at least one value).  Errors of the shared front end (algebraic loops, shapes,
  % Function mappings) are raised as they are; ob_accelerate converts them
  % exactly as for accelerate = true.
  %
  % Constant-libm rule: the per-model C knows Constant, Step, Saturation,
  % ... parameters at compile time, and GCC may evaluate a C library call
  % on a constant operand itself (with MPFR, correctly rounded), where the
  % engine calls the library at run time; the results can differ in the
  % last bit.  Each value is classified S (constant), P (constant on some
  % control path of the per-model C) or D (depends on time on every path),
  % and a model where sin, cos, tan, asin, acos, atan, sinh, cosh, tanh,
  % exp, log or log10 reads an S or P value, or power, atan2 or hypot has
  % an S or P operand, is refused.  Every state-like output is P: on the
  % initialization path (ob_model_init_inputs) every state is the literal
  % initial condition from a static table, and GCC may inline ob_eval there
  % and fold the call (whether it does depends on the model and its
  % schedule, so it cannot be predicted from the program).  That covers
  % Integrator, Unit Delay and Discrete Integrator (explicit or inherited),
  % Rate Transition (its initial output on paths without a hit) and Limited
  % Integrator outputs (the clipped initial condition, or a literal bound).
  % External Input outputs are P as well: the knot table is static, and the
  % sample is a table literal for a single knot, before the first knot,
  % after the last one (or 0 under zero_after) and at every zoh hold; and so
  % are Transport Delay outputs: the static initial output while the
  % history is empty or before start + T.
  % Only Time, user Function outputs (computed by Octave at run time) and
  % what depends on them on every path is D: the output times are a
  % run-time argument of the per-model MEX file.  Time is P, though, in a
  % model with a Step or a root input table: a literal time reaches ob_eval
  % there (the Step's left && time == T branch, Step and knot split ends,
  % the one-knot and zero_after comparisons), and GCC threads ob_eval along
  % such a branch (a fuzzer model stored the folded tanh (T)).  sqrt, fabs, floor,
  % ceil, round, sign, negation, the arithmetic operators, min, max, sum
  % and vec are exact, so folding them cannot change a result.
  %
  % Translated expressions are classified node by node (translated_record):
  % a literal is S, an input has its source's class, the exact operations
  % keep their operands' class (sign selects literals), and sin ... log10, atan2 and hypot on a
  % node that is not D are refused (R9).  For ob_tr_pow the translated-power
  % rule applies: GCC expands pow (x, c) for a visible c in -1, 0, 1, 2 and
  % folds pow (1, y), which the library does not match, so an exponent that
  % is not D and may be one of those, or a base that is not D and may be 1
  % with a D exponent, is refused (R12); the values a non-D output may have
  % (kset, the constant sets K of doc/CODEGEN.md) decide it.  A power of two
  % non-D operands must be exact for every pair of their values
  % (exact_power; otherwise R9): each pair is a fold row that the engine
  % checks against its C library before it runs (status 11, R13).
  persistent delay_capacity
  if (isempty (delay_capacity)), delay_capacity = @ob_c_delay_capacity; endif
  build = build_options (build);
  flat = compiled.flat;
  paths = compiled.paths;
  if (strcmp (plan.exporter, 'typed'))
    refuse (['conditional subsystems, multiple-output Functions, zero_crossings = true and ' ...
             'continuous controls need the typed exporter, which the engine does not cover yet']);
  endif
  % Format 2 retains the original tags. The extended fixed-step tags
  % use 10 + the order of the method, leaving the legacy range alone.
  if (strcmp (options.solver,'rk4'))
    solver = 0;
  elseif (strcmp (options.solver,'ode45'))
    solver = 1;
  elseif (isfield (options,'fixed_step_codegen') && options.fixed_step_codegen ...
          && any (strcmp (options.solver, {'ode1','ode2','ode3','ode5'})))
    solver = 10 + str2double (options.solver(4));
  else
    refuse (['solver ' options.solver ' is not supported (rk4 and ode45 only)']);
  endif
  if (isempty (graph))
    [order, edges, stateful] = ob_execution_order (flat);
  else
    order = graph.order;
    edges = graph.edges;
    stateful = graph.stateful;
  endif
  types = {flat.blocks.type};
  if (isfield (flat, 'simulink_ode4') && flat.simulink_ode4 ...
      && (! isempty (flat.inputs) || any (ismember (types, {'Limited Integrator', 'Transport Delay', 'Step'}))))
    refuse ('Simulink ode4 stage or history semantics require the per-model accelerator');
  endif
  n = numel (types);
  known = {'Constant', 'Time', 'Step', 'Gain', 'Product', 'Sum', 'Saturation', 'Dead Zone', ...
           'Switch', 'Function', 'Integrator', 'Scope', 'Inport', 'Outport', 'Unit Delay', ...
           'Discrete Integrator', 'Rate Transition', 'Limited Integrator', 'External Input', ...
           'Transport Delay'};
  outside = find (! lookup (sort (known), types, 'b'), 1);
  if (! isempty (outside))
    refuse ('block %s type %s is not supported yet', location (paths, outside), types{outside});
  endif
  % Root input tables (ob_c_input_lines' static branch), one per port, and
  % each port's offset in the eval's input buffer (ob_codegen).
  inputs = {};
  if (isfield (flat, 'inputs')), inputs = flat.inputs; endif
  input_sizes = cellfun (@(signal) prod (signal.shape), inputs);
  input_offsets = cumsum ([0 input_sizes(1:end-1)]);
  if (! isfield (flat, 'sample_times')), flat.sample_times = zeros (n, 2); endif
  if (! isfield (flat, 'major_holds')), flat.major_holds = []; endif
  rates = flat.sample_times;
  explicit = find (rates(:, 1)' > 0);
  % Explicit sample times exist only on Unit Delay, Discrete Integrator and
  % Rate Transition blocks (ob_sample_times); conditional subsystems took
  % the typed exporter above.
  kinds = {'Unit Delay', 'Discrete Integrator', 'Rate Transition'};
  outside = explicit(find (! lookup (sort (kinds), types(explicit), 'b'), 1));
  if (! isempty (outside))
    refuse ('block %s type %s with an explicit sample time is not supported yet', location (paths, outside), ...
            types{outside});
  endif
  sources = ob_c_adjacency (n, edges);
  % User Functions (ob_codegen build_externals): the host evaluates the
  % plan's Function blocks without a C mapping, in plan order, with the
  % output shapes of the interpreted initialization.
  external = struct ('ids', zeros (1, 0), 'shapes', {{}});
  for item = reshape (build.external_shapes, 1, [])
    external.ids(end+1) = item.id;
    external.shapes{end+1} = double (item.shape);
  endfor
  [shapes, expressions] = ob_c_shapes (flat, order, edges, paths, sources, external);
  % translate_functions (ob_codegen split_translations): a candidate is
  % computed in C only when its output and every input are 1x1; any other
  % keeps the host call.
  translated = zeros (1, 0); translated_text = {};
  candidates = struct ('id', {}, 'expression', {});
  if (isfield (plan, 'translations')), candidates = plan.translations; endif
  for item = reshape (candidates, 1, [])
    host = find (external.ids == item.id, 1);
    if (isempty (host) || ! isequal (external.shapes{host}, [1 1]) ...
        || ! all (cellfun (@(shape) isequal (shape, [1 1]), shapes(sources{item.id}))))
      continue;
    endif
    translated(end+1) = item.id;
    translated_text{end+1} = item.expression;
  endfor
  % ob_codegen: Rate Transitions hold a state; a Transport Delay would not.
  stateful |= strcmp (types, 'Rate Transition');
  stateful(strcmp (types, 'Transport Delay')) = false;
  sizes = cellfun (@prod, shapes);
  offsets = cumsum ([0 sizes(1:end-1)]);
  state_offsets = zeros (1, n); state_size = 0;
  for id = find (stateful)
    state_offsets(id) = state_size; state_size += sizes(id);
  endfor
  value_count = sum (sizes);
  limit = 2^27;
  if (value_count > limit)
    refuse ('the model has %d signal values, more than the engine''s limit of %d', value_count, limit);
  endif
  % Every record writes at least one value: a block with an empty output
  % (a user Function returning an empty matrix, and the blocks it feeds)
  % is refused, the first in execution order (R14).
  empty = order(find (sizes(order) == 0, 1));
  if (! isempty (empty))
    refuse ('block %s (%s) has an empty %dx%d output; the engine needs signals with at least one element', ...
            location (paths, empty), types{empty}, shapes{empty}(1), shapes{empty}(2));
  endif
  limited = find (strcmp (types, 'Limited Integrator'));
  delays = find (strcmp (types, 'Transport Delay'));
  parameters = cell (1, n);
  for id = [limited delays]
    parameters{id} = ob_block_parameters (flat.blocks(id));
  endfor
  % Transport Delay histories (ob_codegen delay_info): the capacities from
  % the output times, scaled by build.scale and four times larger for
  % ode45 (accepted interior points), the same 2^28-byte limit and error.
  delay_table = zeros (7, 0); delay_time = zeros (1, 0); delay_shortest = zeros (1, 0);
  capacity = [];
  if (! isempty (delays))
    count = numel (delays);
    delay_time = zeros (1, count);
    widths = zeros (1, count);
    for k = 1:count
      delay_time(k) = parameters{delays(k)}.delay;
      widths(k) = sizes(delays(k));
    endfor
    adaptive = strcmp (options.solver, 'ode45');
    capacity = build.scale * (1 + 3 * adaptive) ...
               * delay_capacity (delay_time, build.t, rates(explicit, 1), ...
                                      numel (find (strcmp (types, 'Step'))), inputs);
    bytes = sum (capacity .* (8 * widths + 9) + 8 * (floor (capacity / 2) + 1));
    if (bytes > 2^28)
      error ('ob_codegen:CapacityExceeded', 'ob_codegen: Transport Delay histories need %.0f MB for this output grid; use a coarser grid or interpreted simulation', ...
             bytes / 2^20);
    endif
    delay_shortest = min (delay_time);
  endif

  % Classes: 0 S (static constant), 1 P (constant on some path), 2 D.
  % kset{id}: the values a non-D output may have where it is constant
  % (the translated-power rule's constant sets K); known(id) is false when
  % they are not known.
  S = 0; P = 1; D = 2;
  cls = D * ones (1, n);
  origin = zeros (1, n);
  % Time is constant on some path of the per-model C when a literal time
  % reaches ob_eval: a Step's (left && time == T) branch and its split ends
  % (time = T), and an input table's knots (one-knot and zero_after
  % comparisons, knot split ends such as the first knot).  GCC may thread
  % ob_eval along such a path and fold a C library call on time there, so
  % Time is then P, from the first Step or External Input block (the Time
  % block itself for an input table no block reads).
  time_origin = find (strcmp (types, 'Step') | strcmp (types, 'External Input'), 1);
  if (isempty (time_origin) && ! isempty (inputs)), time_origin = -1; endif
  kset = cell (1, n);
  known = false (1, n);
  % translate_functions: the expression VM (vm, 2 x L {op, arg}) and the
  % verified constant powers (folds, 4 x F {fn, a, b, expected}).
  vm = zeros (2, 0);
  folds = zeros (4, 0);
  fold_blocks = zeros (1, 0);
  vm_ops = zeros (1, 0); vm_calls = zeros (1, 0);
  pool = cell (1, 3 * n + 1);
  pool_count = 0; pool_size = 0;
  ops = zeros (10, n);
  bounds = -ones (1, n);
  unary_ids = zeros (1, 0); binary_ids = zeros (1, 0); reduce_ids = zeros (1, 0);
  for k = 1:numel (order)
    id = order(k);
    src = sources{id};
    o = offsets(id); count = sizes(id); block = flat.blocks(id);
    switch (block.type)
      case 'Constant'
        ops(:, k) = record (1, o, count, add_pool (block.value(:)'));
        cls(id) = S; origin(id) = id;
        constants (id, block.value);
      case 'Time'
        ops(:, k) = record (2, o, 1);
        if (! isempty (time_origin))
          % P (a literal time on some path; K unknown).
          cls(id) = P; origin(id) = time_origin;
          if (time_origin < 0), origin(id) = id; endif
        endif
      case 'Step'
        endpoint = isfield (flat, 'step_endpoint') && flat.step_endpoint;
        ops(:, k) = record (3, o, 1, add_pool (block.value(1:3)(:)'), endpoint);
        cls(id) = P; origin(id) = id;
        constants (id, block.value(2:3));
      case {'Integrator', 'Unit Delay', 'Discrete Integrator'}
        ops(:, k) = record (4, o, count, state_offsets(id));
        % P: the literal initial condition on the initialization path.
        cls(id) = P; origin(id) = id;
        constants (id, block.value);
      case 'Rate Transition'
        % The input at its hits, else the held state (initially literal).
        ops(:, k) = record (13, o, count, id - 1, state_offsets(id), offsets(src(1)));
        cls(id) = P; origin(id) = id;
        % K: the initial output, and the input's values where it is
        % constant (unknown when those are).
        constants (id, block.value);
        if (cls(src(1)) != D)
          if (known(src(1))), kset{id} = unique_bits ([kset{id} kset{src(1)}]);
          else known(id) = false; kset{id} = []; endif
        endif
      case 'Limited Integrator'
        % lo<id> then hi<id>, each broadcast to the state shape.
        params = parameters{id};
        lo = params.lower .* ones (size (params.initial));
        hi = params.upper .* ones (size (params.initial));
        bounds(id) = add_pool ([lo(:)' hi(:)']);
        ops(:, k) = record (14, o, count, state_offsets(id), bounds(id));
        cls(id) = P; origin(id) = id;
        % K: the initial condition (also clipped) and the bounds.
        clipped = min (max (params.initial, lo), hi);
        constants (id, [params.initial(:)' clipped(:)' lo(:)' hi(:)']);
      case 'External Input'
        % The eval's input buffer (ob_read_inputs).  P: a static knot
        % table, constant for a single knot, before the first knot, after
        % the last one and under zero_after.
        ops(:, k) = record (15, o, count, input_offsets(block.value));
        cls(id) = P; origin(id) = id;
        signal = inputs{block.value};
        table_values = double (signal.values(:)');
        if (isfield (signal, 'zero_after') && signal.zero_after), table_values(end+1) = 0; endif
        constants (id, table_values);
      case 'Transport Delay'
        % ob_delay_output.  P: the literal initial output while the
        % history is empty or before start + T.
        ops(:, k) = record (16, o, count, find (delays == id) - 1);
        cls(id) = P; origin(id) = id;
        constants (id, parameters{id}.initial);
      case {'Scope', 'Inport', 'Outport'}
        ops(:, k) = record (5, o, count, offsets(src(1)));
        inherit (id, src(1));
        kset{id} = kset{src(1)}; known(id) = known(src(1));
      case 'Gain'
        ops(:, k) = record (6, o, count, 0, add_pool (block.value(:)'), size (block.value), ...
                            offsets(src(1)), shapes{src(1)});
        inherit (id, src(1));
      case 'Product'
        ops(:, k) = record (6, o, count, 1, offsets(src(1)), shapes{src(1)}, ...
                            offsets(src(2)), shapes{src(2)});
        arithmetic (id, src(1:2));
      case 'Sum'
        ops(:, k) = binary_record (1, id, src);
        arithmetic (id, src(1:2));
      case {'Saturation', 'Dead Zone'}
        opcode = 9 + strcmp (block.type, 'Dead Zone');
        ops(:, k) = record (opcode, o, count, offsets(src(1)), add_pool (block.value(1:2)(:)'));
        selection (id, src(1));
      case 'Switch'
        ops(:, k) = record (11, o, count, offsets(src(1)), offsets(src(2)), ...
                            control_mode (shapes{src(2)}, shapes{id}), offsets(src(3)), ...
                            add_pool (block.value(1)));
        if (all (cls(src(1:3)) == S))
          cls(id) = S; origin(id) = src(1);
        elseif (cls(src(1)) != D || cls(src(3)) != D)
          cls(id) = P; origin(id) = first_constant (src([1 3]));
        endif
      case 'Function'
        host = find (external.ids == id, 1);
        slot = find (translated == id, 1);
        if (! isempty (slot))
          % translate_functions: the expression VM, with the host call for
          % a nonfinite value (ob_codegen's translated block).
          translated_record (host, translated_text{slot});
        elseif (! isempty (host))
          % A user Function: the host calls the Octave function (D: its
          % value is computed at run time on every path).
          ops(:, k) = record (17, o, count, host - 1);
          cls(id) = D;
        else
          function_record ();
        endif
    endswitch
  endfor
  % Initial states (ob_model_init_inputs: memcpy from p<id>, stateful id order).
  init = zeros (3, 0);
  initial_pool = -ones (1, n);
  for id = find (stateful)
    if (strcmp (types{id}, 'Limited Integrator'))
      value = parameters{id}.initial;
    else
      value = flat.blocks(id).value;
    endif
    initial_pool(id) = add_pool (value(:)');
    init(:, end+1) = [state_offsets(id); sizes(id); initial_pool(id)];
  endfor
  % Resettable Limited Integrators (ob_codegen reset_lines, id order).
  modes = {'rising', 'falling', 'either', 'level', 'level hold'};
  resettable = limited(cellfun (@(p) ! strcmp (p.reset, 'none'), parameters(limited)));
  resets = zeros (5, 0);
  for id = resettable
    resets(:, end+1) = [offsets(sources{id}(2)); find(strcmp (parameters{id}.reset, modes)); ...
                        state_offsets(id); sizes(id); initial_pool(id)];
  endfor
  % Continuous states (ob_codegen's 'continuous' list, id order; the
  % adaptive_info entries: limited, level reset, bounds).
  cont = zeros (8, 0);
  for id = find (strcmp (types, 'Integrator') | strcmp (types, 'Limited Integrator'))
    entry = [state_offsets(id); sizes(id); offsets(sources{id}(1)); offsets(id); 0; 0; -1; -1];
    if (strcmp (types{id}, 'Limited Integrator'))
      entry(5) = 1;
      entry(6) = any (strcmp (parameters{id}.reset, {'level', 'level hold'}));
      reset = find (resettable == id, 1);
      if (! isempty (reset)), entry(7) = reset - 1; endif
      entry(8) = bounds(id);
    endif
    cont(:, end+1) = entry;
  endfor
  steps = zeros (1, 0);
  for id = find (strcmp (types, 'Step'))
    steps(end+1) = flat.blocks(id).value(1);
  endfor
  % Clocks (ob_c_schedule_lines; the gateway's tick rows), inherited
  % discrete states and Rate Transitions with period 0.
  clocks = zeros (5, 0);
  for id = explicit
    clocks(:, end+1) = state_record (id);
  endfor
  clock_times = rates(explicit, :)';
  bound = zeros (1, 0);
  if (! isempty (explicit))
    % The ob_time_close bound, printed with %.17g (an exact round trip).
    bound = min (rates(explicit, 1)) / 16;
  endif
  inherited = zeros (5, 0);
  for id = find ((strcmp (types, 'Unit Delay') | strcmp (types, 'Discrete Integrator')) & rates(:, 1)' == 0)
    inherited(:, end+1) = state_record (id);
  endfor
  holds = zeros (2, 0);
  for id = find (strcmp (types, 'Rate Transition') & rates(:, 1)' == 0)
    holds(:, end+1) = [id - 1; any(flat.major_holds == id)];
  endfor
  % Input tables {t_pool rows v_pool components linear zero_after repeat
  % step_pool}, the values row-major as ob_input_v<port>.  A repeating
  % table has its own branches in the emitted ob_read_inputs and
  % ob_next_input_boundary (zoh rows, no zero_after).
  input_table = zeros (8, 0);
  for port = 1:numel (inputs)
    signal = inputs{port};
    repeat = isfield (signal, 'repeat_step');
    linear = ! repeat && strcmp (signal.method, 'linear');
    zero_after = ! repeat && isfield (signal, 'zero_after') && signal.zero_after;
    t_pool = add_pool (double (signal.t(:)'));
    v_pool = add_pool (double (reshape (signal.values', 1, [])));
    step_pool = -1;
    if (repeat), step_pool = add_pool (double (signal.repeat_step)); endif
    input_table(:, end+1) = [t_pool; numel(signal.t); v_pool; input_sizes(port); linear; ...
                             zero_after; repeat; step_pool];
  endfor
  % Transport Delays {width input_width source_offset capacity initial_pool
  % sample_offset value_offset}, id order; a scalar initial output is
  % repeated to the width (ob_delay_initial).
  sample_offset = 0; value_offset = 0;
  for k = 1:numel (delays)
    id = delays(k); source = sources{id}(1);
    initial = parameters{id}.initial;
    if (isscalar (initial)), initial = repmat (initial, sizes(id), 1); endif
    delay_table(:, end+1) = [sizes(id); sizes(source); offsets(source); capacity(k); ...
                             add_pool(initial(:)'); sample_offset; value_offset];
    sample_offset += capacity(k);
    value_offset += capacity(k) * sizes(id);
  endfor
  % User Functions (ob_codegen external_declarations, host order = plan
  % order): {block arity rows cols} with the output shape, each argument's
  % {value offset rows cols} (the block's sources in port order), and the
  % function names.
  ext = zeros (4, 0); ext_args = zeros (3, 0); ext_names = cell (1, 0);
  for k = 1:numel (external.ids)
    id = external.ids(k);
    src = reshape (sources{id}, 1, []);
    ext(:, end+1) = [id - 1; numel(src); external.shapes{k}(1); external.shapes{k}(2)];
    for s = src
      ext_args(:, end+1) = [offsets(s); shapes{s}(1); shapes{s}(2)];
    endfor
    ext_names{end+1} = flat.blocks(id).name;
  endfor
  code = struct ('header', int32 ([2 solver value_count state_size n]), 'ops', int32 (ops), ...
                 'pool', double ([pool{1:pool_count}]), 'init', int32 (init), ...
                 'cont', int32 (cont), 'steps', double (steps), ...
                 'ode', double ([double(options.reltol) double(options.abstol) double(options.maxstep)]), ...
                 'clocks', int32 (clocks), 'clock_times', double (reshape (clock_times, 2, [])), ...
                 'close', double (bound), 'inherited', int32 (inherited), 'holds', int32 (holds), ...
                 'resets', int32 (resets), 'inputs', int32 (input_table), ...
                 'delays', int32 (delay_table), 'delay_time', double (delay_time), ...
                 'delay_shortest', double (delay_shortest), 'ext', int32 (ext), ...
                 'ext_args', int32 (ext_args), 'names', {ext_names}, 'vm', int32 (vm), ...
                 'folds', double (folds));
  if (isempty (code.pool)), code.pool = zeros (1, 0); endif
  generated = struct ('shapes', {shapes}, 'offsets', offsets, 'sample_times', flat.sample_times);
  if (isargout (3))
    summary = struct ('ops', unique (ops(1, :)), 'unary', unique (unary_ids), ...
                      'binary', unique (binary_ids), 'reduce', unique (reduce_ids), ...
                      'vm', unique (vm_ops), 'vm_calls', unique (vm_calls));
  endif
  locations = arrayfun (@(id) location (paths, id), fold_blocks, 'uniformoutput', false);
  meta = struct ('delay_capacity', capacity, 'delay_shortest', delay_shortest, ...
                 'calls', struct ('ids', plan.ids, 'names', {plan.names}), ...
                 'translated', translated, 'fold_blocks', fold_blocks, ...
                 'fold_names', {arrayfun(@(id) flat.blocks(id).name, fold_blocks, 'uniformoutput', false)}, ...
                 'fold_locations', {locations});

  function constants (id, values)
    % K of a block output: the given values (every element, as a row).
    kset{id} = unique_bits (double (values(:)'));
    known(id) = true;
  endfunction

  function translated_record (host, text)
    % E_TRANSLATED [18 o 1 host vm_start vm_length]: the translated C
    % expression as postfix VM code (R11 when it is outside the VM's
    % grammar), classified node by node: the constant-libm rule (R9) for
    % sin ... log10, atan2 and hypot on non-D operands, and the
    % translated-power rule (R12) and exact folds (fold rows, else R9) for
    % ob_tr_pow.  The output's class and K are the root node's.
    [code_vm, literal, depth] = vm_parse (text);
    if (isempty (code_vm) || depth > 256)
      refuse ('Function ''%s'' (block %s) was translated to the C expression %s, which the engine does not implement', ...
              block.name, location (paths, id), text);
    endif
    stack = struct ('cls', {}, 'k', {}, 'known', {}, 'origin', {});
    for q = 1:columns (code_vm)
      op = code_vm(1, q); arg = code_vm(2, q);
      vm_ops(end+1) = op;
      switch (op)
        case 1                                           % LIT
          stack(end+1) = node (S, literal(q), true, id);
          code_vm(2, q) = add_pool (literal(q));
        case 2                                           % IN
          if (arg >= numel (src))
            refuse ('Function ''%s'' (block %s) was translated to the C expression %s, which the engine does not implement', ...
                    block.name, location (paths, id), text);
          endif
          s = src(arg + 1);
          stack(end+1) = node (cls(s), kset{s}, known(s) && cls(s) != D, origin(s));
        case {3, 4, 5, 6, 10, 11}                        % + - * / min max
          b = stack(end); a = stack(end-1); stack(end-1:end) = [];
          stack(end+1) = arithmetic_node (op, a, b);
        case 7                                           % NEG
          a = stack(end);
          if (a.cls == S), stack(end) = node (S, -a.k, true, a.origin);
          else stack(end) = node (a.cls, [], false, a.origin); endif
        case 8                                           % CALL1
          vm_calls(end+1) = arg;
          a = stack(end);
          if (arg <= 12)
            if (a.cls != D), libm (a.origin); endif
            stack(end) = node (D, [], false, 0);
          elseif (a.cls == S)
            stack(end) = node (S, exact_call (arg, a.k), true, a.origin);
          elseif (arg == 18)
            stack(end) = node (P, [], false, id);  % sign selects literals
          else
            stack(end) = node (a.cls, [], false, a.origin);
          endif
        case {12, 13}                                    % hypot atan2
          b = stack(end); a = stack(end-1); stack(end-1:end) = [];
          if (a.cls != D), libm (a.origin);
          elseif (b.cls != D), libm (b.origin); endif
          stack(end+1) = node (D, [], false, 0);
        case 9                                           % POW
          b = stack(end); a = stack(end-1); stack(end-1:end) = [];
          stack(end+1) = power_node (a, b);
      endswitch
    endfor
    start = columns (vm);
    vm = [vm code_vm];
    ops(:, k) = record (18, o, 1, host - 1, start, columns (code_vm));
    root = stack(end);
    cls(id) = root.cls; origin(id) = root.origin;
    if (root.cls == S && ! (root.known && isscalar (root.k) && isfinite (root.k)))
      % A literal nonfinite value: the host computes the output.
      cls(id) = P; origin(id) = id;
    endif
    if (cls(id) == S), kset{id} = root.k; known(id) = true; endif
    if (cls(id) != D && origin(id) == 0), origin(id) = id; endif
  endfunction

  function item = node (c, values, is_known, from)
    item = struct ('cls', c, 'k', values, 'known', is_known, 'origin', from);
  endfunction

  function item = arithmetic_node (op, a, b)
    % + - * / (exact IEEE operations: S if both are S, P if both are not
    % D) and min, max (S if both are S, P if either is not D).
    if (a.cls == S && b.cls == S)
      item = node (S, exact_binary (op, a.k, b.k), true, a.origin);
    elseif ((op <= 6 && a.cls != D && b.cls != D) || (op >= 10 && (a.cls != D || b.cls != D)))
      from = a.origin;
      if (a.cls == D), from = b.origin; endif
      item = node (P, [], false, from);
    else
      item = node (D, [], false, 0);
    endif
  endfunction

  function item = power_node (a, b)
    % ob_tr_pow (the translated-power rule, doc/CODEGEN.md): GCC expands
    % pow (x, c) for a visible constant c in -1, 0, 1, 2 and folds
    % pow (1, y), which the C library does not match bit for bit; a pair
    % of constants must be exact (a fold row the engine verifies).
    if (b.cls != D && (! b.known || any (b.k == -1 | b.k == 0 | b.k == 1 | b.k == 2)))
      power_rule ('the exponent may be -1, 0, 1 or 2');
    endif
    if (a.cls != D && b.cls == D && (! a.known || any (a.k == 1)))
      power_rule ('the base may be 1 and the exponent is not constant');
    endif
    value = [];
    if (a.cls != D && b.cls != D)
      if (! a.known || ! b.known || numel (a.k) * numel (b.k) > 4096)
        libm (a.origin);
      else
        for c = a.k
          for e = b.k
            [exact, expected] = exact_power (c, e);
            if (! exact)
              libm (a.origin);
              continue;
            endif
            row = [1; c; e; expected];
            value(end+1) = expected;
            bits = typecast (row, 'uint64');
            seen = false;
            for j = 1:columns (folds)
              seen = seen || isequal (typecast (folds(:, j), 'uint64'), bits);
            endfor
            if (! seen)
              folds(:, end+1) = row;
              fold_blocks(end+1) = id;
            endif
          endfor
        endfor
      endif
    endif
    if (a.cls == S && b.cls == S && isscalar (value))
      item = node (S, value, true, a.origin);
    elseif (a.cls != D && b.cls != D)
      item = node (P, [], false, a.origin);
    else
      item = node (D, [], false, 0);
    endif
  endfunction

  function libm (from)
    constant_libm (block.name, id, from);
  endfunction

  function power_rule (what)
    if (! build.libm_rule), return; endif
    refuse (['Function ''%s'' (block %s) raises to a power in its translated C where %s at ' ...
             'compile time in the per-model C; GCC may then replace the C library call by an ' ...
             'expansion that the library does not match, so the engine could differ from ' ...
             'accelerate=true in the last bit (translated-power rule; translate_functions = ' ...
             'false avoids it)'], block.name, location (paths, id), what);
  endfunction

  function offset = add_pool (values)
    % Pool offset of values (a row of doubles) appended to the pool.
    offset = pool_size;
    pool_count += 1;
    pool{pool_count} = double (values);
    pool_size += numel (values);
  endfunction

  function r = state_record (id)
    % {block, kind, state offset, count, source value offset}.
    r = [id - 1; find(strcmp (types{id}, kinds)) - 1; state_offsets(id); sizes(id); ...
         offsets(sources{id}(1))];
  endfunction

  function inherit (id, source)
    cls(id) = cls(source); origin(id) = origin(source);
  endfunction

  function arithmetic (id, inputs)
    % Exact arithmetic of two operands: S if both are S, P if both are
    % constant on some path, else D.
    if (all (cls(inputs) == S))
      cls(id) = S; origin(id) = origin(inputs(1));
    elseif (all (cls(inputs) != D))
      cls(id) = P; origin(id) = first_constant (inputs);
    endif
  endfunction

  function selection (id, source)
    % Literal branch results (Saturation and Dead Zone limits, sign): S for
    % an S input, otherwise constant on some path.
    if (cls(source) == S)
      cls(id) = S; origin(id) = origin(source);
    else
      cls(id) = P; origin(id) = id;
    endif
  endfunction

  function block = first_constant (inputs)
    % The origin of the first input that is constant on some path.
    block = origin(inputs(find (cls(inputs) != D, 1)));
  endfunction

  function r = binary_record (fn, id, src)
    rows = shapes{id}(1);
    r = record (7, offsets(id), sizes(id), fn, rows, offsets(src(1)), ...
                input_mode (shapes{src(1)}, shapes{id}), offsets(src(2)), ...
                input_mode (shapes{src(2)}, shapes{id}));
  endfunction

  function function_record ()
    % A builtin Function through the C expression ob_c_function gave it
    % (ob_c_shapes): an unknown expression means the emitters have changed.
    name = block.name;
    expression = expressions{id};
    if (isempty (expression))
      switch (name)
        case 'vec'
          ops(:, k) = record (5, o, count, offsets(src(1)));
          inherit (id, src(1));
          kset{id} = kset{src(1)}; known(id) = known(src(1));
        case {'sum', 'min', 'max'}
          kind = find (strcmp (name, {'sum', 'min', 'max'}));
          input = shapes{src(1)};
          width = ob_c_unary_shape (name, input)(2);
          ops(:, k) = record (12, o, width, kind, offsets(src(1)), prod (input) / width);
          reduce_ids(end+1) = kind;
          inherit (id, src(1));
        otherwise
          unknown_expression ('''''');
      endswitch
      return;
    endif
    unary = {'sin(INPUT_A)', 'cos(INPUT_A)', 'tan(INPUT_A)', 'asin(INPUT_A)', 'acos(INPUT_A)', ...
             'atan(INPUT_A)', 'sinh(INPUT_A)', 'cosh(INPUT_A)', 'tanh(INPUT_A)', 'exp(INPUT_A)', ...
             'log(INPUT_A)', 'log10(INPUT_A)', 'sqrt(INPUT_A)', 'fabs(INPUT_A)', 'floor(INPUT_A)', ...
             'ceil(INPUT_A)', 'round(INPUT_A)', ...
             '(isnan(INPUT_A) ? NAN : (double)((INPUT_A > 0.0) - (INPUT_A < 0.0)))', '(-INPUT_A)', ...
             '(INPUT_A == 0.0 ? 0.0 : sqrt(INPUT_A))'};
    binary = {'(INPUT_A + INPUT_B)', '(INPUT_A - INPUT_B)', '(INPUT_A * INPUT_B)', ...
              '(INPUT_A / INPUT_B)', 'pow(INPUT_A, INPUT_B)', 'atan2(INPUT_A, INPUT_B)', ...
              'hypot(INPUT_A, INPUT_B)', '(INPUT_B < INPUT_A ? INPUT_B : INPUT_A)', ...
              '(INPUT_B > INPUT_A ? INPUT_B : INPUT_A)', ...
              '(INPUT_A == 0.0 && INPUT_B == 0.0 ? 0.0 : atan2(INPUT_A, INPUT_B))'};
    fn = find (strcmp (expression, unary), 1);
    if (! isempty (fn) && numel (src) == 1)
      ops(:, k) = record (8, o, count, fn, offsets(src(1)));
      unary_ids(end+1) = fn;
      if (fn <= 12)
        if (cls(src(1)) != D)
          constant_libm (name, id, origin(src(1)));
          inherit (id, src(1));
        endif
      elseif (fn == 18)
        selection (id, src(1));
      else
        inherit (id, src(1));
      endif
      return;
    endif
    fn = find (strcmp (expression, binary), 1);
    if (! isempty (fn) && numel (src) == 2)
      ops(:, k) = binary_record (fn, id, src);
      binary_ids(end+1) = fn;
      if ((fn >= 5 && fn <= 7) || fn == 10)
        if (any (cls(src(1:2)) != D))
          constant_libm (name, id, first_constant (src(1:2)));
          arithmetic (id, src(1:2));
        endif
      elseif (fn >= 8)
        % min, max: a constant operand may be selected on some path.
        if (all (cls(src(1:2)) == S))
          cls(id) = S; origin(id) = origin(src(1));
        elseif (any (cls(src(1:2)) != D))
          cls(id) = P; origin(id) = first_constant (src(1:2));
        endif
      else
        arithmetic (id, src(1:2));
      endif
      return;
    endif
    unknown_expression (expression);
  endfunction

  function unknown_expression (expression)
    refuse ('Function ''%s'' (block %s) maps to the C expression %s, which the engine does not implement', ...
            block.name, location (paths, id), expression);
  endfunction

  function constant_libm (name, id, from)
    if (! build.libm_rule), return; endif
    refuse (['Function ''%s'' (block %s) would call the C library on a value that is constant ' ...
             'at compile time, or constant on some paths, in the per-model C (from block %s); ' ...
             'GCC may evaluate that call itself, so the engine could differ from ' ...
             'accelerate=true in the last bit (constant-libm rule)'], ...
            name, location (paths, id), location (paths, from));
  endfunction
endfunction

function [code, literal, depth] = vm_parse (text)
  % Postfix VM code of a translated C expression (ob_function_translate's
  % grammar: fully parenthesized (A op B) and (-A), %.17g literals,
  % ob_in[k], sin ... round (A), the sign template with three identical
  % operands, atan2 and ob_tr_pow, ob_tr_min, ob_tr_max, ob_tr_hypot (A,
  % B)): code is 2 x L {op, arg} in the C operands' left-to-right order,
  % literal the value of each LIT column (NaN elsewhere) and depth the
  % largest stack depth.  Empty code when the text is outside the grammar
  % or a literal does not round-trip with %.17g.  VM ops: 1 LIT, 2 IN k,
  % 3 ADD, 4 SUB, 5 MUL, 6 DIV, 7 NEG, 8 CALL1 fn (1..18: sin cos tan asin
  % acos atan sinh cosh tanh exp log log10 sqrt fabs floor ceil round
  % sign), 9 POW (ob_tr_pow), 10 MIN, 11 MAX, 12 HYPOT, 13 ATAN2.
  code = zeros (2, 0); literal = zeros (1, 0); depth = 0;
  try
    [code, literal, p, ok] = vm_node (text, 1, 0);
  catch
    ok = false;
  end_try_catch
  if (! ok || p != numel (text) + 1)
    code = zeros (2, 0); literal = zeros (1, 0);
    return;
  endif
  % Literal and input push, unary ops preserve depth, binary ops pop one.
  effect = [1 1 -1 -1 -1 -1 0 0 -1 -1 -1 -1 -1];
  depth = max (cumsum (effect(code(1,:))));
endfunction

function [code, literal, p, ok] = vm_node (text, p, depth)
  code = zeros (2, 0); literal = zeros (1, 0); ok = false;
  if (depth > 200 || p > numel (text)), return; endif
  head = text(p:min (numel (text), p + 40));
  calls = {'sin', 'cos', 'tan', 'asin', 'acos', 'atan', 'sinh', 'cosh', 'tanh', 'exp', 'log', ...
           'log10', 'sqrt', 'fabs', 'floor', 'ceil', 'round'};
  pairs = {'ob_tr_pow', 'ob_tr_min', 'ob_tr_max', 'ob_tr_hypot', 'atan2'};
  if (strncmp (head, 'ob_in[', 6))
    m = regexp (head, '^ob_in\[(0|[1-9]\d{0,5})\]', 'tokens', 'once');
    if (isempty (m)), return; endif
    code = [2; str2double(m{1})]; literal = NaN;
    p += 7 + numel (m{1}); ok = true;
  elseif (any (head(1) == '0123456789'))
    token = regexp (head, '^\d+(\.\d+)?(e[+-]\d+)?', 'match', 'once');
    value = str2double (token);
    printed = sprintf ('%.17g', value);
    if (! isfinite (value) || ! (strcmp (printed, token) ...
        || (strcmp ([printed '.0'], token) && ! isempty (regexp (printed, '^\d+$', 'once')))))
      return;
    endif
    code = [1; 0]; literal = value;
    p += numel (token); ok = true;
  elseif (strncmp (head, '(isnan(', 7))
    % (isnan(E) ? NAN : (double)((E > 0.0) - (E < 0.0))), E three times.
    [code, literal, q, ok] = vm_node (text, p + 7, depth + 1);
    if (! ok), return; endif
    operand = text(p+7:q-1);
    pieces = {') ? NAN : (double)((', ' > 0.0) - (', ' < 0.0)))'};
    p = q;
    for j = 1:3
      if (! strncmp (text(p:end), pieces{j}, numel (pieces{j}))), ok = false; return; endif
      p += numel (pieces{j});
      if (j < 3)
        if (! strncmp (text(p:end), operand, numel (operand))), ok = false; return; endif
        p += numel (operand);
      endif
    endfor
    code = [code [8; 18]]; literal = [literal NaN];
  elseif (strncmp (head, '(-', 2))
    [code, literal, p, ok] = vm_node (text, p + 2, depth + 1);
    if (! ok || p > numel (text) || text(p) != ')'), ok = false; return; endif
    code = [code [7; 0]]; literal = [literal NaN];
    p += 1;
  elseif (head(1) == '(')
    [a, la, p, ok] = vm_node (text, p + 1, depth + 1);
    if (! ok || p + 2 > numel (text) || text(p) != ' ' || text(p+2) != ' ' || ! any (text(p+1) == '+-*/'))
      ok = false; return;
    endif
    op = 2 + find (text(p+1) == '+-*/');
    [b, lb, p, ok] = vm_node (text, p + 3, depth + 1);
    if (! ok || p > numel (text) || text(p) != ')'), ok = false; return; endif
    code = [a b [op; 0]]; literal = [la lb NaN];
    p += 1;
  else
    name = regexp (head, '^[a-z_][a-z0-9_]*(?=\()', 'match', 'once');
    fn = find (strcmp (name, calls), 1);
    pair = find (strcmp (name, pairs), 1);
    if (isempty (name) || (isempty (fn) && isempty (pair))), return; endif
    p += numel (name) + 1;
    [a, la, p, ok] = vm_node (text, p, depth + 1);
    if (! ok), return; endif
    if (! isempty (fn))
      if (p > numel (text) || text(p) != ')'), ok = false; return; endif
      code = [a [8; fn]]; literal = [la NaN];
    else
      if (! strncmp (text(p:end), ', ', 2)), ok = false; return; endif
      [b, lb, p, ok] = vm_node (text, p + 2, depth + 1);
      if (! ok || p > numel (text) || text(p) != ')'), ok = false; return; endif
      code = [a b [8 + pair; 0]]; literal = [la lb NaN];
    endif
    p += 1;
  endif
endfunction

function value = exact_binary (op, a, b)
  % + - * / and the translated min and max (NaN for a NaN operand, else
  % the C comparison): IEEE operations, the same double in Octave and C.
  switch (op)
    case 3, value = a + b;
    case 4, value = a - b;
    case 5, value = a * b;
    case 6, value = a / b;
    case 10
      if (isnan (a) || isnan (b)), value = NaN; elseif (b < a), value = b; else value = a; endif
    otherwise
      if (isnan (a) || isnan (b)), value = NaN; elseif (b > a), value = b; else value = a; endif
  endswitch
endfunction

function value = exact_call (fn, x)
  % sqrt fabs floor ceil round sign (CALL1 13..18): correctly rounded or
  % exact, the same double in Octave and C (round: half away from zero).
  switch (fn)
    case 13, value = sqrt (x);
    case 14, value = abs (x);
    case 15, value = floor (x);
    case 16, value = ceil (x);
    case 17, value = round (x);
    otherwise
      if (isnan (x)), value = NaN; else value = double (x > 0) - double (x < 0); endif
  endswitch
  if (! isreal (value)), value = NaN; endif
endfunction

function [exact, value] = exact_power (c, k)
  % Whether pow (c, k) is provably exact (doc/CODEGEN.md, exact folds):
  % k an integer with |k| <= 2147483646 outside -1, 0, 1, 2, c not NaN,
  % and c = +-0 or +-Inf (C99 Annex F), or c = s*m*2^e (m odd) with k >= 3
  % and m^k < 2^53, or k <= -2 and m = 1, the exact value a finite normal
  % double.  value is that exact value.
  exact = false; value = NaN;
  if (isnan (c) || ! isfinite (k) || k != fix (k) || abs (k) > 2147483646 || any (k == [-1 0 1 2]))
    return;
  endif
  odd = mod (k, 2) != 0;
  if (c == 0 || isinf (c))
    % pow (x, k) for an odd k keeps the sign of x (of 1/x for k < 0); an
    % even k gives the magnitude.
    value = c;
    if (k < 0), value = 1 / c; endif
    if (! odd), value = abs (value); endif
    exact = true;
    return;
  endif
  [f, e] = log2 (abs (c));
  m = f * 2^53; e -= 53;
  while (mod (m, 2) == 0)
    m /= 2; e += 1;
  endwhile
  if (k >= 3)
    power = 1;
    if (m != 1)
      for j = 1:k
        power *= m;
        if (power >= 2^53), return; endif
      endfor
    endif
  elseif (m == 1)
    power = 1;
  else
    return;
  endif
  magnitude = pow2 (power, e * k);
  if (! isfinite (magnitude) || magnitude < realmin)
    return;
  endif
  value = magnitude;
  if (c < 0 && odd), value = -magnitude; endif
  exact = true;
endfunction

function values = unique_bits (values)
  % The distinct doubles of a row (by bit pattern: -0 and 0 both kept).
  if (isempty (values)), values = zeros (1, 0); return; endif
  [unused, first] = unique (typecast (double (values(:)), 'uint64'), 'first');
  values = reshape (values(sort (first)), 1, []);
endfunction

function build = build_options (build)
  % Defaults of the optional build struct.
  defaults = struct ('t', [], 'scale', 1, 'external_shapes', [], 'libm_rule', true);
  for name = fieldnames (build)'
    defaults.(name{1}) = build.(name{1});
  endfor
  build = defaults;
endfunction

function r = record (varargin)
  % One 10-field op record; shapes expand to two fields.
  values = [varargin{:}];
  r = zeros (10, 1);
  r(1:numel (values)) = values;
endfunction

function mode = input_mode (shape, output_shape)
  % ob_codegen input_expression: same shape, scalar, column or row broadcast.
  if (isequal (shape, output_shape)), mode = 0;
  elseif (prod (shape) == 1), mode = 1;
  elseif (shape(1) != 1), mode = 2;
  else mode = 3; endif
endfunction

function mode = control_mode (shape, output_shape)
  % A Switch control is scalar or has the data shape (ob_c_shapes).
  if (isequal (shape, output_shape)), mode = 0;
  else mode = 1; endif
endfunction

function text = location (paths, id)
  text = sprintf ('%d/', paths{id});
  text(end) = [];
endfunction

function refuse (varargin)
  error ('octave_blocks:accelerate_unsupported', '%s', ...
         ['ob_accelerate: model is outside the accelerate=''engine'' subset: ' sprintf(varargin{:})]);
endfunction
