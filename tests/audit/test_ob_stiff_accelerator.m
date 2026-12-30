function test_ob_stiff_accelerator ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  name = 'ob_compiled_stiff';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name,previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[name '/' id],varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Continuous/Integrator','State','InitialCondition','1');
  add ('Math Operations/Gain','Decay','Gain','-100');
  add ('Sources/Clock','Time');
  add ('Math Operations/Sum','Sum','Inputs','++');
  add ('Sinks/Out1','X'); add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('State/1','Decay/1'); wire ('Decay/1','State/1');
  wire ('State/1','Sum/1'); wire ('Time/1','Sum/2');
  wire ('State/1','X/1'); wire ('Decay/1','Y/1'); wire ('Sum/1','Z/1');
  set_param (name,'StopTime','1','Solver','ode15s','RelTol','1e-6', ...
             'AbsTol','1e-9','SaveFormat','Array');
  for start = [0 .125]
    set_param (name,'StartTime',num2str (start));
    normal = sim (name);
    for mode = {'accelerator','rapid-accelerator'}
      fast = sim (name,'SimulationMode',mode{1});
      assert (fast.SimulationMetadata.Accelerated);
      t = fast.tout(:);
      assert (t(1) == start && t(end) == 1 && all (diff(t)>0));
      assert (max (diff(t)) <= (1-start)/50+1e-12);
      assert (isequal (t,normal.tout(:)) && isequal (fast.yout,normal.yout));
      x = exp (-100*(t-start));
      assert (max (abs (fast.yout(:,1)-x)) < 1e-5);
      assert (isequal (fast.yout(:,2),-100*fast.yout(:,1)));
      assert (isequal (fast.yout(:,3),fast.yout(:,1)+t));
      sparse = sim (name,'SimulationMode',mode{1},'OutputOption','SpecifiedOutputTimes', ...
                    'OutputTimes',mat2str ([start 1]));
      assert (sparse.SimulationMetadata.Accelerated && isequal (sparse.tout(:),[start;1]));
    endfor
  endfor
  % Identical model, time span and options exercise both cache entries.
  model = ob_oscillator ();
  opt = struct ('solver','ode15s','maxstep',.05,'reltol',1e-7,'abstol',1e-9);
  fixed = ob_accelerate (model,[0 2],opt);
  mesh = ob_accelerate (model,[0 2],opt,8,true);
  assert (rows (mesh.t) == mesh.integration_steps+1 && rows (mesh.t)>40);
  assert (isequal (mesh.values([1 end],:),fixed.values));
  assert (max (abs (cell2mat(mesh.values(:,1))-cos(mesh.t))) < 1e-5);
  again = ob_accelerate (model,[0 2],opt);
  assert (isequal (again.t,fixed.t) && isequal (again.values,fixed.values));
  % Compare the held and interpolated limits of a workspace jump.
  saved = {};
  if evalin ('base','exist(''ob_compiled_drive'',''var'')')
    saved = {evalin('base','ob_compiled_drive')};
  endif
  restore = onCleanup (@() restore_data (saved));
  assignin ('base','ob_compiled_drive',[0 0;.25 0;.25 1;.5 2;.75 2]);
  delete_line (name,'Decay/1','State/1');
  add ('Sources/From Workspace','Drive','VariableName','ob_compiled_drive', ...
       'SampleTime','0','OutputAfterFinalValue','Setting to zero');
  add ('Sinks/Out1','Input');
  wire ('Drive/1','State/1'); wire ('Drive/1','Input/1');
  set_param (name,'StartTime','0','MaxStep','.09');
  for method = {'on','off'}
    set_param ([name '/Drive'],'Interpolate',method{1});
    normal = sim (name);
    fast = sim (name,'SimulationMode','accelerator');
    assert (fast.SimulationMetadata.Accelerated);
    assert (isequal (normal.tout,fast.tout) && isequal (normal.yout,fast.yout));
    assert (fast.yout(fast.tout==.25,4) == 1);
    assert (fast.yout(fast.tout==.75,4) == 2 && fast.yout(end,4) == 0);
  endfor
  disp ('Compiled adaptive IDA logging passed');
endfunction

function restore_data (saved)
  if isempty (saved), evalin ('base','clear ob_compiled_drive');
  else, assignin ('base','ob_compiled_drive',saved{1}); endif
endfunction

function finish_test (name,previous)
  close_system (name,0);
  ob_simulink ('compatibility',previous);
endfunction
