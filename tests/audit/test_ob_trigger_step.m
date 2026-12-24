function test_ob_trigger_step ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    restore = onCleanup (@() ob_simulink ('compatibility',previous));
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  for combined = [false true]
    check_body (octave,combined);
  end
  disp ('Triggered Step inheritance passed');
end

function check_body (octave, combined)
  name = 'ob_trigger_step';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Step','Change','Time','.61','Before','2','After','3','SampleTime','-1');
  add ('Sources/Clock','Time');
  add ('Discrete/Zero-Order Hold','Gate','SampleTime','.5');
  if combined
    add ('Ports & Subsystems/Enabled and Triggered Subsystem','Body');
    add ('Sources/Constant','Enable','Value','1');
    wire ('Enable/1','Body/Enable');
  else
    add ('Ports & Subsystems/Triggered Subsystem','Body');
  end
  add ('Discrete/Discrete-Time Integrator','X','SampleTime','-1');
  add ('Sinks/Out1','Y');
  add ('Sinks/Out1','Z');
  wire ('Change/1','Body/1'); wire ('Time/1','Gate/1');
  wire ('Gate/1','Body/Trigger'); wire ('Body/1','X/1');
  wire ('Change/1','Y/1'); wire ('X/1','Z/1');
  set_param (name,'StopTime','3','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for k = 1:6
    if k == 2
      set_param ([name '/Gate'],'SampleTime','.75');
    elseif k == 3
      set_param ([name '/Gate'],'SampleTime','[.5 .125]');
    elseif k == 4
      set_param ([name '/Gate'],'SampleTime','.75');
      add ('Discrete/Unit Delay','Delay','SampleTime','.5');
      add ('Sinks/Out1','W');
      wire ('Change/1','Delay/1'); wire ('Delay/1','W/1');
    elseif k == 5
      set_param ([name '/X'],'SampleTime','.125');
    elseif k == 6
      delete_line (name,'Change/1','Delay/1');
      delete_line (name,'Delay/1','W/1');
      delete_block ([name '/Delay']); delete_block ([name '/W']);
      delete_line (name,'Time/1','Gate/1');
      add ('Sources/Step','Pulse','Time','.8','Before','0','After','1');
      wire ('Pulse/1','Gate/1');
      set_param ([name '/Gate'],'SampleTime','[.5 .125]');
      set_param ([name '/X'],'SampleTime','-1');
    end
    out = sim (name);
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    rates = get_param (strcat ([name '/'],{'Change','Body','Body/In1','X'}),'CompiledSampleTime');
    if ~octave, clear stop; end
    gates = [.5 .75 .5 .75 .75 .5];
    sources = [.5 .75 .5 .25 .25 .5];
    offsets = [0 0 .125 0 0 .125];
    first = [.5 .75 Inf .75 .75 1.125];
    p = sources(k); offset = offsets(k);
    dt = gates(k);
    if k == 5, dt = .125; end
    expected_rates = {[p offset],[gates(k) offset],[-1 -1],[dt offset]};
    for j = 1:4
      assert (isequal (rates{j},expected_rates{j}), ...
              sprintf ('Case %d, port %d returned %s',k,j,mat2str (rates{j})));
    end
    t = (0:.125:3)';
    edge = offset + p*ceil ((.61-offset)/p);
    data = 2*(t >= offset) + (t >= edge);
    % The first positive sample only initializes the trigger in case 3.
    % In case 6 a later zero-to-positive change must still execute.
    count = max (0,floor ((t-first(k))/dt));
    expected = [data count*dt*(2+(first(k) >= edge))];
    if k == 4 || k == 5
      expected(:,3) = 2*(t >= .5) + (t >= 1.5);
    end
    assert (isequal (out.tout(:),t) && isequal (out.yout,expected));
    if octave
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 3 5 6 7 8 9 12 13 17 22 25];
      r = ob_run (model,t(idx)');
      c = ob_accelerate (model,t(idx)');
      for result = {r,c}
        assert (isequal (cell2mat (result{1}.values(:,ids)),expected(idx,:)));
      end
    end
  end
end
