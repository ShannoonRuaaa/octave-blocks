function test_ob_control_roots ()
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
  if evalin ('base','exist(''ob_root_gate'',''var'')')
    saved = {evalin('base','ob_root_gate')};
  end
  cleanup = onCleanup (@() restore_table (saved));
  assignin ('base','ob_root_gate',[0 -1;.75 1;1.75 -1;3 1]);
  for kind = {'trigger','enable','reset'}
    check_body (octave,kind{1});
  end
  assignin ('base','ob_root_gate',[0 0;.5 1;1 0;1.5 0;2 -1;2.5 0;3 1]);
  check_body (octave,'plateau');
  disp ('Adaptive linear control crossings passed');
end

function restore_table (saved)
  if isempty (saved), evalin ('base','clear ob_root_gate');
  else, assignin ('base','ob_root_gate',saved{1}); end
end

function check_body (octave,kind)
  name = 'ob_control_roots';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/From Workspace','Gate','VariableName','ob_root_gate', ...
       'SampleTime','0','Interpolate','on','OutputAfterFinalValue','Holding final value');
  sub = [name '/Body'];
  if strcmp (kind,'trigger') || strcmp (kind,'plateau')
    add ('Ports & Subsystems/Triggered Subsystem','Body');
    add ('Sources/Clock','U');
    wire ('Gate/1','Body/Trigger');
    edges = {'rising','falling','either'};
    if strcmp (kind,'plateau')
      delete_line (sub,'In1/1','Out1/1');
      add ('Discrete/Unit Delay','Body/Delay','SampleTime','-1','InitialCondition','7');
      add_line (sub,'In1/1','Delay/1'); add_line (sub,'Delay/1','Out1/1');
    end
  else
    edges = {''};
    add ('Sources/Constant','U','Value','2');
    if strcmp (kind,'enable')
      add ('Ports & Subsystems/Enabled Subsystem','Body'); wire ('Gate/1','Body/Enable');
    else
      add ('Ports & Subsystems/Resettable Subsystem','Body'); wire ('Gate/1','Body/Reset');
    end
    delete_line (sub,'In1/1','Out1/1');
    add ('Continuous/Integrator','Body/X');
    add_line (sub,'In1/1','X/1'); add_line (sub,'X/1','Out1/1');
  end
  wire ('U/1','Body/1');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('Body/1','Y/1'); wire ('Body/1','Area/1'); wire ('Area/1','Z/1');
  set_param (name,'StopTime','3','MaxStep','.2','Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for edge = edges
    if ~isempty (edge{1}), set_param ([sub '/Trigger'],'TriggerType',edge{1}); end
    out = sim (name);
    t = out.tout(:); y = out.yout(:,1);
    assert (all (diff (t) > 0) && max (diff (t)) <= .2+1e-10);
    hits = [.375 1.25 2.375];
    if strcmp (kind,'enable')
      x = max (0,t-.375); z = max (0,t-1.25); w = max (0,t-2.375);
      assert (max (abs (y-2*(x-z+w))) < 1e-9);
      area = x.^2-z.^2+w.^2;
    elseif strcmp (kind,'reset')
      hits = hits([1 3]);
      area = t.^2-.75*max (0,t-.375)-4*max (0,t-2.375);
      idx = find (diff (y) < -.1)+1;
      assert (numel (idx) == 2 && max (abs (t(idx)-hits(:))) < 1e-10);
      assert (max (abs (y(idx))) < 1e-10);
    else
      if strcmp (kind,'plateau'), hits = [0 1 1.5 2.5]; end
      if strcmp (edge{1},'rising'), hits = hits([1 end]);
      elseif strcmp (edge{1},'falling'), hits = hits(2:end-1); end
      levels = hits;
      if strcmp (kind,'plateau'), levels = [7 hits(1:end-1)]; end
      idx = find (abs (diff (y)) > 1e-9)+1;
      assert (numel (idx) == numel (hits) && max (abs (t(idx)-hits(:))) < 1e-10);
      assert (max (abs (y(idx)-levels(:))) < 1e-9);
      area = zeros (size (t)); stops = [hits 3];
      for j = 1:numel (hits)
        area = area + levels(j)*max (0,min (t,stops(j+1))-hits(j));
      end
    end
    for hit = hits
      assert (sum (abs (t-hit) < 1e-10) >= 2);
    end
    assert (max (abs (out.yout(:,2)-area)) < 1e-9);
    if octave
      fast = sim (name,'SimulationMode','accelerator');
      assert (~fast.SimulationMetadata.Accelerated && isequal (fast.tout,t));
      assert (max (abs (fast.yout(:)-out.yout(:))) < 1e-9);
    end
  end
  if strcmp (kind,'trigger')
    set_param ([sub '/Trigger'],'TriggerType','rising');
    set_param (name,'StopTime','2.375');
    out = sim (name);
    assert (abs (out.yout(end,1)-2.375) < 1e-10);
    assert (abs (out.yout(end,2)-.75) < 1e-10);
    delete_line (name,'Gate/1','Body/Trigger');
    delete_block ([name '/Gate']);
    add ('Sources/In1','External');
    wire ('External/1','Body/Trigger');
    set_param (name,'LoadExternalInput','on','ExternalInput','ob_root_gate','StopTime','3');
    out = sim (name);
    t = out.tout(:);
    idx = find (diff (out.yout(:,1)) > .1)+1;
    assert (numel (idx) == 2 && max (abs (t(idx)-[.375;2.375])) < 1e-10);
    assert (abs (out.yout(end,2)-2.234375) < 1e-9);
  end
end
