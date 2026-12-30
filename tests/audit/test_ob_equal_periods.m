function test_ob_equal_periods ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_equal_periods';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  add ('Sources/Constant','Two','Value','2');
  add ('Discrete/Discrete-Time Integrator','Count','SampleTime','-1');
  for item = {'Count','A','B'}
    id = item{1};
    if ~strcmp (id,'Count'), add ('Discrete/Zero-Order Hold',id); end
    add ('Sinks/Out1',[id 'out']);
    add_line (name,'Two/1',[id '/1']);
    add_line (name,[id '/1'],[id 'out/1']);
  end
  set_param (name,'Solver','ode4','FixedStep','.125','StopTime','3','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for offsets = [.375 .125; .125 .375; .25 0; 0 .25; .125 .25; .25 .125]'
    set_param ([name '/A'],'SampleTime',mat2str ([.5 offsets(1)]));
    set_param ([name '/B'],'SampleTime',mat2str ([.5 offsets(2)]));
    out = sim (name);
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    rate = get_param ([name '/Count'],'CompiledSampleTime');
    if ~octave, clear stop; end
    offset = min (offsets);
    assert (isequal (rate,[.5 offset]));
    t = (0:.125:3)';
    assert (isequal (out.tout(:),t));
    expected = max (0,floor ((t-offset)/.5));
    assert (isequal (out.yout(:,1),expected));
    if octave
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 2 5 10 15 21 25];
      r = ob_run (model,t(idx)');
      c = ob_accelerate (model,t(idx)');
      for result = {r,c}
        assert (isequal (cell2mat (result{1}.values(:,ids(1))),expected(idx)));
      end
    end
  end
  disp ('Equal-period clock checks passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
