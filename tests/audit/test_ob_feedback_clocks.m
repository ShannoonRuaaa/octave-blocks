function test_ob_feedback_clocks ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_feedback_clocks';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sinks/Out1','Y');
  add ('Sinks/Out1','Z');
  add ('Discrete/Unit Delay','Total','SampleTime','-1','InitialCondition','3');
  add ('Math Operations/Sum','Accumulate','Inputs','++');
  add ('Math Operations/Gain','Bridge','Gain','2');
  add ('Discrete/Unit Delay','State','SampleTime','-1','InitialCondition','4');
  add ('Math Operations/Gain','Decay','Gain','.5');
  add ('Math Operations/Sum','Left','Inputs','++');
  add ('Math Operations/Sum','Right','Inputs','++');
  add ('Discrete/Zero-Order Hold','A','SampleTime','.5');
  add ('Discrete/Zero-Order Hold','B','SampleTime','.75');
  add ('Sources/Clock','Time');
  wire ('Time/1','A/1');
  wire ('Time/1','B/1');
  wire ('A/1','Left/1');
  wire ('State/1','Decay/1');
  wire ('B/1','Left/2');
  wire ('Left/1','Right/1');
  wire ('Decay/1','Right/2');
  wire ('Right/1','State/1');
  wire ('State/1','Y/1');
  wire ('State/1','Bridge/1');
  wire ('Bridge/1','Accumulate/1');
  wire ('Total/1','Accumulate/2');
  wire ('Accumulate/1','Total/1');
  wire ('Total/1','Z/1');
  set_param (name,'StopTime','2','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  % A, B and expected state clock in eighths of a second.
  cases = [4 0 4 0 4 0; 4 0 6 0 2 0; 4 1 6 1 2 1; 4 1 6 2 1 0];
  for row = cases'
    set_param ([name '/A'],'SampleTime',mat2str (row(1:2)'/8));
    set_param ([name '/B'],'SampleTime',mat2str (row(3:4)'/8));
    out = sim (name);
    expected = zeros (17,2);
    a = 0;
    b = 0;
    state = 4;
    total = 3;
    for tick = 0:16
      if mod (tick-row(2),row(1)) == 0, a = tick/8; end
      if mod (tick-row(4),row(3)) == 0, b = tick/8; end
      if tick > 0, expected(tick+1,:) = expected(tick,:); end
      if mod (tick-row(6),row(5)) == 0
        expected(tick+1,:) = [state total];
        total = total + 2*state;
        state = .5*state + a + b;
      end
    end
    assert (isequal (out.yout,expected));
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    paths = strcat ([name '/'],{'State','Decay','Left','Right','Y','Bridge','Accumulate','Total','Z'});
    clocks = get_param (paths,'CompiledSampleTime');
    for k = 1:numel (clocks)
      assert (isequal (clocks{k},row(5:6)'/8));
    end
    if octave
      model = ob_simulink ('get_model',name);
      id = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 2 6 9 14 17];
      for solver = {'rk4','ode45'}
        opts = struct ('solver',solver{1});
        r = ob_run (model,(idx-1)/8,opts);
        c = ob_accelerate (model,(idx-1)/8,opts);
        assert (isequal (cell2mat (r.values(:,id)),expected(idx,:)));
        assert (isequal (cell2mat (c.values(:,id)),expected(idx,:)));
      end
    else
      clear stop
    end
  end
  % Injecting the two rates at separate sums inside the cycle is ambiguous.
  delete_line (name,'B/1','Left/2');
  delete_line (name,'Decay/1','Right/2');
  wire ('Decay/1','Left/2');
  wire ('B/1','Right/2');
  set_param ([name '/A'],'SampleTime','.5');
  set_param ([name '/B'],'SampleTime','.5');
  out = sim (name);
  assert (isequal (out.yout(1:4,:),repmat ([4 3],4,1)));
  set_param ([name '/B'],'SampleTime','.75');
  rejected = false;
  try
    sim (name);
  catch err
    rejected = ~isempty (strfind (err.message,'Inconsistent sample times'));
    if ~rejected, rethrow (err); end
  end
  assert (rejected);
  disp ('Feedback clock checks passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
