function test_ob_requested_delay ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  name = 'ob_requested_delay';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, previous));
  add_block ('simulink/Continuous/Integrator',[name '/X'],'InitialCondition','1');
  add_block ('simulink/Continuous/Transport Delay',[name '/D'],'InitialOutput','1');
  add_block ('simulink/Math Operations/Gain',[name '/G'],'Gain','-1');
  add_block ('simulink/Sinks/Out1',[name '/Y']);
  add_line (name,'X/1','D/1');
  add_line (name,'D/1','G/1');
  add_line (name,'G/1','X/1');
  add_line (name,'X/1','Y/1');
  set_param (name,'StopTime','1','MaxStep','.1','AbsTol','1e-8', ...
             'SaveFormat','Array','OutputOption','SpecifiedOutputTimes');
  % Simulink R2026b, x'(t)=-x(t-delay), constant history 1.
  % Each table contains requested times, ode23 states and ode45 states.
  traces = {[0 1 1; .07 .93 .93;
             .39 .622799656498061 .622811715837020;
             .73 .391617670173270 .391616858970504;
             1 .270492764187454 .270352842987310], ...
            [0 1 1; .1 .9 .9;
             .56 .471249479166667 .471291145833333;
             .86 .288772603919127 .288798732106565;
             1 .228706334513613 .228653291977894]};
  delays = {'.23','.31'};
  tolerances = {'1e-6','2e-6'};
  solvers = {'ode23','ode45'};
  for k = 1:numel (traces)
    trace = traces{k};
    set_param ([name '/D'],'DelayTime',delays{k});
    set_param (name,'OutputTimes',mat2str (trace(:,1)'), 'RelTol',tolerances{k});
    for s = 1:numel (solvers)
      set_param (name,'Solver',solvers{s});
      for mode = {'normal','accelerator','rapid-accelerator'}
        out = sim (name,'SimulationMode',mode{1});
        assert (out.tout(:), trace(:,1), 1e-14);
        assert (out.yout(:), trace(:,s+1), 2e-12);
        if (strcmp (mode{1},'normal'))
          steps = out.SimulationMetadata.IntegrationSteps;
          assert (steps > rows (trace)-1);
        else
          assert (out.SimulationMetadata.Accelerated);
          assert (out.SimulationMetadata.IntegrationSteps, steps);
        endif
      endfor
    endfor
  endfor
  disp ('Requested delay outputs matched four Simulink traces across three modes');
endfunction

function finish_test (name, previous)
  close_system (name,0);
  ob_simulink ('compatibility',previous);
endfunction
