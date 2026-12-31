function test_ob_integrator_limits ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_integrator_limits';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Math Operations/Bias','Plus','Bias','-1');
  wire ('Time/1','Plus/1');
  add ('Discrete/Zero-Order Hold','Sample');
  wire ('Plus/1','Sample/1');
  kinds = {'Integration: ','Accumulation: '};
  rules = {'Forward Euler','Backward Euler','Trapezoidal'};
  paths = cell (1,6);
  for k = 1:6
    id = ['X' num2str(k)];
    sink = ['Y' num2str(k)];
    paths{k} = [name '/' id];
    method = [kinds{1+(k>3)} rules{1+mod(k-1,3)}];
    add ('Discrete/Discrete-Time Integrator',id,'InitialCondition','0', ...
         'SampleTime','.5','IntegratorMethod',method);
    assert (strcmp (get_param (paths{k},'IntegratorMethod'),method));
    add ('Sinks/Out1',sink);
    wire ('Plus/1',[id '/1']);
    wire ([id '/1'],[sink '/1']);
  end
  set_param (name,'StopTime','2','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for row = [0 -.375 .375; .125 -.375 .375; 0 -.375 Inf; 0 -Inf .375]'
    offset = row(1);
    rate = mat2str ([.25 offset]);
    set_param ([name '/Sample'],'SampleTime',rate);
    for k = 1:6
      if offset > 0
        dest = ['X' num2str(k) '/1'];
        delete_line (name,'Plus/1',dest);
        wire ('Sample/1',dest);
      end
      timing = rate;
      if offset > 0, timing = '-1'; end
      set_param (paths{k},'SampleTime',timing,'LimitOutput','on', ...
                 'LowerSaturationLimit',num2str (row(2)),'UpperSaturationLimit',num2str (row(3)));
    end
    out = sim (name);
    clip = @(x) min (row(3),max (row(2),x));
    state = zeros (1,6);
    expected = zeros (17,6);
    for tick = 8*offset:2:16
      delta = (tick/8-1)*[.25 .25 .25 1 1 1];
      y = clip (state + delta.*[0 1 .5 0 1 .5]);
      expected(tick+1,:) = y;
      if tick < 16, expected(tick+2,:) = y; end
      state = clip (state + delta);
    end
    assert (isequal (out.yout,expected));
    if octave
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 2 4 9 12 15 17];
      r = ob_run (model,(idx-1)/8);
      assert (isequal (cell2mat (r.values(:,ids)),expected(idx,:)));
      c = ob_accelerate (model,(idx-1)/8);
      assert (isequal (cell2mat (c.values(:,ids)),expected(idx,:)));
    end
  end
  rejected = false;
  try
    set_param (paths{1},'InitialCondition','2');
    sim (name);
  catch err
    if octave && ~strcmp (err.identifier,'ob_simulink:InvalidParameter'), rethrow (err); end
    rejected = true;
  end
  assert (rejected);
  disp ('Discrete integrator saturation and recovery checks passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
