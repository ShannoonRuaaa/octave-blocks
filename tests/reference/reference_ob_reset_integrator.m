function traces = reference_ob_reset_integrator(solver, continuous)
% A continuous state with a sampled or interpolated reset signal.
  if nargin == 0, solver = 'ode4'; end
  if nargin < 2, continuous = false; end
  m = 'ob_reset_integrator_ref';
  new_system(m);
  cleanup = onCleanup(@() close_system(m, 0));
  set_param(m, 'Solver',solver,'StopTime','3','SaveTime','on', ...
            'SaveFormat','Array','SaveOutput','on','ReturnWorkspaceOutputs','on');
  if strcmp(solver, 'ode4')
    set_param(m, 'FixedStep','0.25');
  else
    set_param(m, 'MaxStep','0.25','RelTol','1e-8','AbsTol','1e-10');
  end
  s = [m '/S'];
  add_block('simulink/Ports & Subsystems/Resettable Subsystem', s);
  delete_line(s, 'In1/1', 'Out1/1');
  add_block('simulink/Continuous/Integrator', [s '/I'], 'InitialCondition','-3');
  add_line(s, 'In1/1', 'I/1');
  add_line(s, 'I/1', 'Out1/1');
  add_block('simulink/Sources/Constant', [m '/U'], 'Value','2');
  add_block('simulink/Sources/From Workspace', [m '/R'], ...
            'VariableName','[0 0;1 1;2 0;3 0]', 'SampleTime','0.25', ...
            'Interpolate','off','OutputAfterFinalValue','Holding final value');
  add_block('simulink/Sinks/Out1', [m '/Y']);
  if continuous
    % Cross zero at 0.625 and 2.125, between the requested samples.
    set_param([m '/R'], 'SampleTime','0', 'Interpolate','on', ...
              'VariableName','[0 -1.25;1.375 1.5;3 -1.75]');
    set_param(m, 'OutputOption','AdditionalOutputTimes','OutputTimes','0:0.25:3');
  end
  add_line(m, 'U/1', 'S/1');
  add_line(m, 'R/1', 'S/Reset');
  add_line(m, 'S/1', 'Y/1');
  traces = zeros(13,3);
  modes = {'rising','falling','either'};
  for k = 1:3
    set_param([s '/Reset'], 'ResetTriggerType', modes{k});
    result = sim(m);
    % Variable-step solvers can insert additional accepted points.
    [found, index] = ismember((0:0.25:3)', result.tout);
    assert(all(found), 'Missing a scheduled reset sample');
    traces(:,k) = result.yout(index);
  end
end
