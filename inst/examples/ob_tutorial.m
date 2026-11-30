function [model, result] = ob_tutorial (tau = 0.5, t = 0:0.05:3)
  % [model, result] = ob_tutorial ()
  % [model, result] = ob_tutorial (tau, t)
  %
  % Build and run the first-order lag from the user guide's script tutorial:
  % a unit Step drives x' = (u - x) / tau, so x(t) = 1 - exp(-t / tau).
  %
  % Inputs: TAU is the time constant in seconds (default 0.5); T are the
  % output times (default 0:0.05:3).
  % Outputs: MODEL is the block diagram (blocks and edges), and RESULT is
  % its ob_run result with the default RK4 solver.
  %
  % Example:
  %   [model, result] = ob_tutorial ();
  %   plot (result.t, ob_scope_data (result, 6), result.t, 1 - exp (-result.t / 0.5), '--');
  %   octave_blocks (model);   % the same diagram in the editor
  %
  % See doc/USER_GUIDE.md, "First model from a script".

  % 1. Blocks: each has a type, a parameter value, a name and a position
  %    (x and y between 0 and 1, used only by the editor).
  model.blocks = struct ( ...
      "type",  {"Step",        "Sum",   "Gain",      "Integrator", "Gain",     "Scope"}, ...
      "value", {[0 0 1],       [],      1 / tau,     0,            -1,         []}, ...
      "name",  {"Input",       "Error", "1/tau",     "State",      "Feedback", "Output"}, ...
      "x",     {0.12,          0.32,    0.50,        0.68,         0.50,       0.88}, ...
      "y",     {0.70,          0.70,    0.70,        0.70,         0.35,       0.70});
  % 2. Wires: [source source_port target target_port]. The Sum adds its two
  %    inputs, so the feedback goes through a Gain of -1.
  model.edges = [1 1 2 1;    % Step     -> Sum input 1
                 5 1 2 2;    % Feedback -> Sum input 2
                 2 1 3 1;    % Sum      -> 1/tau
                 3 1 4 1;    % 1/tau    -> Integrator
                 4 1 5 1;    % State    -> Feedback
                 4 1 6 1];   % State    -> Scope
  % 3. Run it. The Step value [time initial final] switches to 1 at t = 0.
  result = ob_run (model, t);
endfunction
