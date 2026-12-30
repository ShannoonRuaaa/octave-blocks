function test_ob_integrator_clocks ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_integrator_clocks';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Discrete/Zero-Order Hold','Sample');
  add ('Discrete/Discrete-Time Integrator','Explicit','InitialCondition','4');
  add ('Discrete/Discrete-Time Integrator','Inherited','InitialCondition','-2','SampleTime','-1');
  add ('Continuous/Integrator','Area');
  add ('Discrete/Discrete-Time Integrator','Feedback','InitialCondition','1','SampleTime','-1');
  add ('Math Operations/Sum','Error','Inputs','+-');
  blocks = {'Explicit','Inherited','Area','Feedback'};
  for k = 1:4
    sink = ['Y' num2str(k)];
    add ('Sinks/Out1',sink);
    wire ([blocks{k} '/1'],[sink '/1']);
  end
  wire ('Time/1','Sample/1');
  wire ('Time/1','Explicit/1');
  wire ('Sample/1','Inherited/1');
  wire ('Inherited/1','Area/1');
  wire ('Sample/1','Error/1');
  wire ('Feedback/1','Error/2');
  wire ('Error/1','Feedback/1');
  set_param (name,'StopTime','2','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  % All hit times are exact multiples of one eighth of a second.
  for pair = [4 0; 4 3; 3 1; 2 0]'
    rate = pair'/8;
    set_param ([name '/Sample'],'SampleTime',mat2str (rate));
    set_param ([name '/Explicit'],'SampleTime',mat2str (rate));
    out = sim (name);
    expected = zeros (17,4);
    state = [4 -2];
    feedback = 1;
    for tick = 0:16
      if tick > 0
        expected(tick+1,:) = expected(tick,:);
        expected(tick+1,3) = expected(tick,3) + expected(tick,2)/8;
      end
      if mod (tick-pair(2),pair(1)) == 0
        expected(tick+1,1:2) = state;
        state = state + rate(1)*tick/8;
        expected(tick+1,4) = feedback;
        feedback = feedback + rate(1)*(tick/8-feedback);
      end
    end
    assert (max (abs (out.yout(:)-expected(:))) < 1e-10);
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    clocks = get_param (strcat ([name '/'],blocks([1 2 4])),'CompiledSampleTime');
    for k = 1:3, assert (isequal (clocks{k},rate)); end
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
  disp ('Discrete and continuous integration checks passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
