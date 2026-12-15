function result = ob_run (model, t, options = struct ())
  % Simulate a model and collect its outputs at the requested times.
  %
  %   result = ob_run (model, t, options)
  %   result = ob_run (model, t)
  %   result = ob_run (model)
  %
  % The run uses the same resumable scheduler exposed to host code
  % (ob_runtime_init, ob_runtime_step, ob_runtime_outputs), or, when
  % options.accelerate asks for it, compiled C through ob_accelerate.
  %
  % Inputs:
  %   model    Octave Blocks model struct (blocks, edges, optional inputs).
  %   t        Output times: a nonempty, strictly increasing, finite numeric
  %            vector (default 0:0.1:10).  The run starts at t(1).
  %   options  Optional scalar struct of solver settings; omitted fields
  %            take their defaults and unknown fields are an error:
  %     solver          'rk4' (default, fixed-step), 'ode45' or 'ode15s'.
  %     reltol          Relative tolerance of adaptive solvers (1e-6).
  %     abstol          Absolute tolerance of adaptive solvers (1e-9).
  %     maxstep         Largest internal step, positive or Inf (Inf); it
  %                     also bounds zero-crossing search segments.
  %     zero_crossings  true locates control-guard events (false).
  %     accelerate      false (default) interprets the model; true runs it
  %                     as compiled C (ob_accelerate) and raises an error if
  %                     that is impossible; 'auto' compiles when supported
  %                     and otherwise falls back to interpretation.
  %     translate_functions  true lets accelerated runs compile simple user
  %                     Functions to C instead of calling Octave (false);
  %                     see ob_accelerate.  No effect on interpreted runs;
  %                     anything but a scalar 0 or 1 raises
  %                     octave_blocks:InvalidOption.  solver_options holds
  %                     it only when it is true.
  %
  % Outputs:
  %   result  Struct with these fields:
  %     t                    Output times as a column vector.
  %     values               Cell array values{sample, block}: the first
  %                          output of each root block at each time.
  %     order                Execution order of the compiled (flat) blocks.
  %     solver               Name of the solver used.
  %     solver_options       Normalized options struct (the six fields
  %                          above, and translate_functions when true).
  %     integration_steps    Integration intervals taken, summed across
  %                          solver restarts.
  %     flat_values          Cell array of every compiled block's first
  %                          output, one row per output time.
  %     signal_map           Struct array mapping hierarchy paths to
  %                          flat_values columns (path, outputs).
  %     block_paths          Hierarchy path of each compiled block.
  %     compiled_model       The flattened model that was executed.
  %     inputs               Normalized external input tables
  %                          (see ob_input_signal).
  %     sample_hits          Cell row of discrete hit times for each
  %                          compiled block (empty for algebraic and
  %                          continuous blocks).
  %     sample_times         [period offset] row of each compiled block.
  %     events               Located zero-crossing events (empty unless
  %                          zero_crossings is true).
  %     accelerated          true when compiled C produced the result.
  %     accelerate_fallback  Empty, or, after accelerate = 'auto' fell back
  %                          to interpretation, a struct with the
  %                          identifier and message of the accelerator
  %                          error.
  %   Read signals with ob_scope_data (numeric traces) or ob_signal_values
  %   (cell samples of any output port and hierarchy path).
  %
  % Example:
  %   result = ob_run (ob_oscillator (), 0:0.1:10);
  %   plot (result.t, ob_scope_data (result, 4));
  %
  %   options = struct ('solver', 'ode45', 'reltol', 1e-8, 'maxstep', 0.2);
  %   result = ob_run (ob_oscillator (), [0 0.5 4 10], options);
  %
  % See also: ob_scope_data, ob_signal_values, ob_runtime_init,
  % ob_accelerate, ob_save_model.
  if (nargin < 2), t = 0:0.1:10; endif
  options = ob_solver_options (options);
  if (! isvector (t) || ! isnumeric (t) || ! isreal (t) || isempty (t) ...
      || any (! isfinite (t(:))) || any (diff (t(:)) <= 0))
    error ('ob_run: t must be a nonempty, strictly increasing numeric vector');
  endif
  t = double (t(:)');
  fallback = [];
  if (! isequal (options.accelerate, false))
    % Compiled C through a cached MEX build (ob_accelerate).  'auto' falls
    % back to interpretation only when the model is outside the C subset, no
    % compiler is available, or a Transport Delay history outgrows every
    % compiled capacity tried; other runtime failures of the C model are
    % errors (the interpreter would fail the same way).  The result records
    % whether it was accelerated and, after a fallback, why not
    % (accelerated, accelerate_fallback), so nothing is substituted silently.
    try
      result = ob_accelerate (model, t, options);
      return;
    catch err
      if (! strcmp (options.accelerate, 'auto') ...
          || ! any (strcmp (err.identifier, {'octave_blocks:accelerate_unsupported', ...
                                             'octave_blocks:accelerate_unavailable', ...
                                             'octave_blocks:accelerate_capacity'})))
        rethrow (err);
      endif
      fallback = struct ('identifier', err.identifier, 'message', err.message);
    end_try_catch
  endif
  runtime = ob_runtime_init (model, t(1), options);
  values = cell (numel (t), numel (runtime.model.blocks));
  values(1, :) = runtime.current;
  % ob_runtime_step's engine call, with this loop's guarantee that nothing
  % changes the context between steps: a step may then reuse the previous
  % output evaluation as its first RK4 stage, and the loop also passes back
  % an opaque memo of the step invariants (ob_runtime_engine advance).
  fresh = false; memo = [];
  for sample = 2:numel (t)
    [runtime, fresh, memo] = ob_runtime_engine ('owned-step', runtime, t(sample), fresh, memo);
    values(sample, :) = runtime.current;
  endfor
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
  result.values = ob_root_values (values, runtime.signal_map, numel (model.blocks));
  result.accelerated = false;
  result.accelerate_fallback = fallback;
endfunction
