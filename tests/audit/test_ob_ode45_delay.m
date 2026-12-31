function test_ob_ode45_delay ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  name = 'ob_delay45';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, previous));
  add_block ('simulink/Continuous/Integrator',[name '/X'],'InitialCondition','1');
  add_block ('simulink/Continuous/Transport Delay',[name '/D'],'DelayTime','.2','InitialOutput','1');
  add_block ('simulink/Math Operations/Gain',[name '/G'],'Gain','-1');
  add_block ('simulink/Sinks/Out1',[name '/Y']);
  add_line (name,'X/1','D/1');
  add_line (name,'D/1','G/1');
  add_line (name,'G/1','X/1');
  add_line (name,'X/1','Y/1');
  set_param (name,'Solver','ode45','StopTime','1','MaxStep','.1', ...
             'RelTol','1e-4','AbsTol','1e-8','SaveFormat','Array');
  % Simulink R2026b, x'(t) = -x(t-delay), history 1.
  y = [1 .9 .8 .705 .62 .54475 .4785 .4202625 .3691 .324161875 .28469375]';
  out = sim (name);
  assert (out.tout(:), (0:.1:1)', 2e-12);
  assert (out.yout(:), y, 2e-12);
  out = sim (name,'OutputOption','SpecifiedOutputTimes','OutputTimes','0:.2:1');
  assert (out.tout(:), (0:.2:1)', 2e-12);
  assert (out.yout(:), y(1:2:end), 2e-12);

  % A nonintegral delay makes the controller propose steps just below
  % MaxStep. They must not be stretched to a fictitious clock hit.
  set_param ([name '/D'],'DelayTime','.23');
  set_param (name,'RelTol','1e-6');
  reference = [0 1;
    .0504765875584155 .949523412441585;
    .150476587558415 .849523412441585;
    .19977030034811 .80022969965189;
    .236637273499185 .763364570853127;
    .27350424665026 .727421880740604;
    .37350424665026 .63677230540563;
    .47350424665026 .556120426750888;
    .57350424665026 .485172517902042;
    .67350424665026 .423080987482714;
    .771119699120048 .370068644837;
    .86910942822777 .323500084461434;
    .96910942822777 .281999689914265;
    1 .270290166280584];
  for mode = {'normal','rapid-accelerator'}
    out = sim (name,'SimulationMode',mode{1});
    assert ([out.tout(:) out.yout(:)], reference, 2e-12);
    assert (out.SimulationMetadata.IntegrationSteps, rows (reference)-1);
    assert (! out.SimulationMetadata.Accelerated);
  endfor
  disp ('Adaptive ode45 delay history passed three Simulink traces');
endfunction

function finish_test (name, previous)
  close_system (name,0);
  ob_simulink ('compatibility',previous);
endfunction
