function test_ob_delay_expression ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  cleanup = onCleanup (@() ob_simulink ('compatibility',previous));
  check_expression (false);
  check_expression (true);
  disp ('Computed delay inputs matched Simulink at root and across virtual ports');
endfunction

function check_expression (nested)
  m = 'ob_delay_expression';
  new_system (m);
  cleanup = onCleanup (@() close_system (m,0));
  add_block ('simulink/Continuous/Integrator',[m '/X'],'InitialCondition','1');
  path = [m '/D'];
  if (nested)
    sub = path;
    add_block ('simulink/Ports & Subsystems/Subsystem',sub);
    delete_line (sub,'In1/1','Out1/1');
    path = [sub '/Lag'];
  endif
  add_block ('simulink/Continuous/Transport Delay',path,'DelayTime','.23','InitialOutput','0');
  if (nested)
    add_line (sub,'In1/1','Lag/1');
    add_line (sub,'Lag/1','Out1/1');
  endif
  add_block ('simulink/Math Operations/Gain',[m '/G'],'Gain','-1');
  add_block ('simulink/Math Operations/Product',[m '/P']);
  add_block ('simulink/Math Operations/Sum',[m '/S'],'Inputs','++');
  add_block ('simulink/Sources/Constant',[m '/C'],'Value','.25');
  add_block ('simulink/Sinks/Out1',[m '/Y']);
  add_block ('simulink/Sinks/Out1',[m '/History']);
  add_line (m,'X/1','P/1');
  add_line (m,'X/1','P/2');
  add_line (m,'P/1','S/1');
  add_line (m,'C/1','S/2');
  add_line (m,'S/1','D/1');
  add_line (m,'D/1','G/1');
  add_line (m,'G/1','X/1');
  add_line (m,'X/1','Y/1');
  add_line (m,'D/1','History/1');
  set_param (m,'StopTime','1','MaxStep','.1','RelTol','1e-6','AbsTol','1e-8','SaveFormat','Array');
  % Simulink R2026b. Delaying x^2 + .25 differs from squaring interpolated x.
  % Automatic sample count and final [x, delayed signal], then requested rows.
  solvers = {'ode23','ode45'};
  automatic = [48 .3092580721695056 .4339915887827537;
               23 .3088710713898385 .4347500825661363];
  times = [0 .07 .39 .73 1];
  requested = {[1 0; 1 0; .7999986436631945 1.25;
                .4556056847752172 .6925771125936401;
                .3094666926288226 .4342199107912604], ...
               [1 0; 1 0; .7999927543717360 1.25;
                .4555706883436784 .6925241430673763;
                .3091454838615819 .4351039866563302]};
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    ref = sim (m);
    assert (numel (ref.tout), automatic(s,1));
    assert (ref.yout(end,:), automatic(s,2:3), 1e-9);
    fast = sim (m,'SimulationMode','accelerator');
    assert (fast.SimulationMetadata.Accelerated);
    assert (fast.tout, ref.tout, 1e-9);
    assert (fast.yout, ref.yout, 1e-9);
  endfor
  set_param (m,'OutputOption','SpecifiedOutputTimes','OutputTimes',mat2str (times));
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    for mode = {'normal','accelerator','rapid-accelerator'}
      out = sim (m,'SimulationMode',mode{1});
      assert (out.SimulationMetadata.Accelerated, ! strcmp (mode{1},'normal'));
      assert (out.tout(:), times', 1e-14);
      assert (out.yout, requested{s}, 1e-9);
    endfor
  endfor
endfunction
