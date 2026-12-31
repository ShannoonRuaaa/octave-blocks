function test_ob_stiff_cycles ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  saved = {};
  if evalin ('base','exist(''ob_cycle_data'',''var'')')
    saved = {evalin('base','ob_cycle_data')};
  end
  name = 'ob_stiff_cycles';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name,octave,previous,saved));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[name '/' id],varargin{:});
  wire = @(a,b) add_line (name,a,b);
  levels = {[2 -1 4],[-1 3]};
  for j = 1:2
    data(j) = struct ('time',[],'signals',struct ('values',levels{j}(:),'dimensions',1));
    add ('Sources/From Workspace',['Drive' num2str(j)], ...
         'VariableName',sprintf ('ob_cycle_data(%d)',j),'SampleTime','.25', ...
         'Interpolate','off','OutputAfterFinalValue','Cyclic repetition');
  end
  assignin ('base','ob_cycle_data',data);
  add ('Math Operations/Sum','Error','Inputs','++-');
  add ('Math Operations/Gain','Rate','Gain','100');
  add ('Continuous/Integrator','State');
  add ('Sinks/Out1','A'); add ('Sinks/Out1','B'); add ('Sinks/Out1','Y');
  wire ('Drive1/1','Error/1'); wire ('Drive2/1','Error/2');
  wire ('State/1','Error/3'); wire ('Error/1','Rate/1'); wire ('Rate/1','State/1');
  wire ('Drive1/1','A/1'); wire ('Drive2/1','B/1'); wire ('State/1','Y/1');
  set_param (name,'StopTime','1.87','MaxStep','.08','Solver','ode15s', ...
             'RelTol','1e-6','AbsTol','1e-8','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for rates = {[.125 0;.25 .0625],[.1 .05;.15 0],[.25 0;.25 0]}
    rate = rates{1};
    for j = 1:2
      set_param ([name '/Drive' num2str(j)],'SampleTime',mat2str (rate(j,:)));
    end
    out = sim (name);
    t = out.tout(:); y = out.yout;
    assert (t(1) == 0 && t(end) == 1.87 && all (diff(t) > 0));
    assert (min (diff(t)) < 1e-4 && max (diff(t)) <= .08+1e-12);
    % Superpose the exact first-order responses to both trains of steps.
    x = zeros (size (t));
    for j = 1:2
      u = zeros (size (t)); last = 0;
      hits = rate(j,2):rate(j,1):1.87;
      for k = 1:numel (hits)
        hit = hits(k);
        assert (min (abs (t-hit)) < 1e-12);
        value = levels{j}(1+mod(k-1,numel(levels{j})));
        u(t >= hit-1e-12) = value;
        x = x + (value-last)*(1-exp (-100*max (0,t-hit)));
        last = value;
      end
      assert (isequal (y(:,j),u));
    end
    err = max (abs (y(:,3)-x));
    fprintf ('Rates %s, %d steps, maximum error %.4g\n',mat2str(rate),numel(t)-1,err);
    assert (err < 1e-4);
  end
  % The final pair of synchronous sources can supply identical sampled
  % values from timestamped tables. Unobserved rows between hits must
  % not interrupt IDA or change its accepted times.
  for j = 1:2
    data(j).time = (0:1/64:2)';
    ticks = floor (4*data(j).time);
    values = levels{j}(1+mod(ticks,numel(levels{j})));
    values(mod (data(j).time,.25) ~= 0) = 17;
    data(j).signals.values = values(:);
    set_param ([name '/Drive' num2str(j)],'OutputAfterFinalValue','Holding final value');
  end
  assignin ('base','ob_cycle_data',data);
  timed = sim (name);
  fprintf ('Timestamped playback, %d steps\n',numel(timed.tout)-1);
  assert (isequal (timed.tout,out.tout) && isequal (timed.yout,out.yout));
end

function finish_test (name,octave,previous,saved)
  close_system (name,0);
  if isempty (saved), evalin ('base','clear ob_cycle_data');
  else, assignin ('base','ob_cycle_data',saved{1}); end
  if octave, ob_simulink ('compatibility',previous); end
end
