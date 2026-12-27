function test_ob_ode23_delay ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  m = 'ob_ode23_delay';
  new_system (m);
  cleanup = onCleanup (@() finish_test (m, previous));
  add_block ('simulink/Continuous/Integrator',[m '/X'],'InitialCondition','1');
  add_block ('simulink/Continuous/Transport Delay',[m '/D'],'DelayTime','.2','InitialOutput','1');
  add_block ('simulink/Math Operations/Gain',[m '/G'],'Gain','-1');
  add_block ('simulink/Sinks/Out1',[m '/Y']);
  add_line (m,'X/1','D/1');
  add_line (m,'D/1','G/1');
  add_line (m,'G/1','X/1');
  add_line (m,'X/1','Y/1');
  set_param (m,'Solver','ode23','StopTime','1','MaxStep','.1', ...
             'RelTol','1e-4','AbsTol','1e-8','SaveFormat','Array');
  % Simulink R2026b, x'(t) = -x(t-.2), constant history 1.
  automatic = [0 1;
    .0371327106689022 .962867289331098;
    .137132710668902 .862867289331098;
    .190902334379317 .809097665620683;
    .244671958089731 .756393156305085;
    .306320880862195 .699398506466492;
    .406320880862195 .615030594552712;
    .506320880862195 .540420766485912;
    .606320880862195 .474699311434952;
    .706320880862195 .416926743383021;
    .806320880862195 .366170739486977;
    .906320880862195 .321589436746079;
    1 .284759223630957];
  for mode = {'normal','rapid-accelerator'}
    out = sim (m,'SimulationMode',mode{1});
    assert ([out.tout(:) out.yout(:)], automatic, 2e-12);
    assert (out.SimulationMetadata.IntegrationSteps, rows (automatic)-1);
    assert (! out.SimulationMetadata.Accelerated);
  endfor
  % Requested outputs impose different integration boundaries.
  set_param (m,'OutputOption','SpecifiedOutputTimes','OutputTimes','0:.2:1');
  out = sim (m);
  assert (out.tout(:), (0:.2:1)', 1e-14);
  assert (out.yout(:), [1;.8;.62;.4785;.3691;.28469375], 2e-12);
  disp ('Adaptive ode23 delay history passed both Simulink traces');
endfunction

function finish_test (name, previous)
  close_system (name,0);
  ob_simulink ('compatibility',previous);
endfunction
