function test_ob_delay_boundary ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  m = 'ob_delay_boundary';
  new_system (m);
  cleanup = onCleanup (@() finish_test (m, previous));
  add_block ('simulink/Continuous/Integrator',[m '/X'],'InitialCondition','1');
  add_block ('simulink/Continuous/Transport Delay',[m '/D'],'DelayTime','.23','InitialOutput','0');
  add_block ('simulink/Math Operations/Gain',[m '/G'],'Gain','-1');
  add_block ('simulink/Sinks/Out1',[m '/Y']);
  add_block ('simulink/Sinks/Out1',[m '/History']);
  add_line (m,'X/1','D/1');
  add_line (m,'D/1','G/1');
  add_line (m,'G/1','X/1');
  add_line (m,'X/1','Y/1');
  add_line (m,'D/1','History/1');
  set_param (m,'StopTime','1','MaxStep','.1','RelTol','1e-6','AbsTol','1e-8','SaveFormat','Array');
  % Simulink R2026b, x' = -x(t-.23), zero history, x(0) = 1.
  solvers = {'ode23','ode45'};
  automatic = [33 .370725663853412 .508002726752646;
               22 .370675680300176 .509109671419822];
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    ref = sim (m);
    assert (numel (ref.tout), automatic(s,1));
    assert (ref.yout(end,:), automatic(s,2:3), 2e-12);
    fast = sim (m,'SimulationMode','accelerator');
    assert (fast.SimulationMetadata.Accelerated);
    assert (fast.tout, ref.tout, 2e-12);
    assert (fast.yout, ref.yout, 2e-12);
  endfor
  % Time, ode23 state, ode45 state. The second grid skips the jump.
  grids = {[0 1 1; .07 1 1; .23 1 1;
            .24 .990002170138889 .990055153064314;
            .39 .840002170138889 .840055153064314;
            .73 .536439748541290 .536445537859754;
            1 .370635751457404 .370643074573326], ...
           [0 1 1; .07 1 1;
            .39 .839998914930556 .840018250085393;
            .73 .536437182346494 .536452354828709;
            1 .370686683105683 .370682758576550]};
  for k = 1:2
    trace = grids{k};
    set_param (m,'OutputOption','SpecifiedOutputTimes','OutputTimes',mat2str (trace(:,1)'));
    for s = 1:2
      set_param (m,'Solver',solvers{s});
      for mode = {'normal','accelerator','rapid-accelerator'}
        out = sim (m,'SimulationMode',mode{1});
        assert (out.SimulationMetadata.Accelerated, ! strcmp (mode{1},'normal'));
        assert (out.tout(:), trace(:,1), 1e-14);
        assert (out.yout(:,1), trace(:,s+1), 2e-12);
        early = trace(:,1) <= .39;
        assert (out.yout(early,2), double (trace(early,1) > .23), 2e-12);
      endfor
    endfor
  endfor
  disp ('Initial delay boundary matched Simulink on automatic and specified grids');
endfunction

function finish_test (m, previous)
  close_system (m,0);
  ob_simulink ('compatibility',previous);
endfunction
