function [model, result] = ob_two_channel_controller_example ()
% OB_TWO_CHANNEL_CONTROLLER_EXAMPLE  Two-channel controller demo using 1.2.0 blocks.
%   [model, result] = ob_two_channel_controller_example ()
%
%   Demonstrates the 1.2.0 core workflow in a single runnable diagram:
%     - A periodic Repeating Sequence command drives a 2-DOF PID controller.
%     - A 2-channel plant outputs a 2-element state/measurement vector.
%     - A Selector picks the measured channel (channel 2) from the vector.
%     - Local Goto and From tags ('y_meas') carry the feedback signal to the
%       controller's measurement input without cluttering the diagram.
%
%   Outputs:
%     model   Octave Blocks model struct (can also be opened in octave_blocks)
%     result  ob_run result struct over t = 0:0.05:6
%
%   Example:
%     [model, result] = ob_two_channel_controller_example ();
%     y = ob_scope_data (result, 6);

  % Periodic reference command (period 4 s)
  cmd = ob_repeating_sequence ([0 1 2 3 4], [0 1 1 0 0]);
  % 2-DOF PID controller (r on port 1, y_meas on port 2)
  ctrl = ob_pid_controller_2dof (3.0, 2.0, 0.2, 20, 0.7, 0.0);
  % Two-channel plant: state x1 = velocity, x2 = position; outputs [x1; x2]
  A = [-2.0, -1.0; 1.0, 0.0];
  B = [1.0; 0.0];
  C = eye (2);
  D = [0; 0];
  plant = ob_state_space (A, B, C, D);
  % Pick measured channel 2 (position) from the 2-element plant output
  sel = ob_selector (2, 2);

  model.blocks = struct ( ...
    'type',  {'Subsystem', 'Subsystem', 'Subsystem', 'Subsystem', 'Goto', 'From', 'Scope'}, ...
    'value', {cmd, ctrl, plant, sel, 'y_meas', 'y_meas', []}, ...
    'name',  {'Command', 'PID2DOF', 'Plant', 'SelectCh2', 'GotoY', 'FromY', 'y'}, ...
    'x',     {0.08, 0.30, 0.54, 0.76, 0.92, 0.14, 0.92}, ...
    'y',     {0.62, 0.55, 0.55, 0.55, 0.72, 0.32, 0.35});
  model.edges = [1 1 2 1; ... % Command -> PID2DOF.r
                 6 1 2 2; ... % From[y_meas] -> PID2DOF.y
                 2 1 3 1; ... % PID2DOF.u -> Plant
                 3 1 4 1; ... % Plant (2x1) -> Selector
                 4 1 5 1; ... % Selector -> Goto[y_meas]
                 4 1 7 1];    % Selector -> Scope
  if (nargout >= 2)
    result = ob_run (model, 0:0.05:6);
  endif
endfunction
