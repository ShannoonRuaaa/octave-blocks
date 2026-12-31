function test_ob_delay_cascade ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  m = 'ob_delay_cascade';
  new_system (m);
  cleanup = onCleanup (@() finish_test (m,previous));
  add_block ('simulink/Continuous/Integrator',[m '/X'],'InitialCondition','1');
  add_block ('simulink/Continuous/Transport Delay',[m '/D'],'DelayTime','.23','InitialOutput','0');
  add_block ('simulink/Continuous/Transport Delay',[m '/E'],'InitialOutput','.5');
  add_block ('simulink/Math Operations/Gain',[m '/G'],'Gain','-1');
  add_line (m,'X/1','D/1');
  add_line (m,'D/1','E/1');
  add_line (m,'E/1','G/1');
  add_line (m,'G/1','X/1');
  for signal = {'X','D','E'}
    name = ['Y' signal{1}];
    add_block ('simulink/Sinks/Out1',[m '/' name]);
    add_line (m,[signal{1} '/1'],[name '/1']);
  endfor
  set_param (m,'StopTime','1','MaxStep','.1','RelTol','1e-6','AbsTol','1e-8','SaveFormat','Array');
  % Simulink R2026b. Columns are sample count and final X, D and E.
  % The second delay is alternately longer and shorter than MaxStep.
  solvers = {'ode23','ode45'};
  delays = {'.16','.06'};
  automatic = {[46 .3569955522533449 .5393483110435033 .6859669827910977;
                24 .3852918105984224 .5752389287432645 .7220179011955219], ...
               [47 .3894414534480769 .5545395633899857 .6046516562574056;
                26 .3777894175482829 .5377384991797420 .5886525584723260]};
  for k = 1:2
    set_param ([m '/E'],'DelayTime',delays{k});
    for s = 1:2
      set_param (m,'Solver',solvers{s});
      ref = sim (m);
      assert (numel (ref.tout),automatic{k}(s,1));
      assert (ref.yout(end,:),automatic{k}(s,2:4),2e-11);
      fast = sim (m,'SimulationMode','accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (fast.tout,ref.tout,2e-11);
      assert (fast.yout,ref.yout,2e-11);
    endfor
  endfor
  % At .39 the second delay extrapolates from the .23 and .29 samples.
  times = [0 .06 .13 .23 .29 .39 .73 1];
  set_param (m,'OutputOption','SpecifiedOutputTimes','OutputTimes',mat2str (times));
  after_jump = [.9699981011284722 .9699624366695291];
  tail = {[.8891647677951389 .9699981011284722 1.616666666666668;
           .5691445798452764 .7824631864959547 .8406630773720311;
           .3771167006166084 .5371606740260342 .5862613505418222], ...
          [.8891291033361957 .9699624366695291 1.616666666666668;
           .5680320757670126 .7823712377928529 .8405688197113769;
           .3761137181989435 .5362989693892679 .5850868753503056]};
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    x = after_jump(s);
    expected = [1 0 .5; .97 0 .5; x 0 0; x 0 0; x .97 0; tail{s}];
    for mode = {'normal','accelerator','rapid-accelerator'}
      out = sim (m,'SimulationMode',mode{1});
      assert (out.SimulationMetadata.Accelerated, ! strcmp (mode{1},'normal'));
      assert (out.tout(:),times',1e-14);
      assert (out.yout,expected,2e-11);
    endfor
  endfor
  disp ('Cascaded delay histories and short-delay extrapolation matched Simulink');
endfunction

function finish_test (m,previous)
  close_system (m,0);
  ob_simulink ('compatibility',previous);
endfunction
