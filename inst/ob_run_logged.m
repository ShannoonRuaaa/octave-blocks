function [result, info] = ob_run_logged (model, t, ids, engine = 'interpreted', stride = 1)
  % Run fixed-step RK4 and retain only selected scalar outputs.
  %
  %   [result, info] = ob_run_logged (model, t, ids, engine, stride)
  %
  % Inputs:
  %   model   An ob_run model. The native subset is described in RUNTIME.md.
  %   t       Strictly increasing finite output times.
  %   ids     Root block indices. Log the first port in the given order.
  %   engine  'interpreted' (default) or 'native' (requires mkoctfile and C++).
  %   stride  Keep samples 1, 1 + stride, ... without changing solver steps.
  %
  % Outputs:
  %   result  t (column), ids (row) and values (one double column per ID).
  %   info    engine, plan_reused and build_time (seconds).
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
      || ! isnumeric (ids) || ! isreal (ids) || ! isvector (ids) || isempty (ids) ...
      || any (! isfinite (ids) | ids != fix (ids) | ids < 1 | ids > numel (model.blocks)))
    error ('ob_native:InvalidSelection', 'Select one or more valid root block indices');
  endif
  ids = full (double (ids(:)'));
  if (! isnumeric (stride) || ! isreal (stride) || ! isscalar (stride) ...
      || ! isfinite (stride) || stride < 1 || stride != fix (stride))
    error ('ob_native:InvalidStride', 'Stride must be a positive integer');
  endif
  stride = min (numel (t), full (double (stride)));
  info = struct ('engine', engine, 'plan_reused', false, 'build_time', 0);
  if (ischar (engine) && strcmp (engine, 'native'))
    [p, info.plan_reused] = cached_plan (model);
    info.build_time = ob_native_load ();
    values = __ob_rk4_native__ (t, p.op, p.arg, p.a, p.b, p.order, ids, stride);
  elseif (ischar (engine) && strcmp (engine, 'interpreted'))
    values = simulate (model, t, ids, stride);
  else
    error ('ob_native:InvalidEngine', 'Choose interpreted or native');
  endif
  result = struct ('t', t(1:stride:end), 'ids', ids, 'values', values);
endfunction

function [p, reused] = cached_plan (model)
  % Retain one plan. Compare the complete binary stream, including types,
  % dimensions and signs of zeros, before skipping model validation.
  persistent previous plan
  key = save ('-binary', '-', 'model');
  reused = ! isempty (previous) && strcmp (previous, key);
  if (! reused)
    p = ob_native_plan (model);
    previous = key;
    plan = p;
  else
    p = plan;
  endif
endfunction

function values = simulate (model, t, ids, stride)
  runtime = ob_runtime_init (model, t(1));
  slots = zeros (1, numel (model.blocks));
  for item = runtime.signal_map
    if (numel (item.path) == 1 && ! isempty (item.outputs))
      slots(item.path) = item.outputs(1);
    endif
  endfor
  slots = slots(ids);
  if (any (! slots))
    error ('ob_native:InvalidSelection', 'Selected block has no output');
  endif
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
          error ('ob_native:InvalidSignal', 'Block %d must have a real numeric scalar output', ids(j));
        endif
        values(row, j) = x;
      endfor
      next += stride;
    endif
  endfor
endfunction
