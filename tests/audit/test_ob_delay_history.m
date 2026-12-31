function test_ob_delay_history ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  m = 'ob_delay_history';
  new_system (m);
  cleanup = onCleanup (@() finish_history (m, octave, previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[m '/' id],varargin{:});
  add ('Sources/Clock','Time');
  add ('Discrete/Delay','A','DelayLength','3','InitialCondition','[1 2 3]','SampleTime','[.5 .25]');
  add ('Discrete/Delay','B','DelayLength','3','InitialCondition','[4;5;6]','SampleTime','-1');
  add ('Sources/Constant','Pair','Value','[9;8]');
  add ('Discrete/Delay','C','DelayLength','3','InitialCondition','[1 2 3;4 5 6]','SampleTime','.5');
  add_line (m,'Time/1','A/1');
  add_line (m,'A/1','B/1');
  add_line (m,'Pair/1','C/1');
  for id = 'ABC'
    add ('Sinks/Out1',['Y' id]);
    add_line (m,[id '/1'],['Y' id '/1']);
  end
  set_param (m,'StopTime','3.5','Solver','ode4','FixedStep','.25','SaveFormat','Array');
  if ~octave, set_param (m,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  out = sim (m);
  held = [1 4;2 5;3 6;.25 1;.75 2;1.25 3;1.75 .25];
  pair = [1 4;2 5;3 6;repmat([9 8],5,1)];
  expected = [[0 0;held(ceil((1:14)/2),:)] pair(1+floor((0:14)/2),:)];
  assert (isequal (out.yout, expected));
  if octave
    model = ob_simulink ('get_model',m);
    ids = find (strcmp ({model.blocks.type},'Outport'));
    idx = [1 2 4 6 7 8 13 15];
    for run = {@ob_run,@ob_accelerate}
      r = run{1} (model,(idx-1)/4,struct ('solver','ode45'));
      actual = [cell2mat(r.values(:,ids(1:2))) [r.values{:,ids(3)}]'];
      assert (actual, expected(idx,:));
    end
    fail ("set_param ([m '/A'],'InitialCondition','[1 2]')", 'history column');
  end
  disp ('Explicit, inherited and multichannel delay histories passed');
end

function finish_history (m, octave, previous)
  close_system (m,0);
  if octave, ob_simulink ('compatibility',previous); end
end
