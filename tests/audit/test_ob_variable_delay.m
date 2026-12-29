function test_ob_variable_delay ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  m = 'ob_variable_delay';
  new_system (m);
  cleanup = onCleanup (@() finish_variable (m, octave, previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[m '/' id],varargin{:});
  add ('Sources/Clock','Time');
  add ('Sources/Ramp','Length','slope','-2','InitialOutput','4.9');
  add ('Discrete/Delay','D','DelayLengthSource','Input port', ...
       'DelayLengthUpperLimit','3','InitialCondition','[10 20 30]','SampleTime','[.5 .25]');
  add ('Sinks/Out1','Y');
  add ('Sources/Constant','One','Value','1');
  add ('Discrete/Delay','Inherited','DelayLengthSource','Input port', ...
       'DelayLengthUpperLimit','2','InitialCondition','[40 50]','SampleTime','-1');
  add ('Sinks/Out1','Z');
  add_line (m,'Time/1','D/1');
  add_line (m,'Length/1','D/2');
  add_line (m,'D/1','Y/1');
  add_line (m,'D/1','Inherited/1');
  add_line (m,'One/1','Inherited/2');
  add_line (m,'Inherited/1','Z/1');
  set_param (m,'StopTime','3.5','Solver','ode4','FixedStep','.25','SaveFormat','Array');
  if ~octave, set_param (m,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  out = sim (m);
  % At hits the requested lengths are 4.4, 3.4, 2.4, 1.4, .4, -.6, -1.6.
  hits = [10;20;.25;1.25;2.25;2.75;3.25];
  for pass = 1:2
    if pass == 2
      % Increase the delay after bypassing the history for two hits.
      set_param ([m '/Length'],'slope','2','InitialOutput','-1');
      out = sim (m);
      hits = [.25;.75;.75;.75;.75;1.25;1.75];
    end
    samples = [hits [50;hits(1:end-1)]];
    expected = [0 0;samples(ceil((1:14)/2),:)];
    if octave, assert (get_param ([m '/Inherited'],'CompiledSampleTime'), [.5 .25]); end
    assert (isequal (out.yout,expected));
    if octave
      model = ob_simulink ('get_model',m);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 2 4 7 10 14 15];
      for run = {@ob_run,@ob_accelerate}
        r = run{1} (model,(idx-1)/4,struct ('solver','ode45'));
        assert (cell2mat (r.values(:,ids)),expected(idx,:));
      end
    end
  end
  if octave
    fail ("set_param ([m '/D'],'DelayLengthUpperLimit','1.5')", 'positive integer');
    fail ("set_param ([m '/D'],'DelayLengthSource','other')", 'Dialog or Input port');
  end
  disp ('Variable delay length and inherited timing passed');
end

function finish_variable (m, octave, previous)
  close_system (m,0);
  if octave, ob_simulink ('compatibility',previous); end
end
