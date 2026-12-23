function test_ob_external_initial ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_external_initial';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Constant','Data','Value','2');
  add ('Sources/Clock','Time');
  add ('Math Operations/Bias','IC','Bias','3');
  wire ('Time/1','IC/1');
  add ('Sources/Step','Gate','Time','1.25','Before','0','After','1');
  methods = {'Integration: Forward Euler','Integration: Backward Euler','Integration: Trapezoidal'};
  for k = 1:3
    id = ['X' num2str(k)];
    sink = ['Y' num2str(k)];
    add ('Discrete/Discrete-Time Integrator',id,'InitialConditionSource','external', ...
         'SampleTime','.5','IntegratorMethod',methods{k});
    add ('Sinks/Out1',sink);
    wire ('Data/1',[id '/1']);
    wire ('IC/1',[id '/2']);
    wire ([id '/1'],[sink '/1']);
  end
  set_param (name,'StopTime','3','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for pass = 1:6
    if pass == 5
      set_param ([name '/IC'],'Bias','5');
      set_param ([name '/Data'],'Value','-2');
    elseif pass == 6
      for src = {'Gate','IC'}
        add ('Discrete/Zero-Order Hold',[src{1} 'Sample'],'SampleTime','[.5 .125]');
        wire ([src{1} '/1'],[src{1} 'Sample/1']);
      end
    end
    for k = 1:3
      id = ['X' num2str(k)];
      path = [name '/' id];
      if pass == 2
        delete_line (name,'IC/1',[id '/2']);
        set_param (path,'ExternalReset','rising');
        wire ('Gate/1',[id '/2']);
        wire ('IC/1',[id '/3']);
      elseif pass == 3
        set_param (path,'SampleTime','[.5 .125]');
      elseif pass == 4
        set_param (path,'LimitOutput','on','LowerSaturationLimit','1','UpperSaturationLimit','4');
      elseif pass == 6
        delete_line (name,'Gate/1',[id '/2']);
        delete_line (name,'IC/1',[id '/3']);
        wire ('GateSample/1',[id '/2']);
        wire ('ICSample/1',[id '/3']);
        set_param (path,'SampleTime','-1');
      end
      ports = get_param (path,'Ports');
      assert (ports(1) == 2+(pass>1));
    end
    out = sim (name);
    expected = zeros (25,3);
    offset = double (pass >= 3);
    delta = 1;
    bias = 3;
    if pass >= 5, delta = -1; bias = 5; end
    clip = @(x) x;
    if pass >= 4, clip = @(x) min (4,max (1,x)); end
    for tick = offset:4:24
      if tick == offset || (pass > 1 && tick == offset+12)
        state = clip (bias + tick/8);
      end
      y = clip (state + delta*[0 1 .5]);
      rows = tick+1:min (25,tick+4);
      expected(rows,:) = repmat (y,numel (rows),1);
      state = clip (state+delta);
    end
    assert (isequal (out.yout,expected));
    if octave
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 2 5 9 12 14 17 23 25];
      r = ob_run (model,(idx-1)/8);
      c = ob_accelerate (model,(idx-1)/8);
      assert (isequal (cell2mat (r.values(:,ids)),expected(idx,:)));
      assert (isequal (cell2mat (c.values(:,ids)),expected(idx,:)));
    end
  end
  % External state and data both change from scalar to vector.
  add ('Sources/Constant','Seed','Value','[3;6]');
  set_param ([name '/Data'],'Value','[2;-4]');
  for k = 1:3
    id = ['X' num2str(k)];
    delete_line (name,'ICSample/1',[id '/3']);
    wire ('Seed/1',[id '/3']);
    set_param ([name '/' id],'SampleTime','[.5 .125]','LimitOutput','off');
  end
  out = sim (name);
  expected = zeros (25,6);
  for tick = 1:4:24
    if tick == 1 || tick == 13, state = [3 6]; end
    delta = [1 -2];
    y = [state state+delta state+delta/2];
    expected(tick+(1:4),:) = repmat (y,4,1);
    state = state + delta;
  end
  assert (isequal (out.yout,expected));
  if octave
    model = ob_simulink ('get_model',name);
    ids = find (strcmp ({model.blocks.type},'Outport'));
    c = ob_accelerate (model,(idx-1)/8);
    for k = 1:3
      assert (isequal (cell2mat (c.values(:,ids(k))')',expected(idx,2*k-1:2*k)));
    end
  end
  disp ('External initial condition checks passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
