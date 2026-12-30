function test_ob_offset_arithmetic ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_offset_arithmetic';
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
  % Each row gives A, B and the observed result clock in eighths of a second.
  cases = [4 1 6 1 2 1; 4 1 6 2 1 0; 4 0 6 1 1 0; ...
           4 3 6 3 1 0; 4 1 4 3 1 0; 4 1 4 1 4 1];
  for row = cases'
    set_param ([name '/A'],'SampleTime',mat2str (row(1:2)'/8));
    set_param ([name '/B'],'SampleTime',mat2str (row(3:4)'/8));
    out = sim (name);
    t = (0:16)'/8;
    expected = zeros (numel (t),2);
    held = [0 0];
    pending = [7 -2];
    for tick = 0:16
      if mod (tick-row(2),row(1)) == 0, held(1) = tick/8; end
      if mod (tick-row(4),row(3)) == 0, held(2) = tick/8; end
      if tick > 0, expected(tick+1,:) = expected(tick,:); end
      if mod (tick-row(6),row(5)) == 0
        expected(tick+1,:) = pending;
        pending = [sum(held) prod(held)];
      end
    end
    assert (isequal (out.yout,expected));
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    clocks = get_param (strcat ([name '/'],{'Merge','Memory','Y','Multiply','Previous','Z'}),'CompiledSampleTime');
    for k = 1:numel (clocks)
      assert (isequal (clocks{k},row(5:6)'/8));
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
  disp ('Offset arithmetic sample times passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
