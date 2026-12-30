function test_ob_table_state_roots ()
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
  if evalin ('base','exist(''ob_table_state'',''var'')')
    saved = {evalin('base','ob_table_state')};
  end
  cleanup = onCleanup (@() restore_table (saved));
  data = [(0:.5:3)' ones(7,1) [1 0 1 1 1 1 1]' [0 1 1 1 1 1 1]' [0 0 0 1 1 1 1]' [0 0 1 1 1 1 1]'];
  assignin ('base','ob_table_state',[data data(:,1)]);
  for mode = {'virtual','enabled','reset','deep'}
    check_body (octave,mode{1});
  end
  disp ('Workspace and state crossings passed');
end

function restore_table (saved)
  if isempty (saved), evalin ('base','clear ob_table_state');
  else, assignin ('base','ob_table_state',saved{1}); end
end

function check_body (octave,mode)
  name = 'ob_table_controls';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  if strcmp (mode,'virtual')
    add ('Ports & Subsystems/Subsystem','Body');
    cols = 0;
  else
    add ('Sources/From Workspace','Gate','VariableName','ob_table_state(:,[1 2])', ...
         'SampleTime','.5','Interpolate','off','OutputAfterFinalValue','Holding final value');
    if any (strcmp (mode,{'enabled','deep'}))
      add ('Ports & Subsystems/Enabled Subsystem','Body');
      wire ('Gate/1','Body/Enable'); cols = [2:4 6];
    else
      add ('Ports & Subsystems/Resettable Subsystem','Body');
      wire ('Gate/1','Body/Reset'); cols = 5;
    end
  end
  sub = [name '/Body'];
  delete_line (sub,'In1/1','Out1/1');
  add ('Sources/In1','Body/Event');
  add ('Sources/From Workspace','X','VariableName','ob_table_state(:,[1 7])', ...
       'SampleTime','0','Interpolate','on','OutputAfterFinalValue','Holding final value');
  wire ('X/1','Body/2');
  add ('Sources/Constant','Body/Rate','Value','1');
  add ('Continuous/Integrator','Body/Local','InitialCondition','-2.25');
  add ('Math Operations/Sum','Body/Threshold','Inputs','++');
  add_line (sub,'Rate/1','Local/1');
  add_line (sub,'Event/1','Threshold/1'); add_line (sub,'Local/1','Threshold/2');
  prefix = 'Body/';
  if strcmp (mode,'deep')
    % Pass the sum through another boundary and add a third ramp.
    add ('Ports & Subsystems/Enabled Subsystem','Body/Child');
    add_line (sub,'Rate/1','Child/Enable');
    add ('Sources/In1','Body/Child/ParentSum');
    add_line (sub,'In1/1','Child/1'); add_line (sub,'Threshold/1','Child/2');
    add_line (sub,'Child/1','Out1/1');
    prefix = 'Body/Child/'; sub = [sub '/Child'];
    delete_line (sub,'In1/1','Out1/1');
    add ('Sources/Constant',[prefix 'Rate'],'Value','1');
    add ('Continuous/Integrator',[prefix 'Local']);
    add ('Math Operations/Sum',[prefix 'Threshold'],'Inputs','++');
    add_line (sub,'Rate/1','Local/1');
    add_line (sub,'ParentSum/1','Threshold/1'); add_line (sub,'Local/1','Threshold/2');
  end
  add ('Ports & Subsystems/Triggered Subsystem',[prefix 'Inner']);
  add_line (sub,'Threshold/1','Inner/Trigger');
  add_line (sub,'In1/1','Inner/1'); add_line (sub,'Inner/1','Out1/1');
  wire ('Time/1','Body/1');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('Body/1','Y/1'); wire ('Body/1','Area/1'); wire ('Area/1','Z/1');
  set_param (name,'StopTime','3','MaxStep','.19','Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for col = cols
    if col > 0, set_param ([name '/Gate'],'VariableName',sprintf ('ob_table_state(:,[1 %d])',col)); end
    % Trigger when wall time plus active time reaches 2.25 seconds.
    switch col
      case {3,4}, hits = 1.375;
      case 5, hits = [1.125 1.875];
      case 6, hits = 1.625;
      otherwise, hits = 1.125;
    end
    if strcmp (mode,'deep')
      % t + 2*(t - paused) = 2.25, after the parent resumes.
      paused = .5*(col == 3 || col == 4) + (col == 6);
      hits = (2.25 + 2*paused)/3;
    end
    check_trace (name,octave,hits);
  end
  if strcmp (mode,'enabled')
    % Add the parent ramp to a quadratic local trajectory. With the
    % parent always enabled their sum is (t-.4)^2 - .015^2.
    set_param ([name '/Gate'],'VariableName','ob_table_state(:,[1 2])');
    delete_line (sub,'Rate/1','Local/1');
    set_param ([sub '/Rate'],'Value','2');
    add ('Continuous/Integrator','Body/V','InitialCondition','-1.8');
    add_line (sub,'Rate/1','V/1'); add_line (sub,'V/1','Local/1');
    set_param ([sub '/Local'],'InitialCondition','.159775');
    set_param ([sub '/Inner/Trigger'],'TriggerType','either');
    if ~octave, set_param (name,'MaxStep','.01'); end
    check_trace (name,octave,[.385 .415]);
  elseif strcmp (mode,'virtual')
    % A narrow dip in the sum returns to its initial sign in one step.
    knots = [0 .34 .38 .42 3]';
    original = evalin ('base','ob_table_state');
    restore = onCleanup (@() assignin ('base','ob_table_state',original));
    assignin ('base','ob_table_state',[knots [1;1;-1;1;1]-knots+2.25]);
    set_param ([name '/X'],'VariableName','ob_table_state');
    set_param ([sub '/Inner/Trigger'],'TriggerType','either');
    if ~octave, set_param (name,'MaxStep','.01'); end
    check_trace (name,octave,[.36 .4]);
    % A second table has independent knots and a later dip.
    assignin ('base','ob_table_state',[knots [1;1;-1;1;1]-knots+2.25 ...
                                      [0;.74;.78;.82;3] [0;0;-2;0;0]]);
    set_param ([name '/X'],'VariableName','ob_table_state(:,[1 2])');
    add ('Sources/From Workspace','Dip','VariableName','ob_table_state(:,[3 4])', ...
         'SampleTime','0','Interpolate','on','OutputAfterFinalValue','Holding final value');
    delete_line (name,'X/1','Body/2');
    add ('Math Operations/Sum','Combined','Inputs','++');
    wire ('X/1','Combined/1'); wire ('Dip/1','Combined/2');
    wire ('Combined/1','Body/2');
    check_trace (name,octave,[.36 .4 .76 .8]);
  end
end

function check_trace (name,octave,hits)
  out = sim (name);
  t = out.tout(:); y = out.yout(:,1);
  idx = find (abs (diff (y)) > 1e-8)+1;
  assert (numel (idx) == numel (hits));
  assert (max (abs (t(idx)-hits(:))) < 1e-8);
  assert (max (abs (y(idx)-hits(:))) < 1e-8);
  area = zeros (size (t)); stops = [hits 3];
  for j = 1:numel (hits)
    area = area + hits(j)*max (0,min (t,stops(j+1))-hits(j));
  end
  assert (max (abs (out.yout(:,2)-area)) < 1e-8);
  if octave
    fast = sim (name,'SimulationMode','accelerator');
    assert (~fast.SimulationMetadata.Accelerated);
    assert (isequal (fast.tout,t) && isequal (fast.yout,out.yout));
  end
end
