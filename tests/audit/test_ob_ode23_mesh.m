function test_ob_ode23_mesh ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  name = 'ob_mesh23';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, previous));
  add_block ('simulink/Continuous/Integrator',[name '/X'],'InitialCondition','1');
  add_block ('simulink/Math Operations/Gain',[name '/G'],'Gain','-1');
  add_block ('simulink/Sinks/Out1',[name '/Y']);
  add_line (name,'X/1','G/1');
  add_line (name,'G/1','X/1');
  add_line (name,'X/1','Y/1');
  set_param (name,'Solver','ode23','StopTime','1','MaxStep','0.3', ...
             'RelTol','1e-4','AbsTol','1e-8','SaveFormat','Array');
  % Simulink R2026b, same loop and tolerances, SaveState on, Array format.
  reference = [0 1;
    .0371327106689022 .963548175098575;
    .173794862633633 .840455593159763;
    .317283990155658 .728097649386701;
    .467859560019517 .62630372314069;
    .62625120673487 .534543979797361;
    .793311044704987 .452287057637295;
    .970038755052939 .379002390785001;
    1 .367815419122336];
  for mode = {'normal','accelerator','rapid-accelerator'}
    out = sim (name,'SimulationMode',mode{1});
    assert ([out.tout(:) out.yout(:)], reference, 2e-12);
    if (! strcmp (mode{1},'normal'))
      assert (out.SimulationMetadata.Accelerated && strcmp (out.result.compiled_mesh,'ode23'));
    endif
  endfor

  % Offset sample hits must interrupt a trial without losing state.
  add_block ('simulink/Sources/Clock',[name '/Time']);
  add_block ('simulink/Discrete/Zero-Order Hold',[name '/Hold'],'SampleTime','[.2 .025]');
  add_block ('simulink/Sinks/Out1',[name '/Sample']);
  add_line (name,'Time/1','Hold/1');
  add_line (name,'Hold/1','Sample/1');
  ref = sim (name);
  fast = sim (name,'SimulationMode','rapid-accelerator');
  assert (strcmp (fast.result.compiled_mesh,'ode23'));
  assert (fast.tout, ref.tout, 1e-11);
  assert (fast.yout, ref.yout, 1e-11);
  for hit = .025:.2:1
    assert (min (abs (fast.tout-hit)) < 1e-14);
  endfor

  % A zero initial slope proposes a long trial, then the clock ramp
  % forces rejection. Only accepted steps may appear in the output.
  delete_line (name,'G/1','X/1');
  add_block ('simulink/Math Operations/Sum',[name '/Drive'],'Inputs','++');
  add_line (name,'Time/1','Drive/1');
  add_line (name,'G/1','Drive/2');
  add_line (name,'Drive/1','X/1');
  set_param ([name '/X'],'InitialCondition','0');
  set_param (name,'RelTol','1e-7','AbsTol','1e-10');
  fast = sim (name,'SimulationMode','accelerator');
  t = fast.tout;
  assert (strcmp (fast.result.compiled_mesh,'ode23') && t(2)<.025);
  assert (all (diff (t)>0) && numel (t)==fast.SimulationMetadata.IntegrationSteps+1);
  assert (fast.yout(:,1), t + expm1 (-t), 5e-8);

  % A repeated time exercises interpolation inside a trial.
  delete_line (name,'Drive/1','X/1');
  add_block ('simulink/Sources/From Workspace',[name '/U'],'SampleTime','0', ...
             'VariableName','[0 2; .47 2; .47 4; 1 4]', ...
             'Interpolate','on','OutputAfterFinalValue','Holding final value');
  add_line (name,'U/1','X/1');
  ref = sim (name);
  fast = sim (name,'SimulationMode','rapid-accelerator');
  assert (strcmp (fast.result.compiled_mesh,'ode23'));
  assert (fast.tout, ref.tout, 1e-10);
  assert (fast.yout, ref.yout, 1e-9);
  assert (fast.yout(end,1), 3.06, 1e-8);

  [model, options] = ob_continuous_control_example ();
  options.solver = 'ode23';
  options.maxstep = .3;
  result = ob_accelerate (model,[0 1],options,8,true);
  assert (strcmp (result.compiled_mesh,'ode23'));
  assert ([result.events.time], [.2 .7], 1e-9);
  assert (ob_scope_data (result,6)(end), .5, 1e-8);
  disp ('Adaptive ode23 output, offset clocks and control events passed');
endfunction

function finish_test (name, previous)
  close_system (name,0);
  ob_simulink ('compatibility',previous);
endfunction
