function test_ob_auto_integrator ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_auto_integrator';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Discrete/Discrete-Time Integrator','State','InitialCondition','1', ...
       'IntegratorMethod','Integration: Trapezoidal','SampleTime','-1');
  add ('Sinks/Out1','Y');
  wire ('Time/1','State/1');
  wire ('State/1','Y/1');
  add ('Sources/Constant','Two','Value','2');
  add ('Discrete/Discrete-Time Integrator','Counter','SampleTime','-1');
  add ('Sinks/Out1','Count');
  wire ('Two/1','Counter/1');
  wire ('Counter/1','Count/1');
  set_param (name,'Solver','ode4','FixedStep','auto','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for k = 1:7
    if k == 3
      add ('Discrete/Zero-Order Hold','A','SampleTime','.5');
      add ('Sinks/Out1','Aout');
      wire ('Time/1','A/1');
      wire ('A/1','Aout/1');
    elseif k == 4
      add ('Discrete/Zero-Order Hold','B','SampleTime','.75');
      add ('Sinks/Out1','Bout');
      wire ('Time/1','B/1');
      wire ('B/1','Bout/1');
    elseif k == 5
      set_param ([name '/A'],'SampleTime','[.5 .125]');
    elseif k == 6
      add ('Continuous/Integrator','Area');
      add ('Sinks/Out1','Z');
      wire ('State/1','Area/1');
      wire ('Area/1','Z/1');
    elseif k == 7
      set_param ([name '/B'],'SampleTime','.25');
      set_param (name,'FixedStep','.125');
    end
    stops = [2 10 3 3 3 3 3];
    set_param (name,'StopTime',num2str (stops(k)));
    out = sim (name);
    steps = [.04 .2 .5 .25 .125 .125 .125];
    dt = steps(k);
    t = (0:dt:stops(k))';
    assert (numel (out.tout) == numel (t) && max (abs (out.tout(:)-t)) < 1e-11);
    expected = 1 + t.^2/2;
    assert (max (abs (out.yout(:,1)-expected)) < 1e-10);
    count = 2*t;
    assert (max (abs (out.yout(:,2)-count)) < 1e-10);
    if k >= 6
      area = dt*[0;cumsum(expected(1:end-1))];
      assert (max (abs (out.yout(:,end)-area)) < 1e-10);
    end
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    clocks = get_param ({[name '/State'],[name '/Y']},'CompiledSampleTime');
    for j = 1:2, assert (isequal (clocks{j},[dt 0])); end
    assert (isequal (get_param ([name '/Counter'],'CompiledSampleTime'),[dt 0]));
    if octave
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      idx = unique ([1 3 5 numel(t)]);
      r = ob_run (model,t(idx)');
      c = ob_accelerate (model,t(idx)');
      for result = {r,c}
        actual = cell2mat (result{1}.values(:,ids));
        target = out.yout(idx,:);
        assert (max (abs (actual(:)-target(:))) < 1e-10);
      end
    end
    if ~octave, clear stop; end
  end
  % Remove all continuous sources and states. The fastest discrete
  % task now supplies the clock, including its offset.
  set_param ([name '/State'],'SampleTime','.75');
  set_param (name,'FixedStep','auto');
  delete_line (name,'State/1','Area/1');
  delete_line (name,'Area/1','Z/1');
  delete_block ([name '/Area']);
  delete_block ([name '/Z']);
  for id = {'State','A','B'}
    delete_line (name,'Time/1',[id{1} '/1']);
    wire ('Two/1',[id{1} '/1']);
  end
  delete_block ([name '/Time']);
  for pair = [.75 .5 .125; .25 .25 0]'
    set_param ([name '/B'],'SampleTime',num2str (pair(1)));
    out = sim (name);
    count = 2*pair(2)*max (0,floor ((out.tout(:)-pair(3))/pair(2) + 1e-10));
    assert (max (abs (out.yout(:,2)-count)) < 1e-10);
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    assert (isequal (get_param ([name '/Counter'],'CompiledSampleTime'),pair(2:3)'));
    if ~octave, clear stop; end
  end
  disp ('Automatic fixed-step integrator checks passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
