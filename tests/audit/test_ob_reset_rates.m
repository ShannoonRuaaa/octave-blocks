function test_ob_reset_rates ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_reset_rates';
  new_system (name);
  saved = {};
  if evalin ('base','exist(''ob_rate_gate'',''var'')')
    saved = {evalin('base','ob_rate_gate')};
  end
  cleanup = onCleanup (@() finish_test (name, octave, previous, saved));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Input');
  add ('Sources/From Workspace','Gate','VariableName','ob_rate_gate','Interpolate','off', ...
       'OutputAfterFinalValue','Holding final value','SampleTime','.5');
  add ('Discrete/Zero-Order Hold','Data','SampleTime','.5');
  wire ('Input/1','Data/1');
  methods = {'Integration: Forward Euler','Integration: Backward Euler','Integration: Trapezoidal', ...
             'Accumulation: Forward Euler','Accumulation: Backward Euler','Accumulation: Trapezoidal'};
  paths = cell (1,6);
  for j = 1:6
    id = ['X' num2str(j)];
    sink = ['Y' num2str(j)];
    paths{j} = [name '/' id];
    add ('Discrete/Discrete-Time Integrator',id,'SampleTime','-1','ExternalReset','rising', ...
         'IntegratorMethod',methods{j});
    add ('Sinks/Out1',sink);
    wire ('Data/1',[id '/1']);
    wire ('Gate/1',[id '/2']);
    wire ([id '/1'],[sink '/1']);
  end
  modes = {'rising','falling','either','level'};
  case_id = 0;
  set_param (name,'StopTime','3','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  gate = [0 1 0 1 1 0 0 1 0 0 1 1 0]';
  assignin ('base','ob_rate_gate',[(0:.25:3)' gate]);
  t = (0:.125:3)';
  % Data period, reset period, data offset and inherited period.
  for row = [.5 .25 0 .25; .25 .5 0 .25; .75 .5 0 .25; .5 .75 0 .25; ...
             .5 .5 .25 .25; .5 .75 .25 .25; .75 .5 .125 .125; .5 .25 .125 .125]'
    set_param ([name '/Data'],'SampleTime',mat2str (row([1 3])'));
    set_param ([name '/Gate'],'SampleTime',num2str (row(2)));
    case_id = case_id + 1;
    mode = modes{1+mod(case_id-1,4)};
    for dt = [-1 .5]
      for j = 1:6
        set_param (paths{j},'SampleTime',num2str (dt),'ExternalReset',mode);
      end
      step = dt;
      if dt == -1, step = row(4); end
      out = sim (name);
      if ~octave
        feval (name,[],[],[],'compile');
        stop = onCleanup (@() feval (name,[],[],[],'term'));
      end
      rates = get_param (paths,'CompiledSampleTime');
      if ~octave, clear stop; end
      for j = 1:6, assert (isequal (rates{j},[step 0])); end
      assert (isequal (out.tout(:),t));
      % Reconstruct each held input independently before sampling the edge.
      data = max (0,row(3)+row(1)*floor ((t-row(3))/row(1)));
      reset = gate(1+4*row(2)*floor (t/row(2)));
      expected = zeros (numel (t),6);
      gain = [step step step 1 1 1];
      direct = gain .* [0 1 .5 0 1 .5];
      last = 0;
      state = zeros (1,6);
      for k = 1:numel (t)
        if mod (t(k),step) == 0
          switch mode
            case 'rising', clear_state = reset(k) && ~last;
            case 'falling', clear_state = ~reset(k) && last;
            case 'either', clear_state = reset(k) ~= last;
            case 'level', clear_state = reset(k) || last;
          end
          if clear_state, state(:) = 0; end
          last = reset(k);
          held = state + direct*data(k);
          state = state + gain*data(k);
        end
        expected(k,:) = held;
      end
      assert (isequal (out.yout,expected));
      if octave
        model = ob_simulink ('get_model',name);
        id = find (strcmp ({model.blocks.type},'Outport'));
        idx = [1 2 5 8 9 12 17 20 21 24 25];
        r = ob_run (model,t(idx)');
        c = ob_accelerate (model,t(idx)');
        for result = {r,c}
          assert (isequal (cell2mat (result{1}.values(:,id)),expected(idx,:)));
        end
      end
    end
  end
  disp ('Independent reset clock checks passed');
end

function finish_test (name, octave, previous, saved)
  close_system (name,0);
  if isempty (saved), evalin ('base','clear ob_rate_gate');
  else, assignin ('base','ob_rate_gate',saved{1}); end
  if octave, ob_simulink ('compatibility',previous); end
end
