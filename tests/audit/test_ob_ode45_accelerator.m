function test_ob_ode45_accelerator ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  name = 'ob_ode45_accelerator';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name,previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[name '/' id],varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Continuous/Integrator','State','InitialCondition','1');
  add ('Math Operations/Gain','Decay','Gain','-40');
  add ('Sources/Clock','Time');
  add ('Discrete/Zero-Order Hold','Sample','SampleTime','.1');
  add ('Discrete/Unit Delay','Memory','SampleTime','.3','InitialCondition','-1');
  add ('Sinks/Out1','X'); add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('State/1','Decay/1'); wire ('Decay/1','State/1');
  wire ('Time/1','Sample/1'); wire ('Time/1','Memory/1');
  wire ('State/1','X/1'); wire ('Sample/1','Y/1'); wire ('Memory/1','Z/1');
  set_param (name,'StopTime','1.2','Solver','ode45','MaxStep','.25', ...
             'RelTol','1e-7','AbsTol','1e-10','SaveFormat','Array');
  for rate = {'.1','[.1 .025]'}
    set_param ([name '/Sample'],'SampleTime',rate{1});
    ref = sim (name);
    for mode = {'accelerator','rapid-accelerator'}
      out = sim (name,'SimulationMode',mode{1});
      assert (out.SimulationMetadata.Accelerated && strcmp (out.result.compiled_mesh,'ode45'));
      t = out.tout(:);
      assert (t(1)==0 && t(end)==1.2 && all (diff(t)>0));
      assert (numel(t)==out.SimulationMetadata.IntegrationSteps+1);
      assert (max (abs (out.yout(:,1)-exp(-40*t))) < 2e-7);
      assert (max (abs (t-ref.tout(:))) < 1e-8);
      assert (max (abs (out.yout(:)-ref.yout(:))) < 1e-8);
    endfor
  endfor
  % Zero initial slope proposes the whole interval. Rejected trials
  % must not appear in the log or increment the accepted step count.
  add ('Math Operations/Sum','Drive','Inputs','++');
  delete_line (name,'Decay/1','State/1');
  wire ('Time/1','Drive/1'); wire ('Decay/1','Drive/2'); wire ('Drive/1','State/1');
  set_param ([name '/State'],'InitialCondition','0');
  set_param ([name '/Sample'],'SampleTime','.1');
  out = sim (name,'SimulationMode','accelerator');
  t = out.tout(:);
  assert (strcmp (out.result.compiled_mesh,'ode45') && t(2)<.01);
  assert (all (diff(t)>0) && numel(t)==out.SimulationMetadata.IntegrationSteps+1);
  assert (max (abs (out.yout(:,1)-(40*t+expm1(-40*t))/1600)) < 1e-8);
  model = ob_oscillator ();
  opt = struct ('solver','ode45','maxstep',.4,'reltol',1e-8,'abstol',1e-11);
  mesh = ob_accelerate (model,[1 4],opt,8,true);
  fixed = ob_accelerate (model,[1 4],opt);
  [again,info] = ob_accelerate (model,[1 4],opt,8,true);
  assert (info.reused_export && isequal (mesh,again));
  assert (rows (fixed.t)==2 && rows (mesh.t)>10);
  assert (max (abs (cell2mat(mesh.values(:,1))-cos(mesh.t-1))) < 1e-7);
  disp ('Compiled adaptive ode45 logging passed');
endfunction

function finish_test (name,previous)
  close_system (name,0);
  ob_simulink ('compatibility',previous);
endfunction
