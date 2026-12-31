function test_ob_clocked_delay ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  cleanup = onCleanup (@() ob_simulink ('compatibility',previous));
  for kind = {'multirate','upstream','offset'}
    check_clock (kind{1});
  endfor
  disp ('Clocked Transport Delay matched Simulink on two rates, delayed jumps and offset holds');
endfunction

function check_clock (kind)
  m = 'ob_clocked_delay';
  new_system (m);
  cleanup = onCleanup (@() close_system (m,0));
  add_block ('simulink/Continuous/Integrator',[m '/X'],'InitialCondition','1');
  add_block ('simulink/Continuous/Transport Delay',[m '/D'],'DelayTime','.23','InitialOutput','0');
  add_block ('simulink/Math Operations/Gain',[m '/G'],'Gain','-1');
  if (strcmp (kind,'offset'))
    add_block ('simulink/Discrete/Zero-Order Hold',[m '/U'],'SampleTime','[.17 .03]');
  else
    add_block ('simulink/Discrete/Unit Delay',[m '/U'],'SampleTime','.17','InitialCondition','.5');
  endif
  outputs = {'X','D','U'};
  times = [0 .07 .17 .39 .51 .73 1];
  % Simulink R2026b. Requested columns follow outputs. Automatic rows
  % contain the accepted grid size followed by the final signal values.
  switch (kind)
    case 'multirate'
      add_block ('simulink/Discrete/Discrete-Time Integrator',[m '/V'], ...
                 'SampleTime','.11','InitialCondition','.3');
      outputs{4} = 'V';
      path = {'X','D','U','V','G','X'};
      trace = [1 0 .5 .3; .979 0 .5 .3; .9457 0 0 .355;
               .85825 .94925 0 .41; .80905 .90335 .967 .41;
               .7114041 .81315 .90335 .51637; .534677865 .6907493 .83365 .81381];
      expected = {trace,trace};
      automatic = [21 trace(end,:); 22 trace(end,:)];
    case 'upstream'
      path = {'X','U','D','G','X'};
      % The jump at .17 reaches D at .40. Include both neighboring rows.
      times = [0 .07 .17 .39 .4 .41 .51 .73 1];
      initial = [1 0 .5; 1 0 .5; 1 0 1];
      expected = {[initial; .91999795970529 .5 1; .91499795970529 1 1;
                   .90499795970529 1 1; .80499795970529 1 .94499795970529;
                   .58499795970529 1 .80499795970529;
                   .34190187563401 .80499795970529 .63499795970529], ...
                  [initial; .91992674493704 .5 1; .91492115705983 1 1;
                   .90492115705983 1 1; .80492115705983 1 .94492674493704;
                   .58492115705983 1 .80492115705983;
                   .34185127092523 .80492115705983 .63492115705983]};
      automatic = [49 .34190001900124 .80499591941059 .63499591941059;
                   37 .34183647567087 .80485348987408 .63485348987408];
    case 'offset'
      path = {'X','D','U','G','X'};
      trace = [1 0 0; 1 0 0; 1 0 0; .98 1 1; .86 1 1;
               .6422 .87 .89; .4223 .6066 .72];
      expected = {trace,trace};
      automatic = [];
  endswitch
  for k = 2:numel (path)
    add_line (m,[path{k-1} '/1'],[path{k} '/1']);
  endfor
  for signal = outputs
    name = ['Y' signal{1}];
    add_block ('simulink/Sinks/Out1',[m '/' name]);
    add_line (m,[signal{1} '/1'],[name '/1']);
  endfor
  set_param (m,'StopTime','1','MaxStep','.1','RelTol','1e-6','AbsTol','1e-8','SaveFormat','Array');
  solvers = {'ode23','ode45'};
  for s = 1:rows (automatic)
    set_param (m,'Solver',solvers{s});
    ref = sim (m);
    assert (numel (ref.tout),automatic(s,1));
    assert (ref.yout(end,:),automatic(s,2:end),2e-11);
    if (strcmp (kind,'multirate'))
      for t = [.11:.11:1 .17:.17:1]
        assert (sum (abs (ref.tout-t) < 1e-14),1);
      endfor
    endif
    fast = sim (m,'SimulationMode','accelerator');
    assert (fast.SimulationMetadata.Accelerated);
    assert (fast.tout,ref.tout,2e-11);
    assert (fast.yout,ref.yout,2e-11);
  endfor
  set_param (m,'OutputOption','SpecifiedOutputTimes','OutputTimes',mat2str (times));
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    for mode = {'normal','accelerator','rapid-accelerator'}
      out = sim (m,'SimulationMode',mode{1});
      assert (out.SimulationMetadata.Accelerated, ! strcmp (mode{1},'normal'));
      assert (out.tout(:),times',1e-14);
      assert (out.yout,expected{s},2e-11);
    endfor
  endfor
endfunction
