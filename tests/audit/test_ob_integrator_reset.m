function test_ob_integrator_reset ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_integrator_reset';
  new_system (name);
  saved = {};
  if evalin ('base','exist(''ob_reset_sequence'',''var'')')
    saved = {evalin('base','ob_reset_sequence')};
  end
  cleanup = onCleanup (@() finish_test (name, octave, previous, saved));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Constant','Input','Value','2');
  add ('Sources/From Workspace','Gate','VariableName','ob_reset_sequence','Interpolate','off', ...
       'OutputAfterFinalValue','Holding final value','SampleTime','.5');
  methods = {'Integration: Forward Euler','Integration: Backward Euler','Integration: Trapezoidal', ...
             'Accumulation: Forward Euler','Accumulation: Backward Euler','Accumulation: Trapezoidal'};
  paths = cell (1,6);
  for k = 1:6
    id = ['X' num2str(k)];
    sink = ['Y' num2str(k)];
    paths{k} = [name '/' id];
    add ('Discrete/Discrete-Time Integrator',id,'InitialCondition','3','SampleTime','.5', ...
         'IntegratorMethod',methods{k},'ExternalReset','rising');
    add ('Sinks/Out1',sink);
    wire ('Input/1',[id '/1']);
    wire ('Gate/1',[id '/2']);
    wire ([id '/1'],[sink '/1']);
  end
  set_param (name,'StopTime','6','Solver','ode4','FixedStep','.25','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  gate = [0 0 1 1 0 0 -1 -1 0 1 -1 1 0]';
  assignin ('base','ob_reset_sequence',[(0:.5:6)' gate]);
  modes = {'rising','falling','either','level'};
  for mode = modes
    inherited = any (strcmp (mode{1},{'either','level'}));
    upper = Inf;
    for k = 1:6
      set_param (paths{k},'ExternalReset',mode{1});
      if inherited
        upper = 6.5;
        set_param (paths{k},'SampleTime','-1','LimitOutput','on','UpperSaturationLimit','6.5');
      end
    end
    out = sim (name);
    previous_gate = [0;gate(1:end-1)];
    rise = gate > 0 & previous_gate <= 0;
    fall = gate <= 0 & previous_gate > 0;
    switch mode{1}
      case 'rising', reset = rise;
      case 'falling', reset = fall;
      case 'either', reset = rise | fall;
      case 'level', reset = gate ~= 0 | previous_gate ~= 0;
    end
    state = 3*ones (1,6);
    expected = zeros (25,6);
    for j = 1:numel (gate)
      if reset(j), state(:) = 3; end
      expected(2*j-1,:) = min (upper,state + [0 1 .5 0 2 1]);
      if j < numel (gate), expected(2*j,:) = expected(2*j-1,:); end
      state = min (upper,state + [1 1 1 2 2 2]);
    end
    assert (isequal (out.yout,expected));
    if octave
      clocks = get_param (paths,'CompiledSampleTime');
      for k = 1:6, assert (isequal (clocks{k},[.5 0])); end
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 4 5 8 11 14 17 20 21 23 25];
      r = ob_run (model,(idx-1)/4);
      c = ob_accelerate (model,(idx-1)/4);
      assert (isequal (cell2mat (r.values(:,ids)),expected(idx,:)));
      assert (isequal (cell2mat (c.values(:,ids)),expected(idx,:)));
    end
  end
  ports = get_param (paths{1},'Ports');
  assert (ports(1) == 2);
  delete_line (name,'Gate/1','X1/2');
  set_param (paths{1},'ExternalReset','none','SampleTime','.5');
  ports = get_param (paths{1},'Ports');
  assert (ports(1) == 1);
  disp ('Discrete integrator reset checks passed');
end

function finish_test (name, octave, previous, saved)
  close_system (name,0);
  if isempty (saved), evalin ('base','clear ob_reset_sequence');
  else, assignin ('base','ob_reset_sequence',saved{1}); end
  if octave, ob_simulink ('compatibility',previous); end
end
