function test_ob_ode45_offsets ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_offset_plant';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name,octave,previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[name '/' id],varargin{:});
  add ('Sources/Constant','U','Value','2');
  add ('Sources/From Workspace','Gate','SampleTime','[.5 .125]', ...
       'VariableName','[0 1; .5 0; 1 1; 1.5 0; 2 0]', ...
       'Interpolate','off','OutputAfterFinalValue','Holding final value');
  add ('Ports & Subsystems/Enabled Subsystem','Plant');
  sub = [name '/Plant'];
  delete_line (sub,'In1/1','Out1/1');
  add ('Continuous/Integrator','Plant/X');
  add_line (sub,'In1/1','X/1'); add_line (sub,'X/1','Out1/1');
  add ('Sinks/Out1','Y');
  add_line (name,'U/1','Plant/1'); add_line (name,'Gate/1','Plant/Enable');
  add_line (name,'Plant/1','Y/1');
  set_param (name,'Solver','ode45','StopTime','2','MaxStep','.18','SaveFormat','Array');
  if ~octave
    set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on');
  end
  check_run (name,octave,.125:.5:2);
  check_stop (name,octave);
  set_param (name,'StopTime','2');
  set_param ([name '/Gate'],'SampleTime','[.5 .125]');
  delete_line (sub,'In1/1','X/1');
  add ('Discrete/Zero-Order Hold','Plant/Hold','SampleTime','[.25 .125]');
  add_line (sub,'In1/1','Hold/1'); add_line (sub,'Hold/1','X/1');
  check_run (name,octave,.125:.25:2);
  set_param ([sub '/Hold'],'SampleTime','[.3 .1]');
  check_stop (name,octave);
  disp ('Offset subsystem clocks passed');
end

function check_stop (name,octave)
  % The last hit at .1 + 3*.3 is one representable value below 1.
  set_param (name,'StopTime','1');
  set_param ([name '/Gate'],'SampleTime','[.3 .1]');
  ref = sim (name);
  assert (ref.tout(end)==1 && nnz (abs (ref.tout-1)<1e-14)==1);
  assert (abs (ref.yout(end)-1.2)<1e-10);
  if octave
    fast = sim (name,'SimulationMode','accelerator');
    assert (strcmp (fast.result.compiled_mesh,'ode45'));
    assert (isequal (fast.tout,ref.tout));
    assert (max (abs (fast.yout-ref.yout))<1e-10);
  end
end

function check_run (name,octave,hits)
  ref = sim (name);
  t = ref.tout(:);
  assert (all (diff(t)>0) && all (ismember (hits,t)));
  active = min (.5,max (0,t-.125)) + min (.5,max (0,t-1.125));
  assert (max (abs (ref.yout(:)-2*active)) < 1e-10);
  if octave
    fast = sim (name,'SimulationMode','accelerator');
    assert (fast.SimulationMetadata.Accelerated && strcmp (fast.result.compiled_mesh,'ode45'));
    assert (isequal (fast.tout(:),t));
    assert (max (abs (fast.yout(:)-2*active)) < 1e-10);
  end
end

function finish_test (name,octave,previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
