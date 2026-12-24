function test_ob_inherited_step ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_inherited_step';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Constant','Input','Value','2');
  add ('Sources/Step','Change','Time','.61','Before','0','After','1','SampleTime','-1');
  add ('Discrete/Zero-Order Hold','Data','SampleTime','.5');
  wire ('Input/1','Data/1');
  add ('Discrete/Discrete-Time Integrator','X','SampleTime','.5','ExternalReset','rising');
  add ('Sinks/Out1','Y');
  wire ('Data/1','X/1');
  wire ('Change/1','X/2');
  wire ('X/1','Y/1');
  set_param (name,'StopTime','2','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for k = 1:9
    if k == 2
      set_param ([name '/X'],'SampleTime','-1');
    elseif k == 3
      add ('Sinks/Out1','Z');
      wire ('Change/1','Z/1');
    elseif k == 4
      set_param ([name '/X'],'SampleTime','.5');
    elseif k == 5
      add ('Discrete/Unit Delay','Delay','SampleTime','.75');
      add ('Sinks/Out1','W');
      wire ('Change/1','Delay/1'); wire ('Delay/1','W/1');
    elseif k == 6
      set_param ([name '/X'],'SampleTime','-1');
    elseif k == 7
      set_param ([name '/Delay'],'SampleTime','.25');
    elseif k == 8
      delete_line (name,'Change/1','Delay/1');
      delete_line (name,'Delay/1','W/1');
      delete_block ([name '/Delay']); delete_block ([name '/W']);
      delete_line (name,'Data/1','X/1'); wire ('Input/1','X/1');
    elseif k == 9
      delete_block ([name '/Data']);
    end
    out = sim (name);
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    rates = get_param ({[name '/Change'],[name '/X']},'CompiledSampleTime');
    if ~octave, clear stop; end
    source_periods = [.5 .5 .5 .5 .25 .25 .25 .5 .125];
    state_periods = [.5 .5 .5 .5 .5 .25 .25 .5 .125];
    source = source_periods(k);
    dt = state_periods(k);
    assert (isequal (rates{1},[source 0]) && isequal (rates{2},[dt 0]));
    assert (str2double (get_param ([name '/Change'],'Time')) == .61);
    t = (0:.125:2)';
    edge = ceil (.61/source)*source;
    reset = ceil (edge/dt)*dt;
    expected = 2*(floor (t/dt)*dt - reset*(t >= reset));
    if k >= 3, expected(:,2) = t >= edge; end
    if k >= 5 && k <= 7
      delay = .75;
      if k == 7, delay = .25; end
      expected(:,3) = t >= (1+ceil (edge/delay))*delay;
    end
    assert (isequal (out.tout(:),t) && isequal (out.yout,expected));
    if octave
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 5 6 7 8 9 12 13 17];
      r = ob_run (model,t(idx)');
      c = ob_accelerate (model,t(idx)');
      for result = {r,c}
        assert (isequal (cell2mat (result{1}.values(:,ids)),expected(idx,:)));
      end
    end
  end
  delete_line (name,'Input/1','X/1');
  delete_line (name,'Change/1','X/2');
  delete_line (name,'X/1','Y/1');
  delete_block ([name '/X']); delete_block ([name '/Y']);
  set_param ([name '/Change'],'Time','.7');
  for rate = [.125 0; .5 .125]'
    if rate(2) > 0
      add ('Discrete/Unit Delay','Delayed','SampleTime','[.5 .125]');
      add ('Sinks/Out1','DelayedOut');
      wire ('Change/1','Delayed/1'); wire ('Delayed/1','DelayedOut/1');
    end
    out = sim (name);
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    assert (isequal (get_param ([name '/Change'],'CompiledSampleTime'),rate'));
    if ~octave, clear stop; end
    edge = rate(2) + ceil ((.7-rate(2))/rate(1))*rate(1);
    assert (isequal (out.yout(:,1),double (t >= edge)));
    if octave
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      r = ob_run (model,t(idx)');
      c = ob_accelerate (model,t(idx)');
      for result = {r,c}
        assert (isequal (cell2mat (result{1}.values(:,ids(1))),out.yout(idx,1)));
      end
    end
  end
  disp ('Inherited Step clocks passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
