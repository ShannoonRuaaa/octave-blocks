function traces = reference_ob_reset_enabled(period)
% Reproduce the nested reset and enable cases in test_ob_advanced_simulink.
  if nargin == 0, period = '-1'; end
  m = 'ob_reset_enabled_ref';
  new_system(m);
  cleanup = onCleanup(@() close_system(m, 0));
  set_param(m, 'Solver', 'ode4', 'FixedStep', '1', 'StopTime', '8', ...
            'SaveFormat', 'Array', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  s = [m '/S'];
  e = [s '/E'];
  add_block('simulink/Ports & Subsystems/Resettable Subsystem', s);
  delete_line(s, 'In1/1', 'Out1/1');
  add_block('simulink/Sources/In1', [s '/Gate']);
  add_block('simulink/Ports & Subsystems/Enabled Subsystem', e);
  delete_line(e, 'In1/1', 'Out1/1');
  add_block('simulink/Discrete/Unit Delay', [e '/D'], 'InitialCondition', '-5', 'SampleTime', period);
  add_line(e, 'In1/1', 'D/1');
  add_line(e, 'D/1', 'Out1/1');
  add_line(s, 'In1/1', 'E/1');
  add_line(s, 'Gate/1', 'E/Enable');
  add_line(s, 'E/1', 'Out1/1');
  add_block('simulink/Sources/From Workspace', [m '/U'], ...
            'VariableName', '[(0:8)'' (10:18)'']', 'SampleTime', '1', 'Interpolate', 'off', 'OutputAfterFinalValue', 'Holding final value');
  add_block('simulink/Sources/From Workspace', [m '/G'], ...
            'VariableName', '[0 1;3 0;5 1;8 1]', 'SampleTime', '1', 'Interpolate', 'off', 'OutputAfterFinalValue', 'Holding final value');
  add_block('simulink/Sources/Step', [m '/R'], 'SampleTime', '1');
  add_block('simulink/Sinks/Out1', [m '/Y']);
  add_line(m, 'U/1', 'S/1');
  add_line(m, 'G/1', 'S/2');
  add_line(m, 'R/1', 'S/Reset');
  add_line(m, 'S/1', 'Y/1');
  traces = zeros(9, 8);
  k = 0;
  for states = {'held','reset'}
    set_param([e '/Enable'], 'StatesWhenEnabling', states{1});
    for outputs = {'held','reset'}
      set_param([e '/Out1'], 'OutputWhenDisabled', outputs{1}, 'InitialOutput', '-9');
      for resetTime = {'2','4'}
        set_param([m '/R'], 'Time', resetTime{1});
        result = sim(m);
        k = k + 1;
        traces(:, k) = result.yout;
      end
    end
  end
end
