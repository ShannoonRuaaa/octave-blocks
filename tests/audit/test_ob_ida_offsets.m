function test_ob_ida_offsets ()
  % Verify compiled adaptive ode15s (SUNDIALS IDA) logging with explicit
  % offset clocks on flat periodic blocks and sampled conditional subsystems,
  % including coincident parent/child hits and final decimal tick rounding.
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  has_interp = true;
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
    features = __octave_config_info__ ('build_features');
    has_interp = logical (features.SUNDIALS_IDA && features.SUNDIALS_NVECSERIAL);
  else
    load_system ('simulink');
  end
  name = 'ob_ida_offset_plant';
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
  set_param (name,'Solver','ode15s','StopTime','2','MaxStep','.18', ...
             'RelTol','1e-7','AbsTol','1e-9','SaveFormat','Array');
  if ~octave
    set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on');
  end
  check_run (name,octave,has_interp,.125:.5:2);
  check_stop (name,octave,has_interp);
  set_param (name,'StopTime','2');
  set_param ([name '/Gate'],'SampleTime','[.5 .125]');
  delete_line (sub,'In1/1','X/1');
  add ('Discrete/Zero-Order Hold','Plant/Hold','SampleTime','[.25 .125]');
  add_line (sub,'In1/1','Hold/1'); add_line (sub,'Hold/1','X/1');
  check_run (name,octave,has_interp,.125:.25:2);
  set_param ([sub '/Hold'],'SampleTime','[.3 .1]');
  check_stop (name,octave,has_interp);
  % Flat periodic offset clock with final decimal tick rounding near stop.
  check_flat_offset (octave,has_interp);
  check_resettable_offset (octave,has_interp);
  disp ('Offset ode15s subsystem clocks passed');
end

function check_stop (name,octave,has_interp)
  % The last hit at .1 + 3*.3 is one representable value below 1.
  set_param (name,'StopTime','1');
  set_param ([name '/Gate'],'SampleTime','[.3 .1]');
  if ~octave || has_interp
    ref = sim (name);
    assert (ref.tout(end)==1 && nnz (abs (ref.tout-1)<1e-14)==1);
    assert (abs (ref.yout(end)-1.2)<1e-6);
  end
  if octave
    for mode = {'accelerator','rapid-accelerator'}
      fast = sim (name,'SimulationMode',mode{1});
      assert (fast.SimulationMetadata.Accelerated && strcmp (fast.result.compiled_mesh,'ode15s'));
      assert (fast.tout(end)==1 && nnz (abs (fast.tout-1)<1e-14)==1);
      assert (abs (fast.yout(end)-1.2)<1e-6);
      if has_interp
        assert (isequal (fast.tout,ref.tout));
        assert (max (abs (fast.yout-ref.yout))<1e-9);
      end
    end
  end
end

function check_run (name,octave,has_interp,hits)
  if ~octave || has_interp
    ref = sim (name);
    verify_trace (ref.tout(:),ref.yout(:),hits);
  end
  if octave
    for mode = {'accelerator','rapid-accelerator'}
      fast = sim (name,'SimulationMode',mode{1});
      assert (fast.SimulationMetadata.Accelerated && strcmp (fast.result.compiled_mesh,'ode15s'));
      verify_trace (fast.tout(:),fast.yout(:),hits);
      if has_interp
        assert (isequal (fast.tout(:),ref.tout(:)));
        assert (max (abs (fast.yout(:)-ref.yout(:)))<1e-9);
      end
    end
  end
end

function verify_trace (t,y,hits)
  assert (all (diff(t)>0) && all (ismember (hits,t)));
  active = min (.5,max (0,t-.125)) + min (.5,max (0,t-1.125));
  assert (max (abs (y-2*active)) < 1e-6);
end

function check_flat_offset (octave,has_interp)
  name = 'ob_ida_flat_offset';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add_block ('simulink/Sources/Clock',[name '/T']);
  add_block ('simulink/Discrete/Zero-Order Hold',[name '/Hold'],'SampleTime','[.3 .1]');
  add_block ('simulink/Continuous/Integrator',[name '/Area']);
  add_block ('simulink/Sinks/Out1',[name '/Y']);
  add_line (name,'T/1','Hold/1'); add_line (name,'Hold/1','Area/1'); add_line (name,'Area/1','Y/1');
  set_param (name,'Solver','ode15s','StopTime','1','MaxStep','.15', ...
             'RelTol','1e-7','AbsTol','1e-9','SaveFormat','Array');
  if ~octave
    set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on');
  end
  expected = 0.1*0.3 + 0.4*0.3 + 0.7*0.3;
  if ~octave || has_interp
    ref = sim (name);
    assert (ref.tout(end)==1 && nnz (abs (ref.tout-1)<1e-14)==1);
    assert (abs (ref.yout(end)-expected)<1e-6);
  end
  if octave
    for mode = {'accelerator','rapid-accelerator'}
      fast = sim (name,'SimulationMode',mode{1});
      assert (fast.SimulationMetadata.Accelerated && strcmp (fast.result.compiled_mesh,'ode15s'));
      assert (fast.tout(end)==1 && nnz (abs (fast.tout-1)<1e-14)==1);
      assert (abs (fast.yout(end)-expected)<1e-6);
      if has_interp
        assert (isequal (fast.tout,ref.tout));
        assert (max (abs (fast.yout-ref.yout))<1e-9);
      end
    end
  end
end

function check_resettable_offset (octave,has_interp)
  name = 'ob_ida_reset_offset';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add_block ('simulink/Sources/Constant',[name '/U'],'Value','2');
  add_block ('simulink/Sources/From Workspace',[name '/Reset'],'SampleTime','[.5 .125]', ...
             'VariableName','[0 0; .5 1; 1 0; 1.5 1; 2 0]', ...
             'Interpolate','off','OutputAfterFinalValue','Holding final value');
  add_block ('simulink/Ports & Subsystems/Resettable Subsystem',[name '/Plant']);
  sub = [name '/Plant'];
  delete_line (sub,'In1/1','Out1/1');
  add_block ('simulink/Continuous/Integrator',[sub '/X']);
  add_line (sub,'In1/1','X/1'); add_line (sub,'X/1','Out1/1');
  add_block ('simulink/Sinks/Out1',[name '/Y']);
  add_line (name,'U/1','Plant/1'); add_line (name,'Reset/1','Plant/Reset');
  add_line (name,'Plant/1','Y/1');
  set_param (name,'Solver','ode15s','StopTime','2','MaxStep','.18', ...
             'RelTol','1e-7','AbsTol','1e-9','SaveFormat','Array');
  if ~octave
    set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on');
  end
  if ~octave || has_interp
    ref = sim (name);
    verify_reset (ref.tout(:),ref.yout(:));
  end
  if octave
    for mode = {'accelerator','rapid-accelerator'}
      fast = sim (name,'SimulationMode',mode{1});
      assert (fast.SimulationMetadata.Accelerated && strcmp (fast.result.compiled_mesh,'ode15s'));
      verify_reset (fast.tout(:),fast.yout(:));
      if has_interp
        assert (isequal (fast.tout(:),ref.tout(:)));
        assert (max (abs (fast.yout(:)-ref.yout(:)))<1e-9);
      end
    end
  end
end

function verify_reset (t,y)
  assert (all (diff(t)>0) && all (ismember (.125:.5:2,t)));
  % Rising resets occur at 0.625 and 1.625 (offset 0.125, period 0.5).
  x = 2*t;
  x(t>=.625) = 2*(t(t>=.625)-.625);
  x(t>=1.625) = 2*(t(t>=1.625)-1.625);
  assert (max (abs (y-x)) < 1e-6);
end

function finish_test (name,octave,previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
