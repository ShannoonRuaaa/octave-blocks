function [traces, delays] = reference_ob_reset_workspace()
% Reproduce reset_clocks in test_ob_external_inputs using MATLAB/Simulink.
% Each page holds the workspace output and a separately reset delay.
  m = 'ob_reset_workspace_ref';
  new_system(m);
  cleanup = onCleanup(@() close_system(m, 0));
  set_param(m, 'Solver', 'ode4', 'FixedStep', '0.25', 'StopTime', '3', ...
            'SaveFormat', 'Array', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  data.time = [];
  data.signals = struct('values', [2; 4; 8], 'dimensions', 1);
  assignin(get_param(m, 'ModelWorkspace'), 'ext_sequence', data);
  s = [m '/S'];
  add_block('simulink/Ports & Subsystems/Resettable Subsystem', s);
  delete_line(s, 'In1/1', 'Out1/1');
  delete_block([s '/In1']);
  add_block('simulink/Sources/Step', [m '/T'], 'Time', '1', 'SampleTime', '0.25');
  add_line(m, 'T/1', 'S/Reset');
  add_block('simulink/Sources/Constant', [s '/C'], 'Value', '10');
  add_block('simulink/Discrete/Unit Delay', [s '/D'], 'InitialCondition', '-5');
  add_block('simulink/Sinks/Out1', [s '/O']);
  add_line(s, 'C/1', 'D/1');
  add_line(s, 'D/1', 'O/1');
  add_block('simulink/Sinks/Out1', [m '/y']);
  add_block('simulink/Sinks/Out1', [m '/z']);
  add_line(m, 'S/1', 'y/1');
  add_line(m, 'S/2', 'z/1');
  add_block('simulink/Sources/From Workspace', [s '/F'], 'VariableName', 'ext_sequence', ...
            'Interpolate', 'off', 'OutputAfterFinalValue', 'Cyclic repetition');
  add_line(s, 'F/1', 'Out1/1');
  rates = {'0.5', '[0.5 0.25]', '-1'};
  traces = zeros(13, 2, 4);
  for k = 1:numel(rates)
    set_param([s '/F'], 'SampleTime', rates{k});
    result = sim(m);
    traces(:, :, k) = result.yout;
  end
  % Compare coincident and between-hit resets on the same clock grid.
  delete_line(s, 'C/1', 'D/1');
  add_line(s, 'F/1', 'D/1');
  set_param([s '/F'], 'SampleTime', '0.25');
  delays = zeros(13, 2, 6);
  k = 0;
  for period = {'0.5', '[0.5 0.25]', '1'}
    set_param([s '/D'], 'SampleTime', period{1});
    for resetTime = {'0.75', '1'}
      set_param([m '/T'], 'Time', resetTime{1});
      result = sim(m);
      k = k + 1;
      delays(:, :, k) = result.yout;
    end
  end
  delete_line(s, 'F/1', 'D/1');
  add_line(s, 'C/1', 'D/1');
  set_param([s '/D'], 'SampleTime', '-1');
  delete_line(s, 'F/1', 'Out1/1');
  delete_block([s '/F']);
  v = [s '/V'];
  add_block('simulink/Ports & Subsystems/Subsystem', v);
  delete_line(v, 'In1/1', 'Out1/1');
  delete_block([v '/In1']);
  add_block('simulink/Sources/From Workspace', [v '/F'], ...
            'VariableName', '[0 2; 0.5 4; 1 8; 1.5 16]', 'SampleTime', '[0.5 0.25]', ...
            'Interpolate', 'off', 'OutputAfterFinalValue', 'Holding final value');
  add_line(v, 'F/1', 'Out1/1');
  add_line(s, 'V/1', 'Out1/1');
  result = sim(m);
  traces(:, :, 4) = result.yout;
end
