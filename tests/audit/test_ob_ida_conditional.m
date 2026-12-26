function test_ob_ida_conditional ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    restore = onCleanup (@() ob_simulink ('compatibility',previous));
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  saved = {};
  if evalin ('base','exist(''ob_gate_data'',''var'')')
    saved = {evalin('base','ob_gate_data')};
  end
  data_cleanup = onCleanup (@() restore_data (saved));
  for resettable = [false true]
    check_body (octave,resettable);
  end
  disp ('IDA enabled and resettable traces passed');
end

function check_body (octave,resettable)
  name = 'ob_ida_gate_mesh';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Constant','U','Value','2');
  add ('Sources/From Workspace','Control','SampleTime','.5','Interpolate','off', ...
       'VariableName','ob_gate_data','OutputAfterFinalValue','Holding final value');
  if resettable
    add ('Ports & Subsystems/Resettable Subsystem','Body');
    wire ('Control/1','Body/Reset');
  else
    add ('Ports & Subsystems/Enabled Subsystem','Body');
    wire ('Control/1','Body/Enable');
  end
  sub = [name '/Body'];
  delete_line (sub,'In1/1','Out1/1');
  add ('Continuous/Integrator','Body/X');
  add_line (sub,'In1/1','X/1'); add_line (sub,'X/1','Out1/1');
  wire ('U/1','Body/1');
  add ('Sinks/Out1','Y'); wire ('Body/1','Y/1');
  set_param (name,'StopTime','2','MaxStep','.2','RelTol','1e-7','AbsTol','1e-9','Solver','ode15s','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for outer = [false true]
    if outer
      add ('Continuous/Integrator','Area');
      add ('Sinks/Out1','Z'); wire ('Body/1','Area/1'); wire ('Area/1','Z/1');
    end
    for initial = [0 1]
      data = [(0:.5:2)' mod((0:4)'+initial,2)];
      assignin ('base','ob_gate_data',data);
      out = sim (name);
      t = out.tout(:);
      assert (t(1)==0 && t(end)==2 && all (diff (t)>0) && max (diff (t)) <= .2+1e-12);
      assert (all (ismember (0:.5:2,t)));
      x = 0; area = 0;
      for j = 1:numel (t)
        if j > 1
          dt = t(j)-t(j-1);
          on = resettable || mod (floor (2*t(j-1))+initial,2);
          area = area + dt*(x+on*dt);
          x = x + 2*on*dt;
          if resettable && mod (t(j)-.5*(1-initial),1) == 0
            x = 0;
          end
        end
        assert (abs (out.yout(j,1)-x) < 1e-5);
        if outer, assert (abs (out.yout(j,2)-area) < 1e-5); end
      end
      if octave
        fast = sim (name,'SimulationMode','accelerator');
        assert (fast.SimulationMetadata.Accelerated);
        assert (isequal (fast.tout,t) && max (abs (fast.yout(:)-out.yout(:))) < 1e-9);
      end
    end
  end
  if ~resettable
    % A child clock still schedules major steps while the body is off.
    delete_line (sub,'In1/1','X/1');
    add ('Discrete/Zero-Order Hold','Body/Hold','SampleTime','.25');
    add_line (sub,'In1/1','Hold/1'); add_line (sub,'Hold/1','X/1');
    assignin ('base','ob_gate_data',[(0:.5:2)' mod((0:4)',2)]);
    out = sim (name);
    t = out.tout(:);
    assert (all (ismember (0:.25:2,t)));
    if octave
      fast = sim (name,'SimulationMode','accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (isequal (fast.tout,t) && max (abs (fast.yout(:)-out.yout(:))) < 1e-9);
    end
    active = min (.5,max (0,t-.5)) + max (0,t-1.5);
    assert (max (abs (out.yout(:,1)-2*active)) < 1e-5);
    assert (max (abs (out.yout(:,2)-cumtrapz (t,2*active))) < 1e-5);
    if octave
      set_param ([sub '/Hold'],'SampleTime','[.25 .0625]');
      normal = sim (name);
      fallback = sim (name,'SimulationMode','accelerator');
      assert (~fallback.SimulationMetadata.Accelerated);
      assert (isequal (normal.tout,fallback.tout) && isequal (normal.yout,fallback.yout));
    end
  end
end

function restore_data (saved)
  if isempty (saved), evalin ('base','clear ob_gate_data');
  else, assignin ('base','ob_gate_data',saved{1}); end
end
