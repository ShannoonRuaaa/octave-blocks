function test_ob_control_crossings ()
  % Variable-step runs locate enable, trigger and reset instants by default.
  % Runs in Octave (R2026b profile) and in Simulink. Every expected value
  % follows from the exact zero crossings of two sine waves.
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    restore = onCleanup (@() ob_simulink ('compatibility',previous));
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  check_triggered (octave);
  check_enabled (octave);
  check_nested (octave);
  check_merge (octave);
  check_start_time (octave);
  check_settings (octave);
  check_unsupported_blocks (octave);
  if octave
    check_outputs ();
    check_native ();
  end
  disp ('Located subsystem controls passed');
end

function check_triggered (octave)
  t = (0:.25:3)';
  [fall,rise] = edges ();
  both = sort ([rise fall]);
  found = {rise,fall,both};
  types = {'rising','falling','either'};
  for k = 1:3
    for unrelated = [false true]
      % An If block that reads another signal must not change the result.
      name = start_model ('ob_cross_trigger',octave);
      cleanup = onCleanup (@() close_system (name,0));
      body (name,'Body','Triggered');
      set_param ([name '/Body/Trigger'],'TriggerType',types{k});
      if unrelated, unrelated_choice (name); end
      connect (name,'S/1','Body/Trigger','Body/1');
      compare (sim (name),last_edge (t,found{k}),types{k});
      clear cleanup;
    end
  end
  % Both controls of one body are located.
  name = start_model ('ob_cross_combined',octave);
  cleanup = onCleanup (@() close_system (name,0));
  body (name,'Body','Enabled and Triggered');
  set_param ([name '/Body/Trigger'],'TriggerType','either');
  add_line (name,'C/1','Body/Enable');
  connect (name,'S/1','Body/Trigger','Body/1');
  compare (sim (name),last_edge (t,fall),'enabled and triggered');
end

function check_enabled (octave)
  % The held value is the input at the instant the subsystem stops.
  t = (0:.25:3)';
  [fall,rise] = edges ();
  name = start_model ('ob_cross_enabled',octave);
  cleanup = onCleanup (@() close_system (name,0));
  body (name,'Body','Enabled');
  add_block ('simulink/Continuous/Integrator',[name '/Area']);
  connect (name,'S/1','Body/Enable','Body/1');
  add_block ('simulink/Sinks/Out1',[name '/Total']);
  add_line (name,'Body/1','Area/1'); add_line (name,'Area/1','Total/1');
  [held,area] = gated_time (t,[0 rise],fall);
  compare (sim (name),[held area],'enabled');
  clear cleanup;
  % A logical control jumps where the compared signals cross.
  name = start_model ('ob_cross_logical',octave);
  cleanup = onCleanup (@() close_system (name,0));
  body (name,'Body','Enabled');
  add_block ('simulink/Sources/Constant',[name '/Level'],'Value','.5');
  add_block ('simulink/Logic and Bit Operations/Relational Operator',[name '/Compare'],'Operator','>');
  add_line (name,'S/1','Compare/1'); add_line (name,'Level/1','Compare/2');
  connect (name,'Compare/1','Body/Enable','Body/1');
  crossing = ([1 5 13 17]*pi/6-.3)/4;
  compare (sim (name),gated_time (t,[0 crossing(3)],crossing([2 4])),'logical');
  clear cleanup;
  % An Integrator inside the body, reset at each rising edge instead.
  name = start_model ('ob_cross_reset',octave);
  cleanup = onCleanup (@() close_system (name,0));
  body (name,'Body','Resettable');
  delete_line ([name '/Body'],'In1/1','Out1/1');
  add_block ('simulink/Continuous/Integrator',[name '/Body/State']);
  add_line ([name '/Body'],'In1/1','State/1'); add_line ([name '/Body'],'State/1','Out1/1');
  connect (name,'S/1','Body/Reset','Body/1');
  compare (sim (name),(t.^2-last_edge (t,rise).^2)/2,'resettable');
end

function check_nested (octave)
  % Both the parent and its child stop the inner body.
  t = (0:.25:3)';
  fall = edges ();
  opens = (2*pi-1.2)/2.5;
  for kind = {'Subsystem','Enabled Subsystem'}
    name = start_model ('ob_cross_nested',octave);
    cleanup = onCleanup (@() close_system (name,0));
    add_block (['simulink/Ports & Subsystems/' kind{1}],[name '/Body']);
    parent = [name '/Body'];
    delete_line (parent,'In1/1','Out1/1');
    add_block ('simulink/Sources/In1',[parent '/In2']);
    body (parent,'Inner','Enabled');
    add_line (parent,'In1/1','Inner/1'); add_line (parent,'In2/1','Inner/Enable');
    add_line (parent,'Inner/1','Out1/1');
    if strcmp (kind{1},'Subsystem')
      [unused,rise] = edges ();
      expected = gated_time (t,[0 rise],fall);
    else
      add_line (name,'C/1','Body/Enable');
      expected = gated_time (t,[0 opens],fall);
    end
    connect (name,'S/1','Body/2','Body/1');
    compare (sim (name),expected,kind{1});
    clear cleanup;
  end
  % A body below a triggered parent runs only with its parent.
  name = start_model ('ob_cross_parent',octave);
  cleanup = onCleanup (@() close_system (name,0));
  add_block ('simulink/Ports & Subsystems/Triggered Subsystem',[name '/Body']);
  parent = [name '/Body'];
  set_param ([parent '/Trigger'],'TriggerType','either');
  delete_line (parent,'In1/1','Out1/1');
  add_block ('simulink/Sources/In1',[parent '/In2']);
  body (parent,'Inner','Enabled');
  add_line (parent,'In1/1','Inner/1'); add_line (parent,'In2/1','Inner/Enable');
  add_line (parent,'Inner/1','Out1/1');
  add_line (name,'C/1','Body/2');
  connect (name,'S/1','Body/Trigger','Body/1');
  compare (sim (name),last_edge (t,fall),'triggered parent');
end

function check_merge (octave)
  % The first branch runs above .5, the second one below -.5, and neither
  % between them, where the most recent branch keeps its last value.
  t = (0:.25:3)';
  at = @(angle) (angle-.3)/4;
  for unrelated = [false true]
    name = start_model ('ob_cross_merge',octave);
    cleanup = onCleanup (@() close_system (name,0));
    add_block ('simulink/Math Operations/Gain',[name '/Down'],'Gain','-1');
    add_block ('simulink/Math Operations/Gain',[name '/Low'],'Gain','-1');
    add_block ('simulink/Math Operations/Bias',[name '/Above'],'Bias','-.5');
    add_block ('simulink/Math Operations/Bias',[name '/Below'],'Bias','-.5');
    add_line (name,'T/1','Down/1'); add_line (name,'S/1','Low/1');
    add_line (name,'S/1','Above/1'); add_line (name,'Low/1','Below/1');
    body (name,'Body','Enabled'); body (name,'Other','Triggered');
    add_block ('simulink/Signal Routing/Merge',[name '/Merge']);
    add_line (name,'Down/1','Other/1'); add_line (name,'Below/1','Other/Trigger');
    add_line (name,'Body/1','Merge/1'); add_line (name,'Other/1','Merge/2');
    if unrelated, unrelated_choice (name); end
    connect (name,'Above/1','Body/Enable','Merge/1');
    starts = [0 at(2*pi+pi/6)]; stops = [at(5*pi/6) at(2*pi+5*pi/6)];
    expected = gated_time (t,starts,stops);
    for low = [at(7*pi/6) at(2*pi+7*pi/6)]
      later = t >= low & (t < starts(2) | low > starts(2));
      expected(later) = -low;
    end
    compare (sim (name),expected,'merge');
    clear cleanup;
  end
end

function check_start_time (octave)
  t = (.6:.25:3.1)';
  [fall,rise] = edges ();
  name = start_model ('ob_cross_start',octave);
  cleanup = onCleanup (@() close_system (name,0));
  set_param (name,'StartTime','.6','StopTime','3.1','OutputTimes','.6:.25:3.1');
  body (name,'Body','Enabled'); body (name,'Edge','Triggered');
  set_param ([name '/Edge/Trigger'],'TriggerType','either');
  add_line (name,'T/1','Edge/1'); add_line (name,'S/1','Edge/Trigger');
  connect (name,'S/1','Body/Enable','Body/1');
  add_block ('simulink/Sinks/Out1',[name '/Total']);
  add_line (name,'Edge/1','Total/1');
  third = (4*pi-.3)/4;
  compare (sim (name),[gated_time(t,[0 rise third],[fall Inf]) last_edge(t,sort ([fall rise third]))],'start time');
end

function check_settings (octave)
  % ZeroCross of the control port and DisableAll test the control at the
  % solver steps instead. EnableAll overrides the block setting.
  name = start_model ('ob_cross_settings',octave);
  cleanup = onCleanup (@() close_system (name,0));
  body (name,'Body','Enabled'); body (name,'Edge','Triggered');
  add_line (name,'T/1','Edge/1'); add_line (name,'C/1','Edge/Trigger');
  connect (name,'S/1','Body/Enable','Body/1');
  add_block ('simulink/Sinks/Out1',[name '/Total']);
  add_line (name,'Edge/1','Total/1');
  assert (strcmp (get_param ([name '/Body/Enable'],'ZeroCross'),'on'));
  assert (strcmp (get_param ([name '/Edge/Trigger'],'ZeroCross'),'on'));
  located = sim (name);
  set_param (name,'ZeroCrossControl','DisableAll');
  sampled = sim (name);
  assert (max (max (abs (located.yout-sampled.yout))) > 1e-3);
  set_param (name,'ZeroCrossControl','UseLocalSettings');
  set_param ([name '/Body/Enable'],'ZeroCross','off');
  mixed = sim (name);
  % The trigger alone is still located.
  assert (max (abs (mixed.yout(:,2)-located.yout(:,2))) < 1e-9);
  assert (max (abs (mixed.yout(:,1)-located.yout(:,1))) > 1e-3);
  set_param ([name '/Edge/Trigger'],'ZeroCross','off');
  local = sim (name);
  assert (isequal (local.yout,sampled.yout));
  set_param (name,'ZeroCrossControl','EnableAll');
  all_blocks = sim (name);
  assert (max (max (abs (all_blocks.yout-located.yout))) < 1e-9);
end

function check_unsupported_blocks (octave)
  % Octave Blocks cannot locate events beside these blocks. Such a model
  % runs, tests its controls at the output times and says so.
  t = (0:.25:3)';
  [unused,rise] = edges ();
  for kind = {'delay','limited'}
    name = start_model ('ob_cross_unsupported',octave);
    cleanup = onCleanup (@() close_system (name,0));
    body (name,'Body','Triggered');
    if strcmp (kind{1},'delay')
      add_block ('simulink/Continuous/Transport Delay',[name '/Block'],'DelayTime','.1');
    else
      add_block ('simulink/Continuous/Integrator',[name '/Block'],'LimitOutput','on','UpperSaturationLimit','1');
    end
    add_block ('simulink/Sinks/Terminator',[name '/End']);
    add_line (name,'S/1','Block/1'); add_line (name,'Block/1','End/1');
    connect (name,'S/1','Body/Trigger','Body/1');
    out = sim (name);
    if octave
      % Only the default setting warns: DisableAll asks for output times.
      strict = onCleanup (@() warning ('on','ob_simulink:UnlocatedControls'));
      warning ('error','ob_simulink:UnlocatedControls');
      failed = '';
      try
        sim (name);
      catch failure
        failed = failure.identifier;
      end
      assert (strcmp (failed,'ob_simulink:UnlocatedControls'));
      set_param (name,'ZeroCrossControl','DisableAll');
      off = sim (name);
      clear strict;
      assert (isequal (out.yout,off.yout));
      set_param (name,'ZeroCrossControl','EnableAll');
      failed = '';
      try
        sim (name);
      catch failure
        failed = failure.identifier;
      end
      assert (strcmp (failed,'octave_blocks:unsupported_block'));
    else
      compare (out,last_edge (t,rise),kind{1});
    end
    clear cleanup;
  end
end

function check_outputs ()
  % The other ways to run the same diagram use the located instants too.
  t = (0:.25:3)';
  [fall,rise] = edges ();
  name = start_model ('ob_cross_outputs',true);
  cleanup = onCleanup (@() close_system (name,0));
  body (name,'Body','Enabled'); body (name,'Edge','Triggered');
  add_line (name,'T/1','Edge/1'); add_line (name,'S/1','Edge/Trigger');
  connect (name,'S/1','Body/Enable','Body/1');
  add_block ('simulink/Sinks/Out1',[name '/Total']);
  add_line (name,'Edge/1','Total/1');
  expected = [gated_time(t,[0 rise],fall) last_edge(t,rise)];
  compare (sim (name,'SimulationMode','accelerator'),expected,'accelerator');
  [model,unused,options] = ob_simulink ('get_model',name);
  assert (options.zero_crossings);
  ids = find (strcmp ({model.blocks.type},'Outport'));
  direct = ob_run (model,t',options);
  assert (max (max (abs (cell2mat (direct.values(:,ids))-expected))) < 1e-9);
  % A few output times do not hide the edges between them.
  coarse = sim (name,'OutputTimes','[0 3]','MaxStep','auto');
  assert (max (abs (coarse.yout(2,:)-expected(end,:))) < 1e-9);
  % Saving keeps the port setting and nothing of the located run.
  set_param ([name '/Edge/Trigger'],'ZeroCross','off');
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name,file);
  before = sim (name);
  clear cleanup;
  load_system (file);
  [unused,loaded] = fileparts (file);
  cleanup = onCleanup (@() close_system (loaded,0));
  assert (strcmp (get_param ([loaded '/Edge/Trigger'],'ZeroCross'),'off'));
  assert (strcmp (get_param ([loaded '/Body/Enable'],'ZeroCross'),'on'));
  after = sim (loaded);
  assert (isequal (after.yout,before.yout));
  set_param (loaded,'Solver','ode4','FixedStep','.05');
  sim (loaded);
end

function check_native ()
  % Native runs keep testing controls at the output times.
  ob_simulink ('compatibility','native');
  restore = onCleanup (@() ob_simulink ('compatibility','R2026b'));
  name = start_model ('ob_cross_native',true);
  cleanup = onCleanup (@() close_system (name,0));
  body (name,'Body','Enabled');
  connect (name,'S/1','Body/Enable','Body/1');
  out = sim (name);
  set_param (name,'ZeroCrossControl','DisableAll');
  off = sim (name);
  assert (isequal (out.yout,off.yout));
  assert (isequal (out.yout(:,1),[0 .25 .5 .5 .5 .5 1.5 1.75 2 2.25 2.25 2.25 2.25]'));
  clear cleanup;
end

function name = start_model (name, octave)
  new_system (name);
  add_block ('simulink/Sources/Clock',[name '/T']);
  add_block ('simulink/Sources/Sine Wave',[name '/S'],'Frequency','4','Phase','.3');
  add_block ('simulink/Sources/Sine Wave',[name '/C'],'Frequency','2.5','Phase','1.2');
  set_param (name,'StopTime','3','Solver','ode45','MaxStep','.1','RelTol','1e-8','SaveFormat','Array', ...
             'OutputOption','SpecifiedOutputTimes','OutputTimes','0:.25:3');
  if ~octave, set_param (name,'SaveOutput','on','ReturnWorkspaceOutputs','on'); end
end

function body (system, name, kind)
  add_block (['simulink/Ports & Subsystems/' kind ' Subsystem'],[system '/' name]);
end

function connect (name, control, port, output)
  add_line (name,'T/1','Body/1');
  add_line (name,control,port);
  add_block ('simulink/Sinks/Out1',[name '/Out']);
  add_line (name,output,'Out/1');
end

function unrelated_choice (name)
  add_block ('simulink/Ports & Subsystems/If',[name '/Choice'],'ShowElse','off');
  add_block ('simulink/Ports & Subsystems/If Action Subsystem',[name '/Chosen']);
  add_block ('simulink/Sinks/Terminator',[name '/Unused']);
  add_line (name,'C/1','Choice/1'); add_line (name,'T/1','Chosen/1');
  add_line (name,'Choice/1','Chosen/Ifaction'); add_line (name,'Chosen/1','Unused/1');
end

function [fall, rise] = edges ()
  % Zero crossings of sin (4*t+.3) up to 3 s.
  fall = ([1 3]*pi-.3)/4;
  rise = (2*pi-.3)/4;
end

function value = last_edge (t, found)
  value = zeros (size (t));
  for edge = found(found >= t(1)), value(t >= edge) = edge; end
end

function [held, area] = gated_time (t, starts, stops)
  % Time while enabled, else its value at the last stop, and its integral.
  held = zeros (size (t)); area = held;
  before = 0; last = 0; total = 0;
  for k = 1:numel (stops)
    now = t >= starts(k) & t < stops(k);
    idle = t >= before & t < starts(k);
    held(idle) = last; area(idle) = total+last*(t(idle)-before);
    total = total+last*(starts(k)-before);
    held(now) = t(now); area(now) = total+(t(now).^2-starts(k)^2)/2;
    total = total+(stops(k)^2-starts(k)^2)/2;
    before = stops(k); last = stops(k);
  end
  idle = t >= before;
  held(idle) = last; area(idle) = total+last*(t(idle)-before);
end

function compare (out, expected, label)
  difference = max (max (abs (out.yout-expected)));
  assert (isequal (size (out.yout),size (expected)) && difference < 1e-9, ...
          sprintf ('%s differs by %g',label,difference));
end
