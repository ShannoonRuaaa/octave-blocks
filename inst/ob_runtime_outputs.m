function values = ob_runtime_outputs (runtime, path = [], port = 1)
  % Read current root outputs, or one numbered output at a hierarchical path.
  %
  %   values = ob_runtime_outputs (runtime)
  %   values = ob_runtime_outputs (runtime, path, port)
  %
  % Reads return the cached sample of the context; they do not execute
  % Function blocks or advance sample hits.
  %
  % Inputs:
  %   runtime  Context from ob_runtime_init or ob_runtime_step.
  %   path     Row of block indices through the model hierarchy, e.g.
  %            [1 2] for block 2 inside root subsystem 1.  Empty or omitted
  %            selects all root blocks.
  %   port     Numbered output port of the block at path (default 1).
  %            Must be 1 when path is empty.
  %
  % Outputs:
  %   values  With an empty path, a row cell array holding the first output
  %           of each root block; otherwise the signal (scalar or matrix)
  %           at that path and port.
  %
  % Example:
  %   runtime = ob_runtime_init (ob_oscillator ());
  %   runtime = ob_runtime_step (runtime, 1);
  %   all_outputs = ob_runtime_outputs (runtime);
  %   y = ob_runtime_outputs (runtime, 4, 1);
  %
  % See also: ob_runtime_init, ob_runtime_step, ob_signal_values.
  values = ob_runtime_engine ('outputs', runtime, path, port);
endfunction
