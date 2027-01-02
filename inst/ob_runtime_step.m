function runtime = ob_runtime_step (runtime, next_time)
  % Advance a resumable execution context to a later time.
  %
  %   runtime = ob_runtime_step (runtime, next_time)
  %
  % Every hidden clock hit and integration boundary up to next_time is
  % processed.  Assign the returned context; errors leave the caller's
  % value unchanged, and other copies of the context are not affected.
  % In a model with a Stop Simulation block, a step ends at the first hit
  % at which the input of that block is not zero; runtime.time is then
  % the time of that hit.
  %
  % Inputs:
  %   runtime    Context from ob_runtime_init or a previous step.
  %   next_time  Finite time strictly after runtime.time.
  %
  % Outputs:
  %   runtime  New context at next_time, or at the stop (read it with
  %            ob_runtime_outputs).
  %
  % Example:
  %   runtime = ob_runtime_init (ob_oscillator (), 0);
  %   checkpoint = runtime;
  %   runtime = ob_runtime_step (runtime, 1);
  %   branch = ob_runtime_step (checkpoint, 0.5);
  %
  % See also: ob_runtime_init, ob_runtime_outputs, ob_run.
  runtime = ob_runtime_engine ('step', runtime, next_time);
endfunction
