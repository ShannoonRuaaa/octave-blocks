function [result, info] = ob_run_logged (model, t, ids, engine = 'interpreted', stride = 1, options = struct ())
  % Simulate a model and retain only selected scalar outputs.
  %
  %   [result, info] = ob_run_logged (model, t, ids, engine, stride, options)
  %
  % Inputs:
  %   model   An ob_run model. The native subset is described in RUNTIME.md.
  %   t       Strictly increasing finite output times.
  %   ids     Root indices (port 1), or a vector of structs with path
  %           (block index vector) and port (positive integer) fields.
  %   engine  'interpreted' (default), 'native' (requires mkoctfile and C++)
  %           or 'auto' to try native and fall back for unsupported models.
  %   stride  Keep samples 1, 1 + stride, ... without changing solver steps.
  %   options ob_run solver settings. Both engines support RK4 and ode45.
  %           Only the interpreter supports ode15s and zero crossings.
  %
  % Outputs:
  %   result  t (column), ids (row) and values (one double column per ID).
  %   info    engine, plan_reused, build_time (seconds) and integration_steps.
  %
  % Example:
  %   log = ob_run_logged (ob_oscillator (), 0:0.01:20, [1 2], 'native', 5);
  %   plot (log.t, log.values);
  if (! isnumeric (t) || ! isreal (t) || ! isvector (t) || isempty (t))
    error ('ob_native:InvalidTime', 'Expected a nonempty vector of real times');
  endif
  t = full (double (t(:)));
  dt = diff (t);
  if (any (! isfinite (t)) || any (! isfinite (dt) | dt <= 0))
    error ('ob_native:InvalidTime', 'Times must be finite and strictly increasing');
  endif
  if (! isstruct (model) || ! isscalar (model) || ! isfield (model, 'blocks') ...
      || ! isvector (ids) || isempty (ids))
    error ('ob_native:InvalidSelection', 'Select one or more valid root block indices');
  endif
  if (isstruct (ids) && all (isfield (ids, {'path', 'port'})))
    ids = reshape (ids, 1, []);
    for k = 1:numel (ids)
      path = ids(k).path;
      port = ids(k).port;
      if (! isnumeric (path) || ! isreal (path) || ! isvector (path) || isempty (path) ...
          || any (! isfinite (path) | path < 1 | path != fix (path)) ...
          || ! isnumeric (port) || ! isreal (port) || ! isscalar (port) ...
          || ! isfinite (port) || port < 1 || port != fix (port))
        error ('ob_native:InvalidSelection', 'Expected positive integer path indices and port');
      endif
      ids(k).path = full (double (path(:)'));
      ids(k).port = full (double (port));
    endfor
  elseif (isnumeric (ids) && isreal (ids) && all (isfinite (ids) & ids == fix (ids) ...
          & ids >= 1 & ids <= numel (model.blocks)))
    ids = full (double (ids(:)'));
  else
    error ('ob_native:InvalidSelection', 'Expected block indices or path and port selectors');
  endif
  if (! isnumeric (stride) || ! isreal (stride) || ! isscalar (stride) ...
      || ! isfinite (stride) || stride < 1 || stride != fix (stride))
    error ('ob_native:InvalidStride', 'Stride must be a positive integer');
  endif
  stride = min (numel (t), full (double (stride)));
  info = struct ('engine', engine, 'plan_reused', false, 'build_time', 0, 'integration_steps', 0);
  adaptive = false;
  if (nargin >= 6)
    options = ob_solver_options (options);
    if (! isequal (options.accelerate, false) || isfield (options, 'translate_functions'))
      error ('ob_native:InvalidEngine', 'Choose the engine with the engine argument');
    endif
    adaptive = strcmp (options.solver, 'ode45');
    if (strcmp (engine, 'native'))
      if (strcmp (options.solver, 'ode15s') || options.zero_crossings)
        error ('ob_native:Unsupported', 'Native execution supports RK4 and ode45 without event localization');
      endif
      if (adaptive && ! (isa (options.reltol, 'double') && isa (options.abstol, 'double') ...
                         && isa (options.maxstep, 'double')))
        error ('ob_native:Unsupported', 'Native ode45 requires double solver settings');
      endif
    endif
  endif
  info.structure_reused = false;
  if (ob_has_stop (model))
    error ('ob_native:Unsupported', 'ob_run_logged does not end a run early; use ob_run for a model with a Stop Simulation block');
  endif
  if (ischar (engine) && strcmp (engine, 'auto'))
    try
      [result, info] = ob_run_logged (model, t, ids, 'native', stride, options);
      return;
    catch err
      if (! any (strcmp (err.identifier, {'ob_native:Unsupported', 'ob_native:BuildFailed'})))
        rethrow (err);
      endif
      engine = info.engine = 'interpreted';
    end_try_catch
  endif
  if (ischar (engine) && strcmp (engine, 'native'))
    [p, info.plan_reused, info.structure_reused] = cached_plan (model);
    slots = signal_slots (ids, p.signal_map, numel (model.blocks));
    % Resolve the private module once per loaded copy of this function.
    persistent kernel
    if (isempty (kernel))
      info.build_time = ob_native_load ();
      kernel = @__ob_rk4_native__;
    endif
    extra = {};
    if (adaptive)
      extra = {full([options.reltol options.abstol options.maxstep])};
    elseif (nargin >= 6 && isfinite (options.maxstep))
      extra = {full(double(options.maxstep))};
    endif
    if (! isempty (p.rates))
      if (isempty (extra)), extra = {[]}; endif
      extra{2} = p.rates;
    endif
    [values, info.integration_steps] = kernel (t, p.op, p.arg, p.a, p.b, p.order, slots, stride, extra{:});
  elseif (ischar (engine) && strcmp (engine, 'interpreted'))
    [values, info.integration_steps] = simulate (model, t, ids, stride, options);
  else
    error ('ob_native:InvalidEngine', 'Choose interpreted, native or auto');
  endif
  if (stride > 1), t = t(1:stride:end); endif
  result = struct ('t', t, 'ids', ids, 'values', values);
endfunction

function [p, reused, shared] = cached_plan (model)
  % Retain one plan. Compare the complete binary stream, including types,
  % dimensions and signs of zeros, before skipping model validation.
  persistent previous plan skeleton tunable
  key = save ('-binary', '-', 'model');
  reused = ! isempty (previous) && strcmp (previous, key);
  shared = reused;
  if (reused)
    p = plan;
    return;
  endif
  if (! isempty (tunable) && strcmp (skeleton, structure_key (model, tunable)))
    p = plan;
    p.arg(tunable) = [model.blocks(tunable).value];
    shared = true;
  else
    p = ob_native_plan (model);
    tunable = [];
    if (isempty (p.signal_map)), tunable = find (p.op <= 3); endif
    skeleton = structure_key (model, tunable);
  endif
  previous = key;
  plan = p;
endfunction

function key = structure_key (model, indices)
  % Only scalar Constant, Integrator and Gain arguments can change. Every
  % other field, including rates, edges and block types, stays in the key.
  key = '';
  if (isempty (indices) || ! isstruct (model.blocks) ...
      || numel (model.blocks) < indices(end) || ! isfield (model.blocks, 'value'))
    return;
  endif
  for id = indices(:)'
    x = model.blocks(id).value;
    if (! isa (x, 'double') || ! isscalar (x) || issparse (x) || ! isreal (x) || ! isfinite (x))
      return;
    endif
  endfor
  [model.blocks(indices).value] = deal ([]);
  key = save ('-binary', '-', 'model');
endfunction

function slots = signal_slots (ids, map, count)
  if (! isstruct (ids))
    if (isempty (map)), slots = ids; return; endif
    roots = zeros (1, count);
    for item = map
      if (numel (item.path) == 1 && ! isempty (item.outputs))
        roots(item.path) = item.outputs(1);
      endif
    endfor
    slots = roots(ids);
  else
    slots = zeros (1, numel (ids));
    for j = 1:numel (ids)
      path = ids(j).path;
      port = ids(j).port;
      if (isempty (map))
        if (numel (path) == 1 && path <= count && port == 1), slots(j) = path; endif
      else
        for item = map
          if (isequal (item.path, path) && port <= numel (item.outputs))
            slots(j) = item.outputs(port);
            break;
          endif
        endfor
      endif
    endfor
  endif
  if (any (! slots))
    error ('ob_native:InvalidSelection', 'Selected path or output port is unavailable');
  endif
endfunction

function [values, steps] = simulate (model, t, ids, stride, options)
  runtime = ob_runtime_init (model, t(1), options);
  slots = signal_slots (ids, runtime.signal_map, numel (model.blocks));
  values = zeros (ceil (numel (t) / stride), numel (ids));
  fresh = false; memo = []; next = 1; row = 0;
  for i = 1:numel (t)
    if (i > 1)
      [runtime, fresh, memo] = ob_runtime_engine ('owned-step', runtime, t(i), fresh, memo);
    endif
    if (i == next)
      row += 1;
      for j = 1:numel (slots)
        x = runtime.current{slots(j)};
        if (! isnumeric (x) || ! isreal (x) || ! isscalar (x))
          error ('ob_native:InvalidSignal', 'Selected channel %d must have a real numeric scalar output', j);
        endif
        values(row, j) = x;
      endfor
      next += stride;
    endif
  endfor
  steps = runtime.integration_steps;
endfunction
