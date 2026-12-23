function test_ob_mixed_clocks ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_mixed_rates';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sinks/Out1','Y');
  add ('Discrete/Unit Delay','Memory','SampleTime','-1','InitialCondition','7');
  add ('Math Operations/Sum','Merge','Inputs','++');
  add ('Discrete/Zero-Order Hold','A','SampleTime','.5');
  add ('Discrete/Zero-Order Hold','B','SampleTime','.75');
  add ('Sources/Clock','Time');
  wire ('Time/1','A/1');
  wire ('Time/1','B/1');
  wire ('A/1','Merge/1');
  wire ('B/1','Merge/2');
  wire ('Merge/1','Memory/1');
  wire ('Memory/1','Y/1');
  add ('Math Operations/Product','Multiply');
  add ('Discrete/Unit Delay','Previous','SampleTime','-1','InitialCondition','-2');
  add ('Sinks/Out1','Z');
  wire ('A/1','Multiply/1');
  wire ('B/1','Multiply/2');
  wire ('Multiply/1','Previous/1');
  wire ('Previous/1','Z/1');
  set_param (name,'StopTime','2','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for period = {'.75','1','.5','.375'}
    set_param ([name '/B'],'SampleTime',period{1});
    out = sim (name);
    b = str2double (period{1});
    dt = gcd (4,round (8*b))/8;
    t = (0:.125:2)';
    prior = dt*(floor (t/dt)-1);
    left = .5*floor (prior/.5);
    right = b*floor (prior/b);
    expected = [left+right left.*right];
    expected(t<dt,:) = repmat ([7 -2],sum (t<dt),1);
    assert (isequal (out.yout,expected));
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    clocks = get_param (strcat ([name '/'],{'Merge','Memory','Y','Multiply','Previous','Z'}),'CompiledSampleTime');
    for k = 1:numel (clocks)
      assert (isequal (clocks{k},[dt 0]));
    end
    if octave
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      for solver = {'rk4','ode45'}
        opts = struct ('solver',solver{1});
        idx = [1 2 6 9 14 17];
        r = ob_run (model,t(idx)',opts);
        c = ob_accelerate (model,t(idx)',opts);
        assert (isequal (cell2mat (r.values(:,ids)),expected(idx,:)));
        assert (isequal (cell2mat (c.values(:,ids)),expected(idx,:)));
      end
    end
    if ~octave, clear stop; end
  end
  disp ('Mixed arithmetic sample times passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
