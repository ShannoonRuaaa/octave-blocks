function test_ob_adaptive_cascade ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    restore = onCleanup (@() ob_simulink ('compatibility',previous));
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  saved = {};
  if evalin ('base','exist(''ob_adaptive_events'',''var'')')
    saved = {evalin('base','ob_adaptive_events')};
  end
  cleanup = onCleanup (@() restore_events (saved));
  % Linear parent rises at .25, .75, ... . The child input also
  % pulses between those events, when the child must not run.
  t = (0:.125:3)';
  outer = [-1;repmat([-1;0;1;0],6,1)];
  inner = double (mod (floor ((t+.0625)*2),2) == 1);
  inner(t == .125) = 1;
  inner(t == .625) = 0;
  inner(t == 1.125) = 1;
  assignin ('base','ob_adaptive_events',[t outer t-.0625 inner ...
      double(t >= 1.375) outer-t]);
  for mode = {'triggered','combined','late_enable','state'}
    check_body (octave,mode{1});
  end
  disp ('Adaptive event cascade passed');
end

function restore_events (saved)
  if isempty (saved), evalin ('base','clear ob_adaptive_events');
  else, assignin ('base','ob_adaptive_events',saved{1}); end
end

function check_body (octave, mode)
  name = 'ob_adaptive_cascade';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Sources/From Workspace','OuterGate','VariableName','ob_adaptive_events(:,[1 2])', ...
       'SampleTime','0','Interpolate','on','OutputAfterFinalValue','Holding final value');
  add ('Sources/From Workspace','InnerGate','VariableName','ob_adaptive_events(:,[3 4])', ...
       'SampleTime','0','Interpolate','off','OutputAfterFinalValue','Holding final value');
  late = strcmp (mode,'late_enable');
  if late || strcmp (mode,'combined')
    add ('Ports & Subsystems/Enabled and Triggered Subsystem','Body');
    if late
      add ('Sources/From Workspace','Active','VariableName','ob_adaptive_events(:,[1 5])', ...
           'SampleTime','0','Interpolate','off','OutputAfterFinalValue','Holding final value');
    else
      add ('Sources/Constant','Active','Value','1');
    end
    wire ('Active/1','Body/Enable');
  else
    add ('Ports & Subsystems/Triggered Subsystem','Body');
  end
  if strcmp (mode,'state')
    % Recover the same waveform by summing a ramp and a table.
    set_param ([name '/OuterGate'],'VariableName','ob_adaptive_events(:,[1 6])');
    add ('Sources/Constant','One','Value','1');
    add ('Continuous/Integrator','Ramp');
    add ('Math Operations/Sum','Guard','Inputs','++');
    wire ('One/1','Ramp/1'); wire ('Ramp/1','Guard/1');
    wire ('OuterGate/1','Guard/2'); wire ('Guard/1','Body/Trigger');
  else
    wire ('OuterGate/1','Body/Trigger');
  end
  sub = [name '/Body'];
  delete_line (sub,'In1/1','Out1/1');
  add ('Sources/In1','Body/Event');
  add ('Ports & Subsystems/Triggered Subsystem','Body/Inner');
  add_line (sub,'In1/1','Inner/1');
  add_line (sub,'Event/1','Inner/Trigger');
  add_line (sub,'Inner/1','Out1/1');
  % Expose a one-event delay to catch duplicate parent executions
  % even when the inner trigger sees no change.
  add ('Discrete/Unit Delay','Body/Previous','SampleTime','-1','InitialCondition','9');
  add ('Sinks/Out1','Body/History');
  add_line (sub,'In1/1','Previous/1'); add_line (sub,'Previous/1','History/1');
  wire ('Time/1','Body/1');
  wire ('InnerGate/1','Body/2');
  add ('Sinks/Out1','Y');
  wire ('Body/1','Y/1');
  add ('Continuous/Integrator','Area'); add ('Sinks/Out1','Z');
  wire ('Body/1','Area/1'); wire ('Area/1','Z/1');
  add ('Sinks/Out1','Previous');
  wire ('Body/2','Previous/1');
  set_param (name,'StopTime','3','Solver','ode45','MaxStep','.17','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for delayed = [false true]
    if delayed
      child = [sub '/Inner'];
      delete_line (child,'In1/1','Out1/1');
      add ('Discrete/Unit Delay','Body/Inner/Memory','SampleTime','-1','InitialCondition','7');
      add_line (child,'In1/1','Memory/1');
      add_line (child,'Memory/1','Out1/1');
    end
    for edge = {'rising','falling','either'}
      set_param ([sub '/Inner/Trigger'],'TriggerType',edge{1});
      out = sim (name);
      % At the outer rising edges the inner input reads 0,1,0,1,0,1.
      % Transitions between those samples cannot clock the inner memory.
      switch edge{1}
        case 'rising', hits = [.75 1.75 2.75];
        case 'falling', hits = [1.25 2.25];
        case 'either', hits = .75:.5:2.75;
      end
      % With late enable the first parent execution at 1.75 s seeds
      % the inner trigger history, including when its input is high.
      if late, hits = hits(hits > 1.75); end
      values = hits;
      if delayed, values = [7 hits(1:end-1)]; end
      t = out.tout(:); y = out.yout(:,1);
      idx = find (abs(diff(y)) > 1e-8)+1;
      fprintf ('%s %d %s %s\n',mode,delayed,edge{1},mat2str(t(idx)',9));
      assert (numel (idx) == numel (hits));
      assert (max (abs (t(idx)-hits(:))) < 1e-8);
      assert (max (abs (y(idx)-values(:))) < 1e-8);
      area = zeros (size (t)); stops = [hits 3];
      for j = 1:numel (hits)
        area = area + values(j)*max (0,min (t,stops(j+1))-hits(j));
      end
      assert (max (abs (out.yout(:,2)-area)) < 1e-8);
      parent = .25:.5:2.75;
      if late, parent = parent(parent >= 1.75); end
      memory = out.yout(:,3);
      changes = find (abs(diff(memory)) > 1e-8)+1;
      assert (numel (changes) == numel (parent));
      assert (max (abs (t(changes)-parent(:))) < 1e-8);
      assert (max (abs (memory(changes)-[9 parent(1:end-1)]')) < 1e-8);
    end
  end
end
