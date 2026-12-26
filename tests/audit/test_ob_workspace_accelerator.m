function test_ob_workspace_accelerator ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  name = 'ob_workspace_accelerator';
  new_system (name);
  saved = {};
  if (evalin ('base','exist(''ob_stage_input'',''var'')'))
    saved = {evalin('base','ob_stage_input')};
  endif
  cleanup = onCleanup (@() finish_test (name,previous,saved));
  data = [0 2; .22 -1; .37 4; .68 3; 1.21 0; 1.63 6; 2 2];
  assignin ('base','ob_stage_input',data);
  add_block ('simulink/Sources/From Workspace',[name '/Input'], ...
             'VariableName','ob_stage_input','OutputAfterFinalValue','Holding final value');
  add_block ('simulink/Continuous/Integrator',[name '/Area']);
  add_block ('simulink/Sinks/Out1',[name '/X']);
  add_block ('simulink/Sinks/Out1',[name '/U']);
  add_line (name,'Input/1','Area/1'); add_line (name,'Area/1','X/1');
  add_line (name,'Input/1','U/1');
  set_param (name,'StopTime','2','MaxStep','.3','Solver','ode45','SaveFormat','Array');
  for rate = {'.5','[.5 .125]','0'}
    for method = {'off','on'}
      set_param ([name '/Input'],'SampleTime',rate{1},'Interpolate',method{1});
      ref = sim (name);
      if (strcmp (rate{1},'0'))
        [model,~,opt] = ob_simulink ('get_model',name);
        r = ob_accelerate (model,[0 2],opt,8,true);
        ids = find (strcmp ({model.blocks.type},'Outport'));
        values = cell2mat (r.values(:,ids));
        assert (max (abs (r.t(:)-ref.tout(:))) < 1e-8);
        assert (max (abs (values(:)-ref.yout(:))) < 1e-8);
        assert (! any (ismember (data(2:end-1,1),r.t)));
      else
        for mode = {'accelerator','rapid-accelerator'}
          out = sim (name,'SimulationMode',mode{1});
          assert (strcmp (out.result.compiled_mesh,'ode45'));
          assert (isequal (out.tout,ref.tout));
          assert (max (abs (out.yout(:)-ref.yout(:))) < 1e-10);
          assert (numel(out.tout)==out.SimulationMetadata.IntegrationSteps+1);
        endfor
      endif
    endfor
  endfor
  assignin ('base','ob_stage_input',[0 2; .5 2; .5 4; 2 4]);
  ref = sim (name);
  [model,~,opt] = ob_simulink ('get_model',name);
  r = ob_accelerate (model,[0 2],opt,8,true);
  ids = find (strcmp ({model.blocks.type},'Outport'));
  values = cell2mat (r.values(:,ids));
  assert (strcmp (r.compiled_mesh,'ode45'));
  assert (isequal (r.t(:),ref.tout(:)) && max (abs (values(:)-ref.yout(:))) < 1e-9);
  assert (nnz (abs (r.t-.5)<1e-12)==3);
  fast = sim (name,'SimulationMode','accelerator');
  assert (fast.SimulationMetadata.Accelerated && strcmp (fast.result.compiled_mesh,'ode45'));
  assert (isequal (fast.tout,ref.tout) && max (abs (fast.yout(:)-ref.yout(:))) < 1e-9);
  set_param ([name '/Input'],'SampleTime','.5');
  out = sim (name,'SimulationMode','accelerator');
  assert (strcmp (out.result.compiled_mesh,'ode45'));
  assert (abs (out.yout(end,1)-7)<1e-10 && out.yout(out.tout==.5,2)==4);
  % A continuous source still schedules a jump when all consumers
  % are downstream of an explicit hold.
  set_param ([name '/Input'],'SampleTime','0');
  delete_line (name,'Input/1','Area/1'); delete_line (name,'Input/1','U/1');
  add_block ('simulink/Discrete/Zero-Order Hold',[name '/Hold'],'SampleTime','.5');
  add_line (name,'Input/1','Hold/1'); add_line (name,'Hold/1','Area/1');
  add_line (name,'Hold/1','U/1');
  ref = sim (name);
  out = sim (name,'SimulationMode','accelerator');
  assert (out.SimulationMetadata.Accelerated && strcmp (out.result.compiled_mesh,'ode45'));
  assert (isequal (out.tout,ref.tout) && isequal (out.yout,ref.yout));
  assert (nnz (abs (out.tout-.5)<1e-12)==3);
  disp ('Compiled workspace sampling passed');
endfunction

function finish_test (name,previous,saved)
  close_system (name,0);
  ob_simulink ('compatibility',previous);
  if (isempty (saved)), evalin ('base','clear ob_stage_input');
  else assignin ('base','ob_stage_input',saved{1}); endif
endfunction
