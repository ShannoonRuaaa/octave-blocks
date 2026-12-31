function test_ob_delayed_controls ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  cleanup = onCleanup (@() ob_simulink ('compatibility',previous));
  % Simulink R2026b, both solvers. Columns are X, delay, body and ramp.
  check_control ('Triggered','Trigger','-.375',.605,[.90915 .395 .23 .625]);
  check_control ('Triggered','Trigger','1',.23,[.0529 1.77 1.23 2]);
  check_control ('Enabled','Enable','-.375',.605,[.971785479166667 .395 .1688625 .625]);
  check_control ('Resettable','Reset','-.375',.605,[1.003507645833334 .395 .1688625 .625]);
  disp ('Delayed controls matched ramp crossings and initial-output jumps');
endfunction

function check_control (kind,port,initial,event,expected)
  m = 'ob_delayed_controls';
  new_system (m);
  cleanup = onCleanup (@() close_system (m,0));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[m '/' id],varargin{:});
  add ('Continuous/Integrator','X','InitialCondition','1');
  add ('Continuous/Transport Delay','D','DelayTime','.23','InitialOutput','-.375');
  add ('Math Operations/Gain','G','Gain','-1');
  add (['Ports & Subsystems/' kind ' Subsystem'],'B');
  if (! strcmp (kind,'Triggered'))
    b = [m '/B'];
    delete_line (b,'In1/1','Out1/1');
    add ('Continuous/Integrator','B/Z');
    add_line (b,'In1/1','Z/1');
    add_line (b,'Z/1','Out1/1');
  endif
  add ('Continuous/Integrator','U','InitialCondition',initial);
  add ('Sources/Constant','Rate','Value','1');
  add_line (m,'Rate/1','U/1');
  add_line (m,'U/1','D/1');
  add_line (m,'D/1',['B/' port]);
  add_line (m,'U/1','B/1');
  add_line (m,'B/1','G/1');
  add_line (m,'G/1','X/1');
  for signal = {'X','D','B','U'}
    name = ['Y' signal{1}];
    add ('Sinks/Out1',name);
    add_line (m,[signal{1} '/1'],[name '/1']);
  endfor
  set_param (m,'StopTime','1','MaxStep','.1','RelTol','1e-6','AbsTol','1e-8','SaveFormat','Array');
  for solver = {'ode23','ode45'}
    set_param (m,'Solver',solver{1});
    out = sim (m);
    before = find (out.yout(:,2) < 0,1,'last');
    after = find (out.yout(:,2) > 0,1);
    assert (out.tout([before after])(:),[event;event],1e-12);
    if (strcmp (kind,'Triggered'))
      assert (out.yout(before,3),0);
      assert (out.yout(after,3),expected(3),1e-12);
    elseif (strcmp (kind,'Resettable'))
      assert (out.yout(before,3),-.0438625,1e-12);
      assert (out.yout(after,3),0,1e-12);
    endif
    assert (out.yout(end,:),expected,1e-12);
  endfor
endfunction
