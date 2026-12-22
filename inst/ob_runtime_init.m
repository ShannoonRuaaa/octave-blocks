function runtime = ob_runtime_init (model, start_time = 0, options = struct ())
  % Create an independent, resumable model execution context.
  %
  %   runtime = ob_runtime_init (model, start_time, options)
  %
  % Validate and compile the model, initialize every state and clock, and
  % evaluate the outputs at start_time.  Advance the context with
  % ob_runtime_step and read it with ob_runtime_outputs.  Contexts are
  % ordinary values: copies continue independently and can be saved in a
  % MAT file as checkpoints (see doc/RUNTIME.md).
  %
  % Inputs:
  %   model       Octave Blocks model struct.
  %   start_time  Initial time, a finite real scalar (default 0).
  %   options     Resumable contexts always run interpreted. Acceleration
  %               applies only to whole runs through ob_run. Solver settings
  %               use the same fields as ob_run's
  %               (solver, reltol, abstol, maxstep, zero_crossings).
  %
  % Outputs:
  %   runtime  Execution context struct.  Public fields are time,
  %            start_time, integration_steps, sample_hits, signal_map,
  %            block_paths, events and current (one cached value per
  %            compiled block); other fields are implementation details.
  %
  % Example:
  %   runtime = ob_runtime_init (ob_oscillator (), 0);
  %   runtime = ob_runtime_step (runtime, 0.5);
  %   y = ob_runtime_outputs (runtime, 4);
  %
  % See also: ob_runtime_step, ob_runtime_outputs, ob_run.
  options = ob_solver_options (options);
  if (! isequal (options.accelerate, false))
    error ('octave_blocks:InvalidOption', 'ob_runtime_init: resumable runs require accelerate=false. Use ob_run for acceleration.');
  endif
  runtime = ob_runtime_engine ('init', model, start_time, options);
endfunction
