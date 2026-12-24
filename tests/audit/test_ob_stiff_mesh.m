function test_ob_stiff_mesh ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_stiff_mesh';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name,octave,previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[name '/' id],varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Discrete/Zero-Order Hold','Hold','SampleTime','.25');
  add ('Math Operations/Sum','Error','Inputs','+-');
  add ('Math Operations/Gain','Fast','Gain','500');
  add ('Continuous/Integrator','X','InitialCondition','1');
  add ('Continuous/Integrator','Y','InitialCondition','1');
  add ('Math Operations/Gain','Slow','Gain','-1');
  add ('Sinks/Out1','A'); add ('Sinks/Out1','B'); add ('Sinks/Out1','C');
  wire ('Time/1','Hold/1'); wire ('Hold/1','Error/1'); wire ('X/1','Error/2');
  wire ('Error/1','Fast/1'); wire ('Fast/1','X/1');
  wire ('Y/1','Slow/1'); wire ('Slow/1','Y/1');
  wire ('X/1','A/1'); wire ('Y/1','B/1'); wire ('Hold/1','C/1');
  set_param (name,'StopTime','1.12','Solver','ode15s','MaxStep','.04', ...
             'RelTol','1e-6','AbsTol','1e-8','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for offset = [0 .0625]
    set_param ([name '/Hold'],'SampleTime',mat2str ([.25 offset]));
    out = sim (name);
    t = out.tout(:); y = out.yout;
    assert (t(1) == 0 && t(end) == 1.12 && all (diff(t) > 0));
    assert (max (diff(t)) <= .04+1e-12 && min (diff(t)) < 1e-4);
    x = exp (-500*t); u = zeros (size (t));
    last = 0;
    for hit = offset:.25:1.12
      assert (any (t == hit));
      idx = t >= hit;
      x(idx) = x(idx) + (hit-last)*(1-exp (-500*(t(idx)-hit)));
      u(idx) = hit; last = hit;
    end
    err = max (abs (y-[x exp(-t) u]));
    fprintf ('Offset %g, %d rows, max errors %s\n',offset,numel(t),mat2str(err,4));
    assert (all (err < [3e-5 3e-5 1e-12]));
  end
  if octave
    fast = sim (name,'SimulationMode','accelerator');
    assert (~fast.SimulationMetadata.Accelerated);
    assert (isequal (fast.tout,out.tout) && isequal (fast.yout,out.yout));
  end
  delete_line (name,'Hold/1','Error/1');
  delete_line (name,'Hold/1','C/1');
  saved = {};
  if evalin ('base','exist(''ob_stiff_data'',''var'')')
    saved = {evalin('base','ob_stiff_data')};
  end
  restore = onCleanup (@() restore_data (saved));
  assignin ('base','ob_stiff_data',[0 0;.3125 0;.3125 1;.8125 1]);
  add ('Sources/From Workspace','Drive','VariableName','ob_stiff_data', ...
       'SampleTime','0','Interpolate','on','OutputAfterFinalValue','Setting to zero');
  wire ('Drive/1','Error/1'); wire ('Drive/1','C/1');
  out = sim (name,'MaxStep','auto');
  t = out.tout(:); y = out.yout;
  x = exp(-500*t) + exp(-500*max(0,t-.8125)) - exp(-500*max(0,t-.3125));
  assert (max (abs (y(:,1)-x)) < 3e-5);
  assert (max (abs (y(:,2)-exp(-t))) < 3e-5);
  assert (all (y(:,3) == double (t >= .3125 & t <= .8125)));
  if octave
    assert (all (diff(t) > 0) && max (diff(t)) <= 1.12/50+1e-12);
    assert (any (t == .3125) && any (t == .8125));
  end
  disp ('Stiff workspace response passed');
end

function restore_data (saved)
  if isempty (saved), evalin ('base','clear ob_stiff_data');
  else, assignin ('base','ob_stiff_data',saved{1}); end
end

function finish_test (name,octave,previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
