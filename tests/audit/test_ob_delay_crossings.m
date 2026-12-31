function test_ob_delay_crossings ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  cleanup = onCleanup (@() ob_simulink ('compatibility',previous));
  for kind = {'Enabled','Triggered','Resettable'}
    check_crossing (kind{1});
  endfor
  disp ('Delay feedback located continuous enable, trigger and reset crossings');
endfunction

function check_crossing (kind)
  m = 'ob_delay_crossings';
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
  add ('Continuous/Integrator','U','InitialCondition','-.375');
  add ('Sources/Constant','Rate','Value','1');
  add_line (m,'Rate/1','U/1');
  add_line (m,'X/1','D/1');
  add_line (m,'D/1','B/1');
  add_line (m,'B/1','G/1');
  add_line (m,'G/1','X/1');
  for signal = {'X','D','B','U'}
    name = ['Y' signal{1}];
    add ('Sinks/Out1',name);
    add_line (m,[signal{1} '/1'],[name '/1']);
  endfor
  % R2026b reference rows for ode23 and ode45. Compare the model state,
  % delayed input and subsystem output independently of exact-zero rows.
  switch (kind)
    case 'Enabled'
      port = 'Enable';
      final = [.805752688002386 .921990975913782 .614540872789349;
               .805761606022371 .921777028186338 .614432996069993];
    case 'Triggered'
      port = 'Trigger';
      final = repmat ([.375 .605 1],2,1);
    case 'Resettable'
      port = 'Reset';
      final = [.744848330060793 .854692409564684 .578961188278369;
               .744897576971441 .854623551059673 .578835765607106];
  endswitch
  add_line (m,'U/1',['B/' port]);
  set_param (m,'StopTime','1','MaxStep','.1','RelTol','1e-6','AbsTol','1e-8','SaveFormat','Array');
  solvers = {'ode23','ode45'};
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    out = sim (m);
    assert (all (diff (out.tout) > 0));
    left = find (out.yout(:,4) < 0,1,'last');
    right = find (out.yout(:,4) > 0,1);
    assert (out.tout([left right])(:),[.375;.375],1e-13);
    if (strcmp (kind,'Triggered'))
      assert (out.yout([left right],3),[0;1]);
    elseif (strcmp (kind,'Resettable'))
      assert (out.yout(left,3) > .37 && abs (out.yout(right,3)) < 1e-12);
    else
      assert (out.yout(left,3),0);
      assert (out.yout(right+1,3) > 0);
    endif
    assert (out.yout(end,1:3),final(s,:),1e-9);
  endfor
  if (! strcmp (kind,'Enabled')), return; endif
  times = [0 .07 .25 .39 .5 .73 .75 1];
  requested = [.805734665119576 .921708166353870 .614589500715341;
               .805737848604619 .921538757154058 .614553308354740];
  set_param (m,'OutputOption','SpecifiedOutputTimes','OutputTimes',mat2str (times));
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    out = sim (m);
    assert (out.tout(:),times',1e-14);
    assert (out.yout(4,1:3),[.9998875 1 .015],1e-12);
    assert (out.yout(end,1:3),requested(s,:),1e-9);
  endfor
endfunction
