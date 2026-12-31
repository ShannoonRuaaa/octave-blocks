function test_ob_variable_integrator ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_var_clock';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name,octave,previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Sources/Constant','Two','Value','2');
  add ('Discrete/Discrete-Time Integrator','State','InitialCondition','1', ...
       'IntegratorMethod','Integration: Trapezoidal','SampleTime','-1');
  add ('Discrete/Discrete-Time Integrator','Count','SampleTime','-1');
  add ('Sinks/Out1','Y');
  add ('Sinks/Out1','Z');
  wire ('Time/1','State/1');
  wire ('Two/1','Count/1');
  wire ('State/1','Y/1');
  wire ('Count/1','Z/1');
  set_param (name,'Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for k = 1:8
    if k == 5
      add ('Discrete/Zero-Order Hold','A','SampleTime','.5');
      add ('Sinks/Out1','Aout');
      wire ('Time/1','A/1'); wire ('A/1','Aout/1');
    elseif k == 6
      add ('Discrete/Zero-Order Hold','B','SampleTime','.75');
      add ('Sinks/Out1','Bout');
      wire ('Time/1','B/1');
      wire ('B/1','Bout/1');
    elseif k == 7
      set_param ([name '/A'],'SampleTime','[.5 .125]');
      add ('Continuous/Integrator','Area');
      add ('Sinks/Out1','W');
      wire ('State/1','Area/1'); wire ('Area/1','W/1');
    elseif k == 8
      set_param (name,'Solver','ode15s');
    end
    span = [2 10 3 3 3 3 3 3];
    maxstep = {'auto','auto','.25','.01','auto','.25','auto','.25'};
    set_param (name,'StopTime',num2str (span(k)),'MaxStep',maxstep{k});
    periods = [.04 .2 .06 .01 .5 .25 .125 .125];
    dt = periods(k);
    out = sim (name);
    check_values (out.tout(:),out.yout,dt,k >= 7);
    if k <= 6
      if k == 5
        % Automatic MaxStep is .06. Restart at each .5 s discrete hit.
        mesh = (0:.06:.48)' + (0:.5:2.5);
        expected = [mesh(:);3];
      else
        expected = (0:dt:span(k))';
      end
      assert (numel (out.tout) == numel (expected));
      assert (max (abs (out.tout(:)-expected)) < 1e-10);
    end
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    clocks = get_param ({[name '/State'],[name '/Count'],[name '/Y'],[name '/Z']},'CompiledSampleTime');
    for j = 1:4, assert (isequal (clocks{j},[dt 0])); end
    if octave
      [model,~,opts] = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      t = [0 .01 .21 .5 .77 1.125 1.51 span(k)];
      r = ob_run (model,t,opts);
      c = ob_accelerate (model,t,opts);
      for result = {r,c}
        check_values (t',cell2mat (result{1}.values(:,ids)),dt,k >= 7);
      end
    else
      clear stop
    end
    if k == 5
      % Terminate partway through a hold. Do not round the last
      % timestamp to a solver step or a discrete sample hit.
      partial = sim (name,'StopTime','1.375','MaxStep','.125');
      expected = (0:.125:1.375)';
      assert (isequal (partial.tout(:),expected));
      check_values (partial.tout(:),partial.yout,dt,false);
      if octave
        sparse = sim (name,'OutputOption','SpecifiedOutputTimes', ...
                      'OutputTimes','[0 .21 .77 1.125 3]');
        assert (isequal (sparse.tout(:),[0;.21;.77;1.125;3]));
        check_values (sparse.tout(:),sparse.yout,dt,false);
      end
    end
  end
  disp ('Variable-step discrete integrator clocks passed');
end

function check_values (t,y,dt,hybrid)
  n = floor (t/dt+1e-10);
  hit = dt*n;
  state = 1 + hit.^2/2;
  assert (max (abs (y(:,1)-state)) < 1e-9);
  assert (max (abs (y(:,2)-2*hit)) < 1e-9);
  if hybrid
    % Sum the areas of the completed holds plus the final partial hold.
    area = hit + dt^3*n.*(n-1).*(2*n-1)/12 + (t-hit).*state;
    assert (max (abs (y(:,end)-area)) < 1e-6);
  end
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
