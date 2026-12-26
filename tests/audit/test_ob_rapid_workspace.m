function test_ob_rapid_workspace ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  name = 'ob_rapid_workspace';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name,previous));
  source = [name '/U'];
  add_block ('simulink/Sources/From Workspace',source,'SampleTime','0', ...
             'VariableName','[0 2; .5 2; .5 4; 2 4]', ...
             'Interpolate','on','OutputAfterFinalValue','Holding final value');
  add_block ('simulink/Continuous/Integrator',[name '/Area']);
  add_block ('simulink/Sinks/Out1',[name '/X']);
  add_block ('simulink/Sinks/Out1',[name '/Input']);
  add_line (name,'U/1','Area/1'); add_line (name,'Area/1','X/1');
  add_line (name,'U/1','Input/1');
  set_param (name,'StopTime','2','MaxStep','.3','Solver','ode45','SaveFormat','Array');
  out = compare_run (name);
  assert (nnz (abs (out.tout-.5)<1e-12)==3);
  assert (abs (out.yout(end,1)-7)<1e-9);

  set_param (source,'VariableName','[0 2; .5 -1; 1 4]', ...
             'OutputAfterFinalValue','Setting to zero');
  for method = {'on','off'}
    set_param (source,'Interpolate',method{1});
    out = compare_run (name);
    assert (out.yout(out.tout==1,2)==4 && all (out.yout(out.tout>1,2)==0));
  endfor

  % A continuous jump can coincide with a downstream sample hit.
  set_param (source,'VariableName','[0 2; .5 2; .5 4; 2 4]', ...
             'Interpolate','on','OutputAfterFinalValue','Holding final value');
  delete_line (name,'U/1','Area/1'); delete_line (name,'U/1','Input/1');
  add_block ('simulink/Discrete/Zero-Order Hold',[name '/Hold'],'SampleTime','.5');
  add_line (name,'U/1','Hold/1'); add_line (name,'Hold/1','Area/1');
  add_line (name,'Hold/1','Input/1');
  out = compare_run (name);
  assert (nnz (abs (out.tout-.5)<1e-12)==3);
  disp ('Rapid workspace jumps, zero endings and coincident hits passed');
endfunction

function finish_test (name,previous)
  close_system (name,0);
  ob_simulink ('compatibility',previous);
endfunction

function fast = compare_run (name)
  ref = sim (name);
  fast = sim (name,'SimulationMode','rapid-accelerator');
  assert (fast.SimulationMetadata.Accelerated && strcmp (fast.result.compiled_mesh,'ode45'));
  assert (isequal (fast.tout,ref.tout) && all (diff (fast.tout)>0));
  assert (max (abs (fast.yout(:)-ref.yout(:)))<1e-9);
endfunction
