function test_ob_delay_sources ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  cleanup = onCleanup (@() ob_simulink ('compatibility',previous));
  check_source ('Clock');
  check_source ('From Workspace');
  check_workspace_trigger ();
  disp ('Adaptive delay history matched Clock and interpolated workspace sources');
endfunction

function check_workspace_trigger ()
  m = 'ob_delay_workspace_trigger';
  new_system (m);
  cleanup = onCleanup (@() close_system (m,0));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[m '/' id],varargin{:});
  add ('Continuous/Integrator','X','InitialCondition','1');
  add ('Continuous/Transport Delay','D','DelayTime','.23','InitialOutput','-.375');
  add ('Math Operations/Gain','G','Gain','-1');
  add ('Ports & Subsystems/Triggered Subsystem','B');
  add ('Continuous/Integrator','U','InitialCondition','-.375');
  add ('Sources/Constant','Rate','Value','1');
  add ('Sources/From Workspace','W','VariableName','[0 -.605; 1 .395]');
  add_line (m,'Rate/1','U/1');
  add_line (m,'U/1','D/1');
  add_line (m,'W/1','B/Trigger');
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
    hit = find (out.yout(:,3) > 0,1);
    assert (out.tout(hit),.605,1e-12);
    assert (out.yout(end,:),[.90915 .395 .23 .625],1e-12);
  endfor
endfunction

function check_source (source)
  m = 'ob_delay_sources';
  new_system (m);
  cleanup = onCleanup (@() close_system (m,0));
  add_block (['simulink/Sources/' source],[m '/T']);
  % Simulink R2026b refs. Automatic rows give count, state and delay.
  % Requested rows are independent runs with additional solver boundaries.
  if (strcmp (source,'Clock'))
    automatic = [15 1.296449218750000 .77; 12 1.296487223511606 .77];
    states = [1.012799656494767 1.124999656494767 1.296449656494767;
              1.012810706652896 1.125010706652896 1.296460706652896];
    delayed = [.16 .5 .77];
  else
    set_param ([m '/T'],'VariableName','[0 0; .31 .5; .7 -.2; 1 .4]');
    automatic = [31 1.129678376647370 -.06; 20 1.127872609548505 -.055853546904101];
    states = [1.020645142063663 1.136142802979530 1.123067621267421;
              1.020654562970828 1.139696472514480 1.129152609728316];
    delayed = [.258064516129032 .158974358974359 -.06];
  endif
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
    assert (ref.yout(end,:),automatic(s,2:3),1e-9);
    fast = sim (m,'SimulationMode','accelerator');
    assert (fast.SimulationMetadata.Accelerated);
    assert (fast.tout,ref.tout,1e-9);
    assert (fast.yout,ref.yout,1e-9);
  endfor
  times = [0 .07 .39 .73 1];
  set_param (m,'OutputOption','SpecifiedOutputTimes','OutputTimes',mat2str (times));
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    for mode = {'normal','accelerator','rapid-accelerator'}
      out = sim (m,'SimulationMode',mode{1});
      assert (out.SimulationMetadata.Accelerated,! strcmp (mode{1},'normal'));
      assert (out.tout(:),times',1e-14);
      assert (out.yout,[1 0; 1 0; states(s,:)' delayed'],1e-9);
    endfor
  endfor
endfunction
