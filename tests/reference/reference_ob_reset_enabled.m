function traces = reference_ob_reset_enabled(period, port, expression, wrapperStates, wrapperOutputs)
% Reproduce nested reset cases in test_ob_advanced_simulink.
% Use 'Enable' (default), 'Trigger', 'Reset' or 'Combined' for the child.
% A numeric third argument inserts a Gain. For an enabled child, a string
% adds a Sum with 'constant', 'input' or a second child's sample time.
% 'nested' inserts an always-enabled wrapper. 'switched' disables it from
% t=3 until t=6. The optional fourth argument
% selects 'held' (default) or 'reset' for StatesWhenEnabling.
% The fifth argument selects OutputWhenDisabled for the wrapper Outport.
  if nargin < 5, wrapperOutputs = 'held'; end
  if nargin < 4, wrapperStates = 'held'; end
  if nargin == 0, period = '-1'; end
  if nargin < 2, port = 'Enable'; end
  switch port
    case 'Enable', kind = 'Enabled';
    case 'Trigger', kind = 'Triggered'; param = 'TriggerType';
    case 'Reset', kind = 'Resettable'; param = 'ResetTriggerType';
    case 'Combined', kind = 'Enabled and Triggered';
    otherwise, error('Unknown child control %s', port);
  end
  m = 'ob_reset_enabled_ref';
  new_system(m);
  cleanup = onCleanup(@() close_system(m, 0));
  set_param(m, 'Solver', 'ode4', 'FixedStep', '1', 'StopTime', '8', ...
            'SaveFormat', 'Array', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  s = [m '/S'];
  nested = nargin >= 3 && ~strcmp(port, 'Combined') && ...
           (strcmp(expression, 'nested') || strcmp(expression, 'switched'));
  add_block('simulink/Ports & Subsystems/Resettable Subsystem', s);
  delete_line(s, 'In1/1', 'Out1/1');
  add_block('simulink/Sources/In1', [s '/Gate']);
  if nested
    wrapper = [s '/Wrapper'];
    add_block('simulink/Ports & Subsystems/Enabled Subsystem', wrapper);
    set_param([wrapper '/Enable'], 'StatesWhenEnabling',wrapperStates);
    delete_line(wrapper, 'In1/1', 'Out1/1');
    add_block('simulink/Sources/In1', [wrapper '/Gate']);
    set_param([wrapper '/Out1'], 'InitialOutput','-13', 'OutputWhenDisabled',wrapperOutputs);
    if strcmp(expression, 'switched')
      add_block('simulink/Sources/From Workspace', [s '/On'], ...
                'VariableName','[0 1;3 0;6 1;8 1]', 'SampleTime','1', ...
                'Interpolate','off','OutputAfterFinalValue','Holding final value');
    else
      add_block('simulink/Sources/Constant', [s '/On'], 'Value','1');
    end
    add_line(s, 'On/1', 'Wrapper/Enable');
    add_line(s, 'In1/1', 'Wrapper/1');
    add_line(s, 'Gate/1', 'Wrapper/2');
    add_line(s, 'Wrapper/1', 'Out1/1');
    s = wrapper;
  end
  e = [s '/E'];
  add_block(['simulink/Ports & Subsystems/' kind ' Subsystem'], e);
  delete_line(e, 'In1/1', 'Out1/1');
  add_block('simulink/Discrete/Unit Delay', [e '/D'], 'InitialCondition', '-5', 'SampleTime', period);
  add_line(e, 'In1/1', 'D/1');
  add_line(e, 'D/1', 'Out1/1');
  add_line(s, 'In1/1', 'E/1');
  if strcmp(port, 'Combined')
    add_block('simulink/Sources/In1', [s '/Edge']);
    add_line(s, 'Gate/1', 'E/Enable');
    add_line(s, 'Edge/1', 'E/Trigger');
  else
    add_line(s, 'Gate/1', ['E/' port]);
  end
  if nargin < 3 || nested
    add_line(s, 'E/1', 'Out1/1');
  elseif ischar(expression) && strcmp(port, 'Enable')
    add_block('simulink/Math Operations/Sum', [s '/Sum'], 'Inputs','++');
    add_line(s, 'E/1', 'Sum/1');
    if strcmp(expression, 'constant')
      add_block('simulink/Sources/Constant', [s '/Bias'], 'Value','3');
      add_line(s, 'Bias/1', 'Sum/2');
    elseif strcmp(expression, 'input')
      add_line(s, 'In1/1', 'Sum/2');
    else
      add_block(e, [s '/Other']);
      set_param([s '/Other/D'], 'SampleTime',expression, 'InitialCondition','-7');
      set_param([s '/Other/Out1'], 'InitialOutput','-11');
      add_line(s, 'In1/1', 'Other/1');
      add_line(s, 'Gate/1', 'Other/Enable');
      add_line(s, 'Other/1', 'Sum/2');
    end
    add_line(s, 'Sum/1', 'Out1/1');
  else
    add_block('simulink/Math Operations/Gain', [s '/Scale'], 'Gain', num2str(expression));
    add_line(s, 'E/1', 'Scale/1');
    add_line(s, 'Scale/1', 'Out1/1');
  end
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
  if strcmp(port, 'Combined')
    set_param([m '/G'], 'VariableName', '[0 1;4 0;6 1;8 1]');
    add_block('simulink/Sources/From Workspace', [m '/Edge'], ...
              'VariableName', '[0 -1;1 1;2 -1;3 1;4 -1;5 1;6 -1;7 1;8 -1]', ...
              'SampleTime', '1', 'Interpolate', 'off', 'OutputAfterFinalValue', 'Holding final value');
    add_line(m, 'Edge/1', 'S/3');
    traces = zeros(9, 36);
    k = 0;
    for edge = {'rising','falling','either'}
      set_param([e '/Trigger'], 'TriggerType', edge{1});
      for states = {'held','reset'}
        set_param([e '/Enable'], 'StatesWhenEnabling', states{1});
        for outputs = {'held','reset'}
          set_param([e '/Out1'], 'OutputWhenDisabled', outputs{1}, 'InitialOutput', '-9');
          for resetTime = {'2','3','5'}
            set_param([m '/R'], 'Time', resetTime{1});
            result = sim(m);
            k = k + 1;
            traces(:, k) = result.yout;
          end
        end
      end
    end
    return
  end
  if ~strcmp(port, 'Enable')
    set_param([m '/G'], 'VariableName', '[0 -1;1 1;2 -1;3 1;5 -1;6 1;7 -1;8 1]');
    traces = zeros(9, 9);
    k = 0;
    for edge = {'rising','falling','either'}
      set_param([e '/' port], param, edge{1});
      for resetTime = {'3','4','5'}
        set_param([m '/R'], 'Time', resetTime{1});
        result = sim(m);
        k = k + 1;
        traces(:, k) = result.yout;
      end
    end
    return
  end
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
