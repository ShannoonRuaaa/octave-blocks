function traces = reference_ob_reset_child_control(solver, port, waveform)
% Continuous child control with a parent reset at 1.5 seconds.
  if nargin == 0, solver = 'ode45'; end
  if nargin < 2, port = 'Enable'; end
  if nargin < 3, waveform = [0 -1.25;1.375 1.5;3 -1.75]; end
  switch port
    case 'Enable', kind = 'Enabled';
    case 'Reset', kind = 'Resettable';
    case 'Trigger', kind = 'Triggered';
    case {'Combined','Switched','Coincident'}, kind = 'Enabled and Triggered';
    otherwise, error('Unknown port %s', port);
  end
  m = 'ob_reset_child_control_ref';
  new_system(m);
  cleanup = onCleanup(@() close_system(m, 0));
  set_param(m, 'Solver',solver,'StopTime','3','MaxStep','0.25', ...
            'RelTol','1e-8','AbsTol','1e-10','SaveTime','on', ...
            'SaveFormat','Array','SaveOutput','on','ReturnWorkspaceOutputs','on');
  s = [m '/S'];
  e = [s '/E'];
  add_block('simulink/Ports & Subsystems/Resettable Subsystem', s);
  delete_line(s, 'In1/1', 'Out1/1');
  add_block('simulink/Sources/In1', [s '/Gate']);
  add_block(['simulink/Ports & Subsystems/' kind ' Subsystem'], e);
  if any(strcmp(port, {'Trigger','Combined','Switched','Coincident'}))
    set_param([e '/Trigger'], 'TriggerType','either');
    add_block('simulink/Sources/Clock', [m '/U']);
    add_line(s, 'Gate/1', 'E/Trigger');
    if ~strcmp(port, 'Trigger')
      if any(strcmp(port, {'Switched','Coincident'}))
        add_block('simulink/Sources/From Workspace', [s '/On'], ...
                  'VariableName','[0 -1.25;3 1.75]', 'SampleTime','0', ...
                  'Interpolate','on','OutputAfterFinalValue','Holding final value');
      else
        add_block('simulink/Sources/Constant', [s '/On'], 'Value','1');
      end
      add_line(s, 'On/1', 'E/Enable');
    end
  else
    delete_line(e, 'In1/1', 'Out1/1');
    add_block('simulink/Continuous/Integrator', [e '/I'], 'InitialCondition','-3');
    add_line(e, 'In1/1', 'I/1');
    add_line(e, 'I/1', 'Out1/1');
    if strcmp(port, 'Reset'), set_param([e '/Reset'], 'ResetTriggerType','either'); end
    add_line(s, 'Gate/1', ['E/' port]);
    add_block('simulink/Sources/Constant', [m '/U'], 'Value','2');
  end
  add_line(s, 'In1/1', 'E/1');
  add_line(s, 'E/1', 'Out1/1');
  add_block('simulink/Sources/From Workspace', [m '/G'], ...
            'VariableName',mat2str(waveform), 'SampleTime','0', ...
            'Interpolate','on','OutputAfterFinalValue','Holding final value');
  add_block('simulink/Sources/Step', [m '/R'], 'Time','1.5','SampleTime','0.25');
  add_block('simulink/Sinks/Out1', [m '/Y']);
  add_line(m, 'U/1', 'S/1');
  add_line(m, 'G/1', 'S/2');
  add_line(m, 'R/1', 'S/Reset');
  add_line(m, 'S/1', 'Y/1');
  if strcmp(port, 'Coincident')
    % Separate interpolated tables cross zero together in both directions.
    traces = zeros(13,6);
    k = 0;
    for polarity = [1 -1]
      values = waveform;
      values(:,2) = polarity * values(:,2);
      set_param([s '/On'], 'VariableName',mat2str(values));
      for edge = {'rising','falling','either'}
        set_param([e '/Trigger'], 'TriggerType',edge{1});
        k = k + 1;
        traces(:,k) = samples(sim(m));
      end
    end
    return
  end
  if ~strcmp(port, 'Enable')
    traces = samples(sim(m));
    return
  end
  traces = zeros(13,4);
  k = 0;
  for states = {'held','reset'}
    set_param([e '/Enable'], 'StatesWhenEnabling', states{1});
    for outputs = {'held','reset'}
      set_param([e '/Out1'], 'OutputWhenDisabled', outputs{1}, 'InitialOutput','-9');
      k = k + 1;
      traces(:,k) = samples(sim(m));
    end
  end
end

function y = samples(result)
  [found, index] = ismember((0:.25:3)', result.tout);
  assert(all(found));
  y = result.yout(index);
end
