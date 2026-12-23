function test_ob_integrator_channels ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_channel_limits';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Math Operations/Bias','Ramp','Bias','-1');
  add ('Math Operations/Gain','Channels','Gain','[2;-4]');
  add ('Discrete/Zero-Order Hold','Sample','SampleTime','[.25 .125]');
  wire ('Time/1','Ramp/1');
  wire ('Ramp/1','Channels/1');
  wire ('Channels/1','Sample/1');
  add ('Discrete/Discrete-Time Integrator','X','InitialCondition','0','SampleTime','-1');
  add ('Sinks/Out1','Y');
  wire ('Sample/1','X/1');
  wire ('X/1','Y/1');
  set_param (name,'StopTime','2','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  path = [name '/X'];
  cases = {'Integration: Forward Euler',0,[-.25;-.5],[.5;.75],0; ...
           'Integration: Backward Euler',[.125;-.25],-.5,[.25;.75],1; ...
           'Integration: Trapezoidal',0,[-.375;-.75],.5,.5; ...
           'Accumulation: Trapezoidal',0,[-.5;-Inf],[Inf;.5],.5};
  for k = 1:size (cases,1)
    [method,x0,lo,hi,fraction] = cases{k,:};
    set_param (path,'LimitOutput','on','InitialCondition',mat2str (x0), ...
               'IntegratorMethod',method,'LowerSaturationLimit',mat2str (lo), ...
               'UpperSaturationLimit',mat2str (hi));
    out = sim (name);
    expected = zeros (17,2);
    state = x0 + zeros (2,1);
    step = .25;
    if strncmp (method,'Accumulation:',13), step = 1; end
    for tick = 1:2:15
      delta = step*(tick/8-1)*[2;-4];
      y = min (hi,max (lo,state + fraction*delta));
      expected(tick+(1:2),:) = [y';y'];
      state = min (hi,max (lo,state+delta));
    end
    assert (isequal (out.yout,expected));
    if octave
      widths = get_param (path,'CompiledPortWidths');
      assert (widths.Outport == 2);
      widths = get_param ([name '/Sample'],'CompiledPortWidths');
      assert (widths.Outport == 2);
      model = ob_simulink ('get_model',name);
      id = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 2 5 8 11 14 17];
      r = ob_run (model,(idx-1)/8);
      c = ob_accelerate (model,(idx-1)/8);
      for result = {r,c}
        actual = cell2mat (result{1}.values(:,id)')';
        assert (isequal (actual,expected(idx,:)));
      end
    end
  end
  % Wrong width, inverted second interval and an out-of-range state.
  invalid = {'[-1;-2;-3]','[1;2]','0'; '[-1;2]','[1;1]','0'; ...
             '[-1;-2]','[1;2]','[0;3]'};
  for k = 1:size (invalid,1)
    rejected = false;
    try
      set_param (path,'LowerSaturationLimit',invalid{k,1}, ...
                 'UpperSaturationLimit',invalid{k,2},'InitialCondition',invalid{k,3});
      sim (name);
    catch err
      if octave && ~strcmp (err.identifier,'ob_simulink:InvalidParameter'), rethrow (err); end
      rejected = true;
    end
    assert (rejected);
  end
  disp ('Per-channel integrator checks passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
