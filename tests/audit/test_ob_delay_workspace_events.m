function test_ob_delay_workspace_events ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  cleanup = onCleanup (@() ob_simulink ('compatibility',previous));
  for source = {'linear','held','ending'}
    check_source (source{1});
  endfor
  disp ('Adaptive delays matched workspace jumps, held samples and final zeros');
endfunction

function check_source (source)
  m = 'ob_delay_workspace_events';
  new_system (m);
  cleanup = onCleanup (@() close_system (m,0));
  % Simulink R2026b rows for ode23 and ode45. The second requested
  % grid places a sample exactly at the table discontinuity.
  coincident = [];
  switch (source)
    case 'linear'
      data = {'VariableName','[0 0; .31 0; .31 1; 1 1]'};
      automatic = [26 1.460002036962994;27 1.460000191183533];
      requested = [1 1.190002170138893 1.460002170138893;
                   1 1.190145754470539 1.460145754470539];
      coincident = [1.460002170138886 1.460145754470532];
      delayed = [0;0;0;1;1];
    case 'held'
      data = {'VariableName','[0 0; .31 1; 1 1]','Interpolate','off', ...
              'OutputAfterFinalValue','Holding final value'};
      automatic = [24 1.420000314809792;19 1.420010897376680];
      requested = [1 1.179999862044419 1.449999862044420;
                   1 1.180028944919401 1.450028944919402];
      delayed = [0;0;0;1;1];
    case 'ending'
      data = {'VariableName','[0 1; .31 1]','OutputAfterFinalValue','Setting to zero'};
      automatic = [39 1.309997744421774;32 1.310060760917973];
      requested = [1.160001085069444 1.309998914930552 1.309998914930552;
                   1.160010421443984 1.310064661031257 1.310064661031257];
      coincident = [1.309999717602659 1.310083128515620];
      delayed = [0;0;1;0;0];
  endswitch
  add_block ('simulink/Sources/From Workspace',[m '/T'],data{:});
  add_block ('simulink/Continuous/Integrator',[m '/X'],'InitialCondition','1');
  add_block ('simulink/Continuous/Transport Delay',[m '/D'],'DelayTime','.23','InitialOutput','0');
  add_block ('simulink/Sinks/Out1',[m '/Y']);
  add_block ('simulink/Sinks/Out1',[m '/Z']);
  add_line (m,'T/1','D/1');
  add_line (m,'D/1','X/1');
  add_line (m,'X/1','Y/1');
  add_line (m,'D/1','Z/1');
  set_param (m,'StopTime','1','MaxStep','.1','RelTol','1e-6','AbsTol','1e-8','SaveFormat','Array');
  solvers = {'ode23','ode45'};
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    ref = sim (m);
    assert (numel (ref.tout),automatic(s,1));
    assert (ref.yout(end,1),automatic(s,2),1e-9);
    fast = sim (m,'SimulationMode','accelerator');
    assert (fast.SimulationMetadata.Accelerated);
    assert (fast.tout,ref.tout,1e-9);
    assert (fast.yout,ref.yout,1e-9);
  endfor
  set_param (m,'OutputOption','SpecifiedOutputTimes');
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    for mode = {'normal','accelerator','rapid-accelerator'}
      times = [0 .07 .39 .73 1];
      set_param (m,'OutputTimes',mat2str (times));
      out = sim (m,'SimulationMode',mode{1});
      assert (out.SimulationMetadata.Accelerated,! strcmp (mode{1},'normal'));
      assert (out.tout(:),times',1e-14);
      assert (out.yout,[[1;1;requested(s,:)'] delayed],1e-9);
      if (! isempty (coincident))
        times(3) = .31;
        set_param (m,'OutputTimes',mat2str (times));
        out = sim (m,'SimulationMode',mode{1});
        assert (out.SimulationMetadata.Accelerated,! strcmp (mode{1},'normal'));
        assert (out.tout(:),times',1e-14);
        assert (out.yout(end,1),coincident(s),1e-9);
      endif
    endfor
  endfor
endfunction
