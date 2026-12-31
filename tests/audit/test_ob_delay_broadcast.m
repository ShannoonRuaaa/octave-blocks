function test_ob_delay_broadcast ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  cleanup = onCleanup (@() ob_simulink ('compatibility',previous));
  check_delay (true);
  check_delay (false);
  disp ('Adaptive Transport Delay matched Simulink in both scalar expansion directions');
endfunction

function check_delay (feedback)
  m = 'ob_delay_broadcast';
  new_system (m);
  cleanup = onCleanup (@() close_system (m,0));
  add_block ('simulink/Continuous/Integrator',[m '/X'],'InitialCondition','1');
  add_block ('simulink/Continuous/Transport Delay',[m '/D'],'DelayTime','.23','InitialOutput','[3 -4]');
  if (feedback)
    set_param ([m '/X'],'InitialCondition','[1 -2]');
    set_param ([m '/D'],'InitialOutput','.5');
    add_block ('simulink/Math Operations/Gain',[m '/G'],'Gain','-1');
    add_line (m,'D/1','G/1');
  else
    add_block ('simulink/Sources/Constant',[m '/G'],'Value','-1');
  endif
  add_block ('simulink/Sinks/Out1',[m '/Y']);
  add_block ('simulink/Sinks/Out1',[m '/History']);
  add_line (m,'X/1','D/1');
  add_line (m,'G/1','X/1');
  add_line (m,'X/1','Y/1');
  add_line (m,'D/1','History/1');
  set_param (m,'StopTime','1','MaxStep','.1','RelTol','1e-6','AbsTol','1e-8','SaveFormat','Array');
  solvers = {'ode23','ode45'};
  % Simulink R2026b. Automatic rows give the count and final X and D.
  if (feedback)
    auto = [41 .3206442121154624 -.7917936933608047 .4393852615884574 -1.084656035316388;
            22 .3205135494350430 -.7915000644650863 .4400974576301269 -1.086396949834465];
    for s = 1:2
      set_param (m,'Solver',solvers{s});
      ref = sim (m);
      assert (numel (ref.tout),auto(s,1));
      assert (ref.yout(end,:),auto(s,2:end),2e-12);
      fast = sim (m,'SimulationMode','accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (fast.tout,ref.tout,2e-12);
      assert (fast.yout,ref.yout,2e-12);
    endfor
    times = [0 .07 .39 .73 1];
    common = [1 -2 .5 .5; .965 -2.035 .5 .5];
    expected = {[common;
      .7313994574613039 -1.788597287330362 .92 -2.08;
      .4640400025817419 -1.145269932219283 .6336191753548620 -1.558790975816134;
      .3206638793125267 -.7917773985891646 .4394387637828559 -1.084711979055766], ...
      [common;
      .7313904402402123 -1.788552201104345 .92 -2.08;
      .4640122000759090 -1.145227096120903 .6337851093021558 -1.559107997541199;
      .3205072137898610 -.7914419669157701 .4398998921561149 -1.085857151613081]};
  else
    times = [0 .07 .23 .39 .73 1];
    % A scalar ramp replaces both initial elements after the boundary.
    ramp = [1 3 -4; .93 3 -4; .77 3 -4; .61 .84 .84; .27 .5 .5; 0 .23 .23];
    expected = {ramp,ramp};
  endif
  set_param (m,'OutputOption','SpecifiedOutputTimes','OutputTimes',mat2str (times));
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    for mode = {'normal','accelerator','rapid-accelerator'}
      out = sim (m,'SimulationMode',mode{1});
      assert (out.SimulationMetadata.Accelerated, ! strcmp (mode{1},'normal'));
      assert (out.tout(:),times',1e-14);
      assert (out.yout,expected{s},2e-12);
    endfor
  endfor
endfunction
