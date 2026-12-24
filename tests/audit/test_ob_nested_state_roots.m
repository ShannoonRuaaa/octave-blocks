function test_ob_nested_state_roots ()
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
  data = [(0:.5:3)' ones(7,1) [1 0 1 1 1 1 1]' [0 1 1 1 1 1 1]' [0 0 0 1 1 1 1]'];
  assignin ('base','ob_nested_data',data);
  for mode = {'virtual','enabled','reset','continuous','deep-held','deep-reset','paired'}
    check_body (octave,mode{1});
  end
  disp ('Nested adaptive state crossings passed');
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
  elseif any (strcmp (mode,{'continuous','paired'}))
    add ('Sources/Constant','Speed','Value','1');
    add ('Continuous/Integrator','Open','InitialCondition','-.5');
    wire ('Speed/1','Open/1');
    add ('Ports & Subsystems/Enabled Subsystem','Body');
    wire ('Open/1','Body/Enable'); cols = -1;
  else
    add ('Sources/From Workspace','Gate','VariableName','ob_nested_data(:,[1 2])', ...
         'SampleTime','.5','Interpolate','off','OutputAfterFinalValue','Holding final value');
    if strcmp (mode,'enabled')
      add ('Ports & Subsystems/Enabled Subsystem','Body');
      wire ('Gate/1','Body/Enable'); cols = 2:4;
    else
      add ('Ports & Subsystems/Resettable Subsystem','Body');
      wire ('Gate/1','Body/Reset'); cols = 5;
    end
  end
  sub = [name '/Body'];
  delete_line (sub,'In1/1','Out1/1');
  body = 'Body/';
  if strncmp (mode,'deep-',5)
    add ('Ports & Subsystems/Enabled Subsystem','Body/Child');
    set_param ([name '/Body/Child/Enable'],'StatesWhenEnabling',mode(6:end));
    add ('Sources/Constant','Body/On','Value','1');
    add_line (sub,'On/1','Child/Enable');
    add_line (sub,'In1/1','Child/1'); add_line (sub,'Child/1','Out1/1');
    sub = [sub '/Child']; body = 'Body/Child/';
    delete_line (sub,'In1/1','Out1/1');
  end
  add ('Sources/Constant',[body 'Speed'],'Value','1');
  add ('Continuous/Integrator',[body 'X'],'InitialCondition','-.625');
  add ('Ports & Subsystems/Triggered Subsystem',[body 'Inner']);
  if strcmp (mode,'paired')
    % Once enabled, x = (elapsed-.4)^2 - .015^2. Both roots can lie in
    % one step. The packed state also contains the parent integrators.
    set_param ([sub '/Speed'],'Value','2');
    set_param ([sub '/X'],'InitialCondition','.159775');
    set_param ([sub '/Inner/Trigger'],'TriggerType','either');
    add ('Continuous/Integrator','Body/V','InitialCondition','-.8');
    add_line (sub,'Speed/1','V/1'); add_line (sub,'V/1','X/1');
  else
    add_line (sub,'Speed/1','X/1');
  end
  add_line (sub,'X/1','Inner/Trigger');
  add_line (sub,'In1/1','Inner/1'); add_line (sub,'Inner/1','Out1/1');
  wire ('Time/1','Body/1');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('Body/1','Y/1'); wire ('Body/1','Area/1'); wire ('Area/1','Z/1');
  set_param (name,'StopTime','3','MaxStep','.19','Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  if strcmp (mode,'paired') && ~octave
    set_param (name,'MaxStep','.01');
  end
  for col = cols
    if col > 0, set_param ([name '/Gate'],'VariableName',sprintf ('ob_nested_data(:,[1 %d])',col)); end
    out = sim (name);
    t = out.tout(:); y = out.yout(:,1);
    % The active ramp needs .625 s to reach zero. A disabled half
    % second delays its first crossing. An enabled descendant with
    % held states retains its ramp across the ancestor reset.
    if strcmp (mode,'paired')
      hits = [.885 .915];
    elseif col == 5 && ~strcmp (mode,'deep-held')
      hits = [.625 2.125];
    elseif any (col == [-1 3 4])
      hits = 1.125;
    else
      hits = .625;
    end
    idx = find (abs (diff (y)) > 1e-8)+1;
    assert (numel (idx) == numel (hits));
    assert (max (abs (t(idx)-hits(:))) < 1e-9);
    assert (max (abs (y(idx)-hits(:))) < 1e-9);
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
