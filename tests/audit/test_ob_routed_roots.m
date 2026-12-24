function test_ob_routed_roots ()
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
  if evalin ('base','exist(''ob_nested_data'',''var'')')
    saved = {evalin('base','ob_nested_data')};
  end
  cleanup = onCleanup (@() restore_table (saved));
  data = [(0:.5:3)' ones(7,1) [1 0 1 1 1 1 1]' [0 1 1 1 1 1 1]' [0 0 0 1 1 1 1]' [-1 -.25 .75 .25 -.75 -.25 .75]' [0 0 1 1 1 1 1]'];
  assignin ('base','ob_nested_data',data);
  for mode = {'virtual','enabled','reset','nested'}
    check_body (octave,mode{1});
  end
  disp ('Routed control crossings passed');
end

function restore_table (saved)
  if isempty (saved), evalin ('base','clear ob_nested_data');
  else, assignin ('base','ob_nested_data',saved{1}); end
end

function check_body (octave,mode)
  name = 'ob_nested_controls';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  if strcmp (mode,'virtual')
    add ('Ports & Subsystems/Subsystem','Body');
    cols = 0;
  else
    add ('Sources/From Workspace','Gate','VariableName','ob_nested_data(:,[1 2])', ...
         'SampleTime','.5','Interpolate','off','OutputAfterFinalValue','Holding final value');
    if any (strcmp (mode,{'enabled','nested'}))
      add ('Ports & Subsystems/Enabled Subsystem','Body');
      wire ('Gate/1','Body/Enable'); cols = [2:4 7];
    else
      add ('Ports & Subsystems/Resettable Subsystem','Body');
      wire ('Gate/1','Body/Reset'); cols = 5;
    end
  end
  sub = [name '/Body'];
  delete_line (sub,'In1/1','Out1/1');
  add ('Sources/In1','Body/Event');
  add ('Sources/Constant','Speed','Value','1');
  add ('Continuous/Integrator','X','InitialCondition','-.625');
  wire ('Speed/1','X/1'); wire ('X/1','Body/2');
  data = 'In1/1'; gate = 'Event/1'; prefix = 'Body/';
  if strcmp (mode,'nested')
    % Reverse the data ports at the second boundary.
    add ('Ports & Subsystems/Subsystem','Body/Relay');
    add ('Sources/In1','Body/Relay/Value');
    add_line (sub,'Event/1','Relay/1'); add_line (sub,'In1/1','Relay/2');
    add_line (sub,'Relay/1','Out1/1');
    sub = [sub '/Relay']; prefix = 'Body/Relay/';
    delete_line (sub,'In1/1','Out1/1');
    data = 'Value/1'; gate = 'In1/1';
  end
  add ('Ports & Subsystems/Triggered Subsystem',[prefix 'Inner']);
  set_param ([sub '/Inner/Trigger'],'TriggerType','either');
  add_line (sub,gate,'Inner/Trigger');
  add_line (sub,data,'Inner/1'); add_line (sub,'Inner/1','Out1/1');
  wire ('Time/1','Body/1');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('Body/1','Y/1'); wire ('Body/1','Area/1'); wire ('Area/1','Z/1');
  set_param (name,'StopTime','3','MaxStep','.19','Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for table = [false true]
    if table
      delete_line (name,'X/1','Body/2'); delete_line (name,'Speed/1','X/1');
      delete_block ([name '/X']); delete_block ([name '/Speed']);
      add ('Sources/From Workspace','Trace','VariableName','ob_nested_data(:,[1 6])', ...
           'SampleTime','0','Interpolate','on','OutputAfterFinalValue','Holding final value');
      wire ('Trace/1','Body/2');
    end
    for col = cols
      if col > 0, set_param ([name '/Gate'],'VariableName',sprintf ('ob_nested_data(:,[1 %d])',col)); end
      out = sim (name);
      t = out.tout(:); y = out.yout(:,1);
      hits = .625;
      if table, hits = [.625 1.625 2.625]; end
      % After a pause the trigger remembers its previous sign. A
      % previously inactive parent seeds the history on its first hit.
      if col == 3, hits(1) = 1; end
      if col == 7, hits(1) = []; end
      idx = find (abs (diff (y)) > 1e-8)+1;
      assert (numel (idx) == numel (hits));
      if ~isempty (hits)
        assert (max (abs (t(idx)-hits(:))) < 1e-9);
        assert (max (abs (y(idx)-hits(:))) < 1e-9);
      end
      area = zeros (size (t)); stops = [hits 3];
      for j = 1:numel (hits)
        area = area + hits(j)*max (0,min (t,stops(j+1))-hits(j));
      end
      assert (max (abs (out.yout(:,2)-area)) < 1e-9);
      if octave
        fast = sim (name,'SimulationMode','accelerator');
        assert (~fast.SimulationMetadata.Accelerated);
        assert (isequal (fast.tout,t) && isequal (fast.yout,out.yout));
      end
    end
  end
end
