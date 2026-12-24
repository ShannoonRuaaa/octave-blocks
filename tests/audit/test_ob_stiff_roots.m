function test_ob_stiff_roots ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    restore = onCleanup (@() ob_simulink ('compatibility',previous));
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  for kind = {'ramp','decay','oscillator','pair'}
    check_plant (octave,kind{1});
  end
  check_controls (octave);
  check_feedback (octave);
  disp ('Stiff state crossing comparisons passed');
end

function check_plant (octave,kind)
  name = 'ob_state_crossing';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Continuous/Integrator','X','InitialCondition','1');
  gate = 'X/1';
  switch kind
    case 'pair'
      % Two crossings of (t-.36)*(t-.39) may share an IDA step.
      set_param ([name '/X'],'InitialCondition','-.36');
      add ('Sources/Constant','Speed','Value','1');
      wire ('Speed/1','X/1');
      add ('Sources/Constant','Width','Value','-.03');
      add ('Math Operations/Sum','Second','Inputs','++');
      wire ('X/1','Second/1'); wire ('Width/1','Second/2');
      add ('Math Operations/Product','Pair');
      wire ('X/1','Pair/1'); wire ('Second/1','Pair/2');
      gate = 'Pair/1'; roots = [.36 .39]; edge = 'either'; stop = 1;
    case 'ramp'
      set_param ([name '/X'],'InitialCondition','-.375');
      add ('Sources/Constant','Speed','Value','1');
      wire ('Speed/1','X/1');
      roots = .375; edge = 'rising'; stop = 2;
    case 'decay'
      add ('Math Operations/Gain','Loss','Gain','-500');
      wire ('X/1','Loss/1'); wire ('Loss/1','X/1');
      add ('Sources/Constant','Bias','Value','-.5');
      add ('Math Operations/Sum','Threshold','Inputs','++');
      wire ('X/1','Threshold/1'); wire ('Bias/1','Threshold/2');
      gate = 'Threshold/1';
      roots = log (2)/500; edge = 'falling'; stop = 2;
    case 'oscillator'
      add ('Continuous/Integrator','Velocity');
      add ('Math Operations/Gain','Spring','Gain','-1');
      wire ('X/1','Spring/1'); wire ('Spring/1','Velocity/1'); wire ('Velocity/1','X/1');
      roots = pi/2:pi:9; edge = 'either'; stop = 9;
  end
  add ('Ports & Subsystems/Triggered Subsystem','Body');
  set_param ([name '/Body/Trigger'],'TriggerType',edge);
  wire (gate,'Body/Trigger'); wire ('Time/1','Body/1');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('Body/1','Y/1'); wire ('Body/1','Area/1'); wire ('Area/1','Z/1');
  set_param (name,'StopTime',num2str(stop),'MaxStep','.23','Solver','ode15s', ...
             'RelTol','1e-8','AbsTol','1e-10','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  if ~octave && strcmp (kind,'pair'), set_param (name,'MaxStep','.01'); end
  out = sim (name);
  t = out.tout(:); y = out.yout(:,1);
  idx = find (abs (diff (y)) > 1e-7)+1;
  fprintf ('%s hits %s\n',kind,mat2str(t(idx)',10));
  assert (numel (idx) == numel (roots) && max (abs (t(idx)-roots(:))) < 1e-6);
  assert (max (abs (y(idx)-roots(:))) < 1e-6);
  area = zeros (size (t));
  stops = [roots stop];
  for j = 1:numel (roots)
    area = area + roots(j)*max (0,min (t,stops(j+1))-roots(j));
  end
  assert (max (abs (out.yout(:,2)-area)) < 1e-5);
  if octave
    fast = sim (name,'SimulationMode','accelerator');
    assert (~fast.SimulationMetadata.Accelerated);
    assert (isequal (fast.tout,t) && isequal (fast.yout,out.yout));
  end
end

function check_controls (octave)
  name = 'ob_state_controls';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Constant','Speed','Value','1');
  add ('Continuous/Integrator','X','InitialCondition','-.375');
  wire ('Speed/1','X/1');
  add ('Sources/Constant','Bias','Value','-.04');
  add ('Math Operations/Sum','Threshold','Inputs','++');
  wire ('X/1','Threshold/1'); wire ('Bias/1','Threshold/2');
  add ('Ports & Subsystems/Enabled Subsystem','Enabled');
  add ('Ports & Subsystems/Resettable Subsystem','Restart');
  wire ('X/1','Enabled/Enable'); wire ('Threshold/1','Restart/Reset');
  for body = {'Enabled','Restart'}
    sub = [name '/' body{1}];
    delete_line (sub,'In1/1','Out1/1');
    add ('Continuous/Integrator',[body{1} '/State']);
    add_line (sub,'In1/1','State/1'); add_line (sub,'State/1','Out1/1');
    wire ('Speed/1',[body{1} '/1']);
  end
  add ('Discrete/Zero-Order Hold','Hold','SampleTime','.25');
  wire ('Enabled/1','Hold/1');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z'); add ('Sinks/Out1','W');
  wire ('Enabled/1','Y/1'); wire ('Restart/1','Z/1'); wire ('Hold/1','W/1');
  set_param (name,'StopTime','1','MaxStep','.25','Solver','ode15s','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  out = sim (name);
  t = out.tout(:);
  assert (min (abs (t-.375)) < 1e-9);
  assert (max (abs (out.yout(:,1)-max (0,t-.375))) < 1e-9);
  reset = find (diff (out.yout(:,2)) < -.1)+1;
  assert (isscalar (reset) && abs (t(reset)-.415) < 1e-9);
  elapsed = t; elapsed(reset:end) = elapsed(reset:end)-.415;
  assert (max (abs (out.yout(:,2)-elapsed)) < 1e-9);
  for tick = 0:.25:1
    idx = find (abs (t-tick) < 1e-10);
    assert (isscalar (idx) && abs (out.yout(idx,3)-max (0,tick-.375)) < 1e-9);
  end
end

function check_feedback (octave)
  % x' = 1 before the rising edge and 2 afterwards. A trial that runs
  % past the root must discard the portion computed with the old slope.
  name = 'ob_cross_feedback';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Continuous/Integrator','X','InitialCondition','-.375');
  add ('Sources/Constant','One','Value','1');
  add ('Math Operations/Sum','Speed','Inputs','++');
  add ('Ports & Subsystems/Triggered Subsystem','Body');
  add ('Sinks/Out1','Y');
  wire ('X/1','Body/Trigger'); wire ('One/1','Body/1');
  wire ('One/1','Speed/1'); wire ('Body/1','Speed/2');
  wire ('Speed/1','X/1'); wire ('X/1','Y/1');
  set_param (name,'StopTime','2','MaxStep','.37','Solver','ode15s','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  out = sim (name);
  t = out.tout(:);
  assert (min (abs (t-.375)) < 1e-9);
  assert (max (abs (out.yout(:)-(t-.375+max (0,t-.375)))) < 1e-9);
end
