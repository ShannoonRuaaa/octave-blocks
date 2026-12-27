function test_ob_conditional_delay ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  cleanup = onCleanup (@() ob_simulink ('compatibility',previous));
  for kind = {'Enabled','Resettable','Triggered'}
    check_feedback (kind{1});
  endfor
  disp ('Adaptive delay feedback matched Simulink with enable, reset and trigger clocks');
endfunction

function check_feedback (kind)
  m = 'ob_conditional_delay';
  new_system (m);
  cleanup = onCleanup (@() close_system (m,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib],[m '/' id],varargin{:});
  add ('Continuous/Integrator','X','InitialCondition','1');
  add ('Continuous/Transport Delay','D','DelayTime','.23','InitialOutput','1');
  add ('Math Operations/Gain','G','Gain','-1');
  add (['Ports & Subsystems/' kind ' Subsystem'],'B');
  if (! strcmp (kind,'Triggered'))
    b = [m '/B'];
    delete_line (b,'In1/1','Out1/1');
    add ('Continuous/Integrator','B/Z');
    add_line (b,'In1/1','Z/1');
    add_line (b,'Z/1','Out1/1');
  endif
  add ('Discrete/Unit Delay','U','SampleTime','.25','InitialCondition','1');
  add ('Math Operations/Gain','Flip','Gain','-1');
  add_line (m,'U/1','Flip/1');
  add_line (m,'Flip/1','U/1');
  add_line (m,'X/1','D/1');
  add_line (m,'D/1','B/1');
  add_line (m,'B/1','G/1');
  add_line (m,'G/1','X/1');
  for signal = {'X','D','B'}
    name = ['Y' signal{1}];
    add ('Sinks/Out1',name);
    add_line (m,[signal{1} '/1'],[name '/1']);
  endfor
  % Simulink R2026b. Rows are ode23 and ode45. Compare X, D and B at
  % the last active boundary (.75) and the final clock hit (1).
  switch (kind)
    case 'Enabled'
      add_line (m,'U/1','B/Enable');
      counts = [26 16];
      before = [.814284944269728 .900770787695838 .483117956404898;
                .814285144957724 .900295235536798 .483112001573837];
      final = [.693505455168504 .804622585141630 .483117956404898;
               .693507144564265 .804622904926247 .483112001573837];
      requested = [.693505382940299 .804622567735679 .483118194762520;
                   .693505217404046 .804622446396319 .483118386922923];
    case 'Resettable'
      add_line (m,'U/1','B/Reset');
      counts = [51 20];
      before = [.845993302064232 .875028141611705 .229949143141639;
                .846001350426912 .874725099673931 .229904032441691];
      final = [.761365049432238 .841200780856641 0;
               .761393978342110 .841074442089299 0];
      requested = [.761360351322487 .841198545883320 0;
                   .761392201701273 .840780738634477 0];
    case 'Triggered'
      add_line (m,'U/1','B/Trigger');
      counts = [13 13];
      before = repmat ([.75 .98 1],2,1);
      final = repmat ([.5 .73 .73],2,1);
      requested = final;
  endswitch
  set_param (m,'StopTime','1','MaxStep','.1','RelTol','1e-6','AbsTol','1e-8','SaveFormat','Array');
  solvers = {'ode23','ode45'};
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    out = sim (m);
    assert (numel (out.tout),counts(s));
    assert (out.yout(out.tout == .75,:),before(s,:),1e-9);
    assert (out.yout(end,:),final(s,:),1e-9);
    if (strcmp (kind,'Enabled'))
      assert (out.yout(out.tout == .25,3),out.yout(out.tout == .5,3));
    elseif (strcmp (kind,'Resettable'))
      assert (out.yout(out.tout == .5,3),0);
    else
      assert (out.yout(out.tout == .5,3),1);
    endif
  endfor
  times = [0 .07 .25 .39 .5 .73 .75 1];
  set_param (m,'OutputOption','SpecifiedOutputTimes','OutputTimes',mat2str (times));
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    normal = sim (m);
    assert (normal.tout(:),times',1e-14);
    assert (normal.yout(end,:),requested(s,:),1e-9);
    fast = sim (m,'SimulationMode','accelerator');
    assert (fast.tout,normal.tout,1e-14);
    assert (fast.yout,normal.yout,1e-9);
  endfor
endfunction
