function test_ob_irregular_reset ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_irregular_reset';
  new_system (name);
  saved = {};
  if evalin ('base','exist(''ob_irregular_gate'',''var'')')
    saved = {evalin('base','ob_irregular_gate')};
  end
  cleanup = onCleanup (@() finish_test (name, octave, previous, saved));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Constant','Input','Value','2');
  add ('Sources/Step','Step','Time','.61','Before','0','After','1');
  add ('Sources/From Workspace','Gate','VariableName','ob_irregular_gate','Interpolate','off', ...
       'OutputAfterFinalValue','Holding final value','SampleTime','0');
  add ('Discrete/Zero-Order Hold','Data','SampleTime','.5');
  wire ('Input/1','Data/1');
  assignin ('base','ob_irregular_gate',[0 0; .31 1; .42 0; .61 1; 1.11 0; 1.49 1; 2 0]);
  set_param (name,'StopTime','2','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for source = {'Step','Gate'}
    for dt = [.5 -1]
      id = [source{1} num2str(1+(dt < 0))];
      sink = ['Y' id];
      add ('Discrete/Discrete-Time Integrator',id,'SampleTime',num2str (dt),'ExternalReset','rising');
      add ('Sinks/Out1',sink);
      wire ('Data/1',[id '/1']);
      wire ([source{1} '/1'],[id '/2']);
      wire ([id '/1'],[sink '/1']);
    end
  end
  add ('Discrete/Discrete-Time Integrator','Counter','SampleTime','-1');
  add ('Sinks/Out1','Count');
  wire ('Input/1','Counter/1');
  wire ('Counter/1','Count/1');
  t = (0:.125:2)';
  slow = 2*(floor (t/.5)*.5 - (t >= 1));
  fast = 2*(t-.625*(t >= .625));
  pulses = 2*(t-.375*(t >= .375)-.25*(t >= .625)-.875*(t >= 1.5));
  % Both slow integrators miss the short pulse and the low interval
  % from 1.11 to 1.49 s. Only the first observed rise resets them.
  expected = [slow fast slow pulses 2*t];
  for pass = 1:2
    if pass == 2
      % Leave Step as the only continuous source. It sets the base
      % task even for a separate integrator driven by a constant.
      delete_line (name,'Gate/1','Gate1/2');
      delete_line (name,'Gate/1','Gate2/2');
      delete_block ([name '/Gate']);
      wire ('Step/1','Gate1/2');
      wire ('Step/1','Gate2/2');
      expected(:,4) = fast;
    end
    out = sim (name);
    assert (isequal (out.tout(:),t));
    assert (isequal (out.yout,expected));
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    for id = {'Step1','Step2','Gate1','Gate2','Counter'}
      dt = .125;
      if id{1}(end) == '1', dt = .5; end
      assert (isequal (get_param ([name '/' id{1}],'CompiledSampleTime'),[dt 0]));
    end
    if ~octave, clear stop; end
    if octave
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 3 5 7 8 9 13 16 17];
      r = ob_run (model,t(idx)');
      c = ob_accelerate (model,t(idx)');
      for result = {r,c}
        assert (isequal (cell2mat (result{1}.values(:,ids)),expected(idx,:)));
      end
    end
  end
  disp ('Irregular reset checks passed');
end

function finish_test (name, octave, previous, saved)
  close_system (name,0);
  if isempty (saved), evalin ('base','clear ob_irregular_gate');
  else, assignin ('base','ob_irregular_gate',saved{1}); end
  if octave, ob_simulink ('compatibility',previous); end
end
