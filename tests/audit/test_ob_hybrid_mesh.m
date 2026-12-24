function test_ob_hybrid_mesh ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_hybrid_mesh';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Constant','Two','Value','2');
  add ('Sources/Clock','Time');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y');
  wire ('Two/1','Area/1'); wire ('Area/1','Y/1');
  set_param (name,'StopTime','3','Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for k = 1:9
    if k == 2
      set_param (name,'MaxStep','.4');
    elseif k == 3
      add ('Discrete/Discrete-Time Integrator','State','SampleTime','.5','InitialCondition','1');
      add ('Sinks/Out1','Z');
      wire ('Two/1','State/1'); wire ('State/1','Z/1');
    elseif k == 4
      delete_line (name,'Two/1','Area/1'); wire ('State/1','Area/1');
    elseif k == 5
      set_param (name,'MaxStep','auto');
    elseif k == 6
      set_param ([name '/State'],'SampleTime','[.5 .125]');
    elseif k == 7
      set_param ([name '/Area'],'InitialCondition','1');
      set_param (name,'MaxStep','.25');
    elseif k == 8
      delete_line (name,'State/1','Area/1');
      add ('Math Operations/Gain','Decay','Gain','-4');
      wire ('Area/1','Decay/1'); wire ('Decay/1','Area/1');
      set_param (name,'RelTol','1e-6','AbsTol','1e-9');
    elseif k == 9
      set_param (name,'RelTol','1e-3','AbsTol','auto');
    end
    out = sim (name);
    t = out.tout(:);
    mesh = reference_times (k);
    assert (numel (t) == numel (mesh) && max (abs (t-mesh(:))) < 1e-8);
    offset = .125*(k >= 6);
    hits = offset:.5:3;
    held = sum (t+1e-12 >= hits,2);
    area = sum (max (0,t-hits),2);
    if k <= 3
      area = 2*t;
    elseif k == 7
      area = area+1;
    elseif k >= 8
      area = exp (-4*t);
    end
    tol = [1e-10*ones(1,7) 2e-7 1e-4];
    assert (max (abs (out.yout(:,1)-area)) < tol(k));
    if k >= 3, assert (isequal (out.yout(:,2),held)); end
    if octave
      assert (out.SimulationMetadata.IntegrationSteps == numel (t)-1);
      if any (k == [4 6 8])
        fast = sim (name,'SimulationMode','accelerator');
        assert (fast.SimulationMetadata.Accelerated && isequal (fast.tout,t));
        assert (max (abs (fast.yout(:,1)-area)) < tol(k));
        assert (isequal (fast.yout(:,2),held));
      end
    end
  end
  out = sim (name,'OutputOption','SpecifiedOutputTimes','OutputTimes','[0 .3 1.1 3]');
  assert (isequal (out.tout(:),[0;.3;1.1;3]));
  % Decimal solver steps and sample hits should coincide only once.
  set_param ([name '/Decay'],'Gain','0');
  set_param ([name '/State'],'SampleTime','[.4 .1]');
  set_param (name,'MaxStep','.1');
  out = sim (name);
  grid = (0:.1:3)';
  assert (numel (out.tout) == numel (grid) && max (abs (out.tout(:)-grid)) < 1e-12);
  assert (max (abs (out.yout(:,1)-1)) < 1e-12);
  n = sum (grid+1e-12 >= (.1:.4:3),2);
  assert (max (abs (out.yout(:,2)-(n > 0).*(1+.8*(n-1)))) < 1e-12);
  disp ('Adaptive hybrid output times passed');
end

function mesh = reference_times (k)
  % Constant slopes grow fivefold until MaxStep or a scheduled hit.
  % Decay traces below were recorded with Simulink R2026b.
  if k == 8
    mesh = [0 .012619146889604 .06482937505987 .11691442304835 .125 ...
      .16542788475825 .22262315044403 .28138964980911 .34287750157797 ...
      .40727068267568 .47484968371032 .54593109921245 .625 .70413962599503 ...
      .78844511862531 .87811856162016 .9738912987847 1.0765960587945 1.125 ...
      1.247149622453 1.3712887789897 1.5080895761553 1.625 1.7939223377198 ...
      1.976573710431 2.125 2.3684240442587 2.6184240442587 2.625 ...
      2.6578797787065 2.8222786722388 3];
  elseif k == 9
    mesh = [0 .050237728630192 .125 .33720111108517 .5535056668292 .625:.25:2.875 3];
  else
    bounds = [.06 .4 .4 .4 .06 .06 .25];
    slopes = [2 2 2 1 1 0 0];
    h = bounds(k);
    if slopes(k) > 0, h = .8*(1e-3)^.2*1e-3/slopes(k); end
    stops = 3;
    if k >= 6, stops = [.125:.5:3 3];
    elseif k >= 3, stops = .5:.5:3; end
    mesh = 0;
    for stop = stops
      while stop-mesh(end) > h+1e-12
        mesh(end+1) = mesh(end)+h;
        h = min (bounds(k),5*h);
      end
      h = min (bounds(k),5*(stop-mesh(end)));
      mesh(end+1) = stop;
    end
  end
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
