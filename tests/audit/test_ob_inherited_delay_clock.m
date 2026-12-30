function test_ob_inherited_delay_clock ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  cleanup = onCleanup (@() ob_simulink ('compatibility',previous));
  check_history (1);
  check_history (3);
  disp ('Inherited delay clocks matched Simulink on continuous and multirate feedback');
endfunction

function check_history (stages)
  m = 'ob_inherited_delay_clock';
  new_system (m);
  cleanup = onCleanup (@() close_system (m,0));
  add_block ('simulink/Continuous/Integrator',[m '/X'],'InitialCondition','1');
  add_block ('simulink/Continuous/Transport Delay',[m '/D'],'DelayTime','.23','InitialOutput','0');
  add_block ('simulink/Math Operations/Gain',[m '/G'],'Gain','-1');
  % Simulink R2026b. Columns are X, continuous delay D and sampled output U.
  if (stages == 1)
    add_block ('simulink/Discrete/Unit Delay',[m '/U'],'SampleTime','-1','InitialCondition','.5');
    trace = [1 0 .5; .99 0 0; .99 0 0; .8612 .99 .99; .7424 .9701 .99;
             .546499 .7523 .782; .36962861 .516011 .531057];
  else
    add_block ('simulink/Discrete/Delay',[m '/U'],'DelayLength','3', ...
               'SampleTime','-1','InitialCondition','.5');
    trace = [1 0 .5; .97 0 0; .97 0 0; .8818 .97 .97; .7654 .97 .97;
             .560343 .7751 .843; .36787317 .527399 .577397];
  endif
  add_line (m,'X/1','D/1');
  add_line (m,'D/1','U/1');
  add_line (m,'U/1','G/1');
  add_line (m,'G/1','X/1');
  for signal = {'X','D','U'}
    name = ['Y' signal{1}];
    add_block ('simulink/Sinks/Out1',[m '/' name]);
    add_line (m,[signal{1} '/1'],[name '/1']);
  endfor
  set_param (m,'StopTime','1','MaxStep','.1','RelTol','1e-6','AbsTol','1e-8','SaveFormat','Array');
  solvers = {'ode23','ode45'};
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    assert (get_param ([m '/D'],'CompiledSampleTime'),[0 0]);
    assert (get_param ([m '/U'],'CompiledSampleTime'),[.02 0],1e-14);
    grid = 0:.02:1;
    if (s == 1), grid = [0 .016 grid(2:end)]; endif
    for mode = {'normal','accelerator'}
      out = sim (m,'SimulationMode',mode{1});
      assert (out.SimulationMetadata.Accelerated, ! strcmp (mode{1},'normal'));
      assert (out.tout(:),grid',1e-13);
      assert (out.yout(end,:),trace(end,:),2e-12);
    endfor
  endfor
  times = [0 .07 .17 .39 .51 .73 1];
  set_param (m,'OutputOption','SpecifiedOutputTimes','OutputTimes',mat2str (times));
  for s = 1:2
    set_param (m,'Solver',solvers{s});
    for mode = {'normal','accelerator','rapid-accelerator'}
      out = sim (m,'SimulationMode',mode{1});
      assert (out.SimulationMetadata.Accelerated, ! strcmp (mode{1},'normal'));
      assert (out.tout(:),times',1e-14);
      assert (out.yout,trace,2e-12);
    endfor
  endfor
  if (stages != 1), return; endif
  set_param (m,'MaxStep','.007');
  assert (get_param ([m '/U'],'CompiledSampleTime'),[.007 0],1e-14);
  set_param (m,'StopTime','2','MaxStep','.2');
  assert (get_param ([m '/U'],'CompiledSampleTime'),[.04 0],1e-14);
  set_param (m,'Solver','ode4','FixedStep','.05');
  assert (get_param ([m '/U'],'CompiledSampleTime'),[.05 0],1e-14);
  set_param (m,'Solver','ode23','StopTime','1','MaxStep','.1');
  delete_line (m,'U/1','G/1');
  add_block ('simulink/Discrete/Discrete-Time Integrator',[m '/V'], ...
             'SampleTime','.11','InitialCondition','.3');
  add_line (m,'U/1','V/1');
  add_line (m,'V/1','G/1');
  assert (get_param ([m '/U'],'CompiledSampleTime'),[.11 0],1e-14);
  out = sim (m);
  assert (out.yout(end,:),[.53345725 .69795485 .76463],2e-12);
endfunction
