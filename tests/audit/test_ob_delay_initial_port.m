function test_ob_delay_initial_port ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  m = 'ob_delay_initial_port';
  new_system (m);
  cleanup = onCleanup (@() finish_initial (m, octave, previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[m '/' id],varargin{:});
  add ('Sources/Clock','Time');
  add ('Sources/Constant','Data','Value','9');
  add ('Sources/Constant','Length','Value','2');
  add ('Discrete/Delay','Fixed','InitialConditionSource','Input port', ...
       'DelayLength','3','SampleTime','[.5 .25]');
  add ('Discrete/Delay','Variable','InitialConditionSource','Input port', ...
       'DelayLengthSource','Input port','DelayLengthUpperLimit','3','SampleTime','[.5 .25]');
  add ('Sinks/Out1','Y');
  add ('Sinks/Out1','Z');
  add ('Discrete/Delay','Inherited','InitialConditionSource','Input port', ...
       'DelayLength','1','SampleTime','-1');
  add ('Sinks/Out1','W');
  add_line (m,'Data/1','Fixed/1');
  add_line (m,'Time/1','Fixed/2');
  add_line (m,'Data/1','Variable/1');
  add_line (m,'Length/1','Variable/2');
  add_line (m,'Time/1','Variable/3');
  add_line (m,'Fixed/1','Y/1');
  add_line (m,'Variable/1','Z/1');
  add_line (m,'Fixed/1','Inherited/1');
  add_line (m,'Length/1','Inherited/2');
  add_line (m,'Inherited/1','W/1');
  set_param (m,'StopTime','2','Solver','ode4','FixedStep','.25','SaveFormat','Array');
  if ~octave, set_param (m,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  out = sim (m);
  % Both ports capture the clock only once, at the first offset hit.
  expected = [0 0; repmat([.25 .25],4,1); repmat([.25 9],2,1); 9 9; 9 9];
  expected(:,3) = [0;2;2;repmat(.25,6,1)];
  assert (isequal (out.yout,expected));
  if octave
    model = ob_simulink ('get_model',m);
    ids = find (strcmp ({model.blocks.type},'Outport'));
    idx = [1 2 4 6 8 9];
    for run = {@ob_run,@ob_accelerate}
      r = run{1} (model,(idx-1)/4,struct ('solver','ode45'));
      assert (cell2mat (r.values(:,ids)),expected(idx,:));
    end
    fail ("set_param ([m '/Fixed'],'InitialConditionSource','other')", 'Dialog or Input port');
  end
  disp ('External Delay initialization passed');
end

function finish_initial (m, octave, previous)
  close_system (m,0);
  if octave, ob_simulink ('compatibility',previous); end
end
