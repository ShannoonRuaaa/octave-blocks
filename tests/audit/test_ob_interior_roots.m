function test_ob_interior_roots ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    restore = onCleanup (@() ob_simulink ('compatibility',previous));
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  for integrated = [false true]
    check_crossings (octave,integrated);
  end
  check_parabola (octave);
  disp ('Interior control crossings passed');
end

function check_crossings (octave,integrated)
  name = 'ob_interior_crossings';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  input = 'Time/1';
  if integrated
    add ('Continuous/Integrator','X');
    add ('Sources/Constant','Speed','Value','1');
    wire ('Speed/1','X/1'); input = 'X/1';
  end
  add ('Ports & Subsystems/Triggered Subsystem','Body');
  set_param ([name '/Body/Trigger'],'TriggerType','either');
  wire ('Time/1','Body/1');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('Body/1','Y/1'); wire ('Body/1','Area/1'); wire ('Area/1','Z/1');
  set_param (name,'StopTime','1','Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  hits = [.36 .39 .58 .62];
  for j = 1:numel (hits)
    bias = ['Bias' num2str(j)]; term = ['Term' num2str(j)];
    add ('Sources/Constant',bias,'Value',num2str(-hits(j)));
    add ('Math Operations/Sum',term,'Inputs','++');
    wire (input,[term '/1']); wire ([bias '/1'],[term '/2']);
    if j == 1
      gate = [term '/1'];
      continue;
    end
    if j > 2, delete_line (name,gate,'Body/Trigger'); end
    product = ['Product' num2str(j)];
    add ('Math Operations/Product',product);
    wire (gate,[product '/1']); wire ([term '/1'],[product '/2']);
    gate = [product '/1']; wire (gate,'Body/Trigger');
    % R2026b misses paired roots at a coarse MaxStep. Use a fine
    % reference grid there and also require coarse-step recovery here.
    bounds = .01;
    if octave, bounds = [.75 .01]; end
    for bound = bounds
      set_param (name,'MaxStep',num2str (bound));
      out = sim (name);
      t = out.tout(:); y = out.yout(:,1);
      idx = find (abs (diff (y)) > 1e-7)+1;
      assert (numel (idx) == j && max (abs (t(idx)-hits(1:j)')) < 1e-8);
      assert (max (abs (y(idx)-hits(1:j)')) < 1e-8);
      stops = [hits(1:j) 1];
      area = zeros (size (t));
      for k = 1:j
        area = area + hits(k)*max (0,min (t,stops(k+1))-hits(k));
      end
      assert (max (abs (out.yout(:,2)-area)) < 1e-8);
    end
  end
end

function check_parabola (octave)
  % A turning point in a state, independent of any Product block.
  % x(t) = (t-.4)^2 +/- .015^2. Only the lower curve changes sign.
  name = 'ob_parabolic_guard';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Sources/Constant','A','Value','2');
  add ('Continuous/Integrator','V','InitialCondition','-.8');
  add ('Continuous/Integrator','X');
  wire ('A/1','V/1'); wire ('V/1','X/1');
  add ('Ports & Subsystems/Triggered Subsystem','Body');
  set_param ([name '/Body/Trigger'],'TriggerType','either');
  wire ('Time/1','Body/1'); wire ('X/1','Body/Trigger');
  add ('Sinks/Out1','Y'); wire ('Body/1','Y/1');
  bound = '.01';
  if octave, bound = '.75'; end
  set_param (name,'StopTime','1','Solver','ode45','MaxStep',bound,'SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for initial = [.159775 .160225]
    set_param ([name '/X'],'InitialCondition',num2str (initial,12));
    out = sim (name);
    t = out.tout(:); y = out.yout(:);
    if initial < .16
      idx = find (abs (diff (y)) > 1e-7)+1;
      assert (numel (idx) == 2 && max (abs (t(idx)-[.385;.415])) < 1e-8);
      assert (max (abs (y(idx)-[.385;.415])) < 1e-8);
    else
      assert (all (y == 0));
      if octave, assert (max (diff (t)) > .3); end
    end
  end
end
