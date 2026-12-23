function test_ob_initial_setting ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_initial_setting';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Math Operations/Bias','Data','Bias','2');
  add ('Sources/Step','Reset','Time','1','Before','0','After','1');
  wire ('Time/1','Data/1');
  kinds = {'Integration: ','Accumulation: '};
  rules = {'Forward Euler','Backward Euler','Trapezoidal'};
  paths = cell (1,6);
  for k = 1:6
    id = ['X' num2str(k)];
    paths{k} = [name '/' id];
    sink = ['Y' num2str(k)];
    method = [kinds{1+(k>3)} rules{1+mod(k-1,3)}];
    add ('Discrete/Discrete-Time Integrator',id,'InitialCondition','4', ...
         'SampleTime','.5','IntegratorMethod',method,'ExternalReset','rising');
    add ('Sinks/Out1',sink);
    wire ('Data/1',[id '/1']);
    wire ('Reset/1',[id '/2']);
    wire ([id '/1'],[sink '/1']);
  end
  set_param (name,'StopTime','3','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for pass = 1:5
    if pass == 5
      add ('Discrete/Zero-Order Hold','Sample','SampleTime','[.5 .125]');
      wire ('Data/1','Sample/1');
    end
    mode = 'Output';
    if pass == 1, mode = 'Auto'; end
    for k = 1:6
      set_param (paths{k},'InitialConditionSetting',mode);
      if pass == 3
        set_param (paths{k},'InitialConditionSource','external','SampleTime','[.5 .125]');
        wire ('Data/1',['X' num2str(k) '/3']);
      elseif pass == 4
        set_param (paths{k},'LimitOutput','on','UpperSaturationLimit','6');
      elseif pass == 5
        id = ['X' num2str(k)];
        delete_line (name,'Data/1',[id '/3']);
        delete_line (name,'Reset/1',[id '/2']);
        delete_line (name,'Data/1',[id '/1']);
        set_param (paths{k},'InitialConditionSource','internal','ExternalReset','none', ...
                   'LimitOutput','off','SampleTime','-1');
        wire ('Sample/1',[id '/1']);
      end
    end
    out = sim (name);
    expected = zeros (25,6);
    offset = double (pass >= 3);
    upper = Inf;
    if pass == 4, upper = 6; end
    for tick = offset:4:24
      u = 2 + tick/8;
      inc = u*[.5 .5 .5 1 1 1];
      direct = inc.*[0 1 .5 0 1 .5];
      load_initial = tick == offset || (pass ~= 5 && tick == offset+8);
      if load_initial
        initial = 4;
        if pass == 3 || pass == 4, initial = u; end
        state = initial*ones (1,6);
      end
      if load_initial && strcmp (mode,'Output')
        y = state;
        state = min (upper,state + (inc-direct));
      else
        y = min (upper,state + direct);
        state = min (upper,state + inc);
      end
      rows = tick+1:min (tick+4,25);
      expected(rows,:) = repmat (y,numel (rows),1);
    end
    assert (isequal (out.yout,expected));
    if octave
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 2 5 9 10 12 16 21 25];
      r = ob_run (model,(idx-1)/8);
      c = ob_accelerate (model,(idx-1)/8);
      assert (isequal (cell2mat (r.values(:,ids)),expected(idx,:)));
      assert (isequal (cell2mat (c.values(:,ids)),expected(idx,:)));
    end
  end
  rejected = false;
  try
    set_param (paths{1},'InitialConditionSetting','Compatibility');
  catch err
    if octave && ~strcmp (err.identifier,'ob_simulink:InvalidParameter'), rethrow (err); end
    rejected = true;
  end
  assert (rejected);
  disp ('Integrator initial setting checks passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
