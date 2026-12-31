function test_ob_offset_delays ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_offset_delays';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Discrete/Unit Delay','State','InitialCondition','4');
  add ('Discrete/Delay','Single','DelayLength','1','InitialCondition','-2');
  add ('Discrete/Delay','Chain','DelayLength','3','InitialCondition','7');
  add ('Continuous/Integrator','Area');
  add ('Discrete/Delay','Inherited','DelayLength','3','InitialCondition','-5','SampleTime','-1');
  blocks = {'State','Single','Chain','Area','Inherited'};
  for k = 1:5
    sink = ['Y' num2str(k)];
    add ('Sinks/Out1',sink);
    wire ([blocks{k} '/1'],[sink '/1']);
    if k < 4, wire ('Time/1',[blocks{k} '/1']); end
  end
  wire ('State/1','Area/1');
  wire ('State/1','Inherited/1');
  set_param (name,'StopTime','2','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for offset = [3 0 1]
    rate = [4 offset]/8;
    for k = 1:3
      set_param ([name '/' blocks{k}],'SampleTime',mat2str (rate));
    end
    out = sim (name);
    expected = zeros (17,5);
    for tick = 0:16
      if tick > 0
        expected(tick+1,:) = expected(tick,:);
        expected(tick+1,4) = expected(tick,4) + expected(tick,1)/8;
      end
      if mod (tick-offset,4) == 0
        expected(tick+1,1:3) = [4 -2 7];
        if tick >= offset+4, expected(tick+1,1:2) = (tick-4)/8; end
        if tick >= offset+12, expected(tick+1,3) = (tick-12)/8; end
        expected(tick+1,5) = -5;
        if tick >= offset+12, expected(tick+1,5) = expected(tick+1-12,1); end
      end
    end
    assert (max (abs (out.yout(:)-expected(:))) < 1e-10);
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    clocks = get_param (strcat ([name '/'],blocks([1 2 3 5])),'CompiledSampleTime');
    for k = 1:4, assert (isequal (clocks{k},rate)); end
    if octave
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 2 4 7 11 16 17];
      target = expected(idx,:);
      for solver = {'rk4','ode45'}
        opts = struct ('solver',solver{1});
        r = ob_run (model,(idx-1)/8,opts);
        c = ob_accelerate (model,(idx-1)/8,opts);
        for result = {r,c}
          actual = cell2mat (result{1}.values(:,ids));
          assert (max (abs (actual(:)-target(:))) < 1e-10);
        end
      end
    else
      clear stop
    end
  end
  disp ('Offset delay and continuous integration checks passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
