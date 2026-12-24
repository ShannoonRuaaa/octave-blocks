function test_ob_event_cascade ()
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
  if evalin ('base','exist(''ob_outer_events'',''var'')')
    saved = {evalin('base','ob_outer_events')};
  end
  cleanup = onCleanup (@() restore_events (saved));
  assignin ('base','ob_outer_events',[(0:.125:3)' mod(floor((0:24)'/2),2) ...
      [0 1 0 1 0 0 1 1 0 1 0 0 1 0 1 1 1 0 0 0 1 0 1 0 0]']);
  for mode = {'triggered','combined','late_enable'}
    check_body (octave,mode{1});
  end
  disp ('Nested event execution passed');
end

function restore_events (saved)
  if isempty (saved), evalin ('base','clear ob_outer_events');
  else, assignin ('base','ob_outer_events',saved{1}); end
end

function check_body (octave, mode)
  name = 'ob_event_cascade';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Sources/From Workspace','OuterGate','VariableName','ob_outer_events(:,[1 2])', ...
       'SampleTime','.25','Interpolate','off','OutputAfterFinalValue','Holding final value');
  add ('Sources/From Workspace','InnerGate','VariableName','ob_outer_events(:,[1 3])', ...
       'SampleTime','.125','Interpolate','off','OutputAfterFinalValue','Holding final value');
  late = strcmp (mode,'late_enable');
  if late || strcmp (mode,'combined')
    add ('Ports & Subsystems/Enabled and Triggered Subsystem','Body');
    if late
      add ('Sources/Step','Active','Time','1.4','Before','0','After','1');
    else
      add ('Sources/Constant','Active','Value','1');
    end
    wire ('Active/1','Body/Enable');
  else
    add ('Ports & Subsystems/Triggered Subsystem','Body');
  end
  wire ('OuterGate/1','Body/Trigger');
  sub = [name '/Body'];
  delete_line (sub,'In1/1','Out1/1');
  add ('Sources/In1','Body/Event');
  add ('Ports & Subsystems/Triggered Subsystem','Body/Inner');
  add_line (sub,'In1/1','Inner/1');
  add_line (sub,'Event/1','Inner/Trigger');
  add_line (sub,'Inner/1','Out1/1');
  wire ('Time/1','Body/1');
  wire ('InnerGate/1','Body/2');
  add ('Sinks/Out1','Y');
  wire ('Body/1','Y/1');
  set_param (name,'StopTime','3','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  t = (0:.125:3)';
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
      if ~octave
        feval (name,[],[],[],'compile');
        stop = onCleanup (@() feval (name,[],[],[],'term'));
      end
      clocks = get_param (strcat ([name '/'],{'Body','Body/Inner','Body/Inner/In1','Y'}),'CompiledSampleTime');
      if ~octave, clear stop; end
      assert (isequal ([clocks{:}],[.25 0 -1 -1 -1 -1 .25 0]));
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
      expected = zeros (size (t));
      for j = 1:numel (hits), expected(t >= hits(j)) = values(j); end
      assert (isequal (out.tout(:),t) && isequal (out.yout,expected));
      if octave
        model = ob_simulink ('get_model',name);
        id = find (strcmp ({model.blocks.type},'Outport'));
        idx = [1 5 9 13 17 21 25];
        r = ob_run (model,t(idx)');
        c = ob_accelerate (model,t(idx)');
        for result = {r,c}
          assert (isequal (cell2mat (result{1}.values(:,id)),expected(idx)));
        end
      end
    end
  end
end
