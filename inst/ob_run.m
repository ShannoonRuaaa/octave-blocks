function [result, info] = ob_run (model, t, options = struct ())
  % Simulate a model and collect its outputs at the requested times.
  %
  %   result = ob_run (model, t, options)
  %   result = ob_run (model, t)
  %   result = ob_run (model)
  %   [result, info] = ob_run (...)
  %
  % The run uses the same resumable scheduler exposed to host code
  % (ob_runtime_init, ob_runtime_step, ob_runtime_outputs), or, when
  % options.accelerate asks for it, compiled C through ob_accelerate or a
  % generated Octave loop with bit-identical results.
  %
  % Inputs:
  %   model    Octave Blocks model struct (blocks, edges, optional inputs).
  %   t        Output times: a nonempty, strictly increasing, finite numeric
  %            vector (default 0:0.1:10).  The run starts at t(1).
  %   options  Optional scalar struct of solver settings; omitted fields
  %            take their defaults and unknown fields are an error:
  %     solver          'rk4' (default), 'ode1', 'ode2', 'ode3', 'ode5'
  %                     (fixed), 'ode23', 'ode45' or 'ode15s' (adaptive).
  %     reltol          Relative tolerance of adaptive solvers (1e-6).
  %     abstol          Absolute tolerance of adaptive solvers (1e-9).
  %     maxstep         Largest internal step, positive or Inf (Inf); it
  %                     also bounds zero-crossing search segments.
  %     zero_crossings  true locates control-guard events (false).
  %     accelerate      false (default) interprets the model; true runs it
  %                     as compiled C (ob_accelerate) and raises an error if
  %                     that is impossible; 'auto' compiles when supported
  %                     and otherwise falls back to interpretation.
  %                     'octave' (1.1.0, opt-in) runs the model in a
  %                     generated, cached model-specific Octave function
  %                     whose result is bit-identical to the interpreted
  %                     run (no compiler); models outside its subset are
  %                     interpreted, with the same result, and the second
  %                     output says why (see RUNTIME.md).  'engine' (1.1.0,
  %                     opt-in) runs the model like true, but in a
  %                     precompiled model-independent engine (one build per
  %                     installation, no per-model compile) whose result is
  %                     bit-identical to true's; models outside its subset
  %                     raise octave_blocks:accelerate_unsupported, as true
  %                     does (no fallback; see ob_accelerate).  Other values
  %                     raise octave_blocks:InvalidOption.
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
  %                          solver restarts. Includes accepted guard searches
  %                          without ODE states, excluding localization trials.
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
  %     stop_path, stop_time  Only for a model with a Stop Simulation block
  %                          (see SIMULINK_API.md): the path of the block
  %                          that ended the run, or [], and the final time.
  %                          The last row is then the time of the stop.
  %     events               Located zero-crossing events (empty unless
  %                          zero_crossings is true).
  %     accelerated          true when compiled C produced the result.
  %     accelerate_fallback  Empty, or, after accelerate = 'auto' fell back
  %                          to interpretation, a struct with the
  %                          identifier and message of the accelerator
  %                          error.  Always empty with accelerate =
  %                          'octave', whose results equal the interpreted
  %                          ones field for field (info reports the mode).
  %   info    (optional) How the run was made: mode ('interpreted', 'c',
  %           'octave' or 'engine'), function (generated function, MEX or
  %           engine name), reused
  %           (session cache hit), defined (the generated function was
  %           defined by this call), generate_time and run_time (seconds),
  %           reason (why the run was not accelerated, or ''), and, for
  %           accelerate = 'octave', inlined_functions and inlined_delays
  %           (indices into result.compiled_model.blocks of the Function
  %           blocks evaluated inline and of the Transport Delays whose
  %           histories the generated code holds itself; empty otherwise).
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
  %   [result, info] = ob_run (ob_oscillator (), 0:0.01:20, struct ('accelerate', 'octave'));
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
  octave = ischar (options.accelerate) && strcmp (options.accelerate, 'octave');
  info = struct ('mode', 'interpreted', 'function', '', 'reused', false, 'defined', false, ...
                 'generate_time', 0, 'run_time', 0, 'reason', '', ...
                 'inlined_functions', zeros (1, 0), 'inlined_delays', zeros (1, 0));
  if (! isequal (options.accelerate, false) && ! octave)
    % Compiled C through a cached MEX build (ob_accelerate).  'auto' falls
    % back to interpretation only when the model is outside the C subset, no
    % compiler is available, or a Transport Delay history outgrows every
    % compiled capacity tried; other runtime failures of the C model are
    % errors (the interpreter would fail the same way).  The result records
    % whether it was accelerated and, after a fallback, why not
    % (accelerated, accelerate_fallback), so nothing is substituted silently.
    try
      if (nargout > 1)
        [result, built] = ob_accelerate (model, t, options);
        info.mode = 'c';
        if (isequal (options.accelerate, 'engine')), info.mode = 'engine'; endif
        info.function = built.mex; info.reused = built.reused_export;
        info.generate_time = built.generate_time + built.compile_time;
        info.run_time = built.run_time;
      else
        result = ob_accelerate (model, t, options);
      endif
      return;
    catch err
      if (! strcmp (options.accelerate, 'auto') ...
          || ! any (strcmp (err.identifier, {'octave_blocks:accelerate_unsupported', ...
                                             'octave_blocks:accelerate_unavailable', ...
                                             'octave_blocks:accelerate_capacity'})))
        rethrow (err);
      endif
      fallback = struct ('identifier', err.identifier, 'message', err.message);
      info.reason = err.message;
    end_try_catch
  endif
  if (octave && ob_has_stop (model))
    octave = false;
    info.reason = 'a Stop Simulation block needs the interpreter';
  endif
  if (octave)
    % A generated Octave loop (private/ob_octave_codegen) runs a supported
    % model with bit-identical results and hands back the context, the
    % values and the sample to continue from (none after a generated run,
    % the second when the model is unsupported and interpreted).
    % accelerate_fallback stays empty, as in the interpreted run.
    [runtime, values, first, fresh, info] = ob_octave_codegen (model, t, options);
  else
    runtime = ob_runtime_engine ('init', model, t(1), options);
    values = cell (numel (t), numel (runtime.model.blocks));
    values(1, :) = runtime.current;
    first = 2; fresh = false;
  endif
  % ob_runtime_step's engine call, with this loop's guarantee that nothing
  % changes the context between steps: a step may then reuse the previous
  % output evaluation as its first RK4 stage, and the loop also passes back
  % an opaque memo of the step invariants (ob_runtime_engine advance).
  memo = [];
  clock = tic ();
  stops = isfield (runtime, 'stops');
  if (stops && ob_stop_requested (runtime))
    t = t(1); values = values(1, :);
  endif
  for sample = first:numel (t)
    [runtime, fresh, memo] = ob_runtime_engine ('owned-step', runtime, t(sample), fresh, memo);
    values(sample, :) = runtime.current;
    if (stops && ob_stop_requested (runtime))
      % The last row is the hit at which the Stop Simulation block ran.
      t = [t(1:sample-1) runtime.time]; values = values(1:sample, :);
      break;
    endif
  endfor
  info.run_time += toc (clock);
  result = ob_runtime_result (runtime, t, values, options, fallback);
endfunction
