function test_ob_ode45_conditional ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_switched_plants';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name,octave,previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[name '/' id],varargin{:});
  % Both plants start dormant. At t=1 the active state changes identity
  % without changing vector length. The two inputs differ by 1000x.
  for j = 1:2
    id = sprintf ('Plant%d',j);
    sub = [name '/' id];
    gate = sprintf ('Gate%d',j);
    u = sprintf ('U%d',j);
    y = sprintf ('Y%d',j);
    add ('Sources/Constant',u,'Value',num2str (1000^(2-j)));
    data = [(0:.5:2)' double([0 1 2 1 0]'==j)];
    add ('Sources/From Workspace',gate,'VariableName',mat2str (data), ...
         'SampleTime','.5','Interpolate','off','OutputAfterFinalValue','Holding final value');
    add ('Ports & Subsystems/Enabled Subsystem',id);
    delete_line (sub,'In1/1','Out1/1');
    add ('Continuous/Integrator',[id '/X']);
    add ('Math Operations/Sum',[id '/Error'],'Inputs','+-');
    add ('Math Operations/Gain',[id '/Rate'],'Gain','6');
    add_line (sub,'In1/1','Error/1'); add_line (sub,'X/1','Error/2');
    add_line (sub,'Error/1','Rate/1'); add_line (sub,'Rate/1','X/1');
    add_line (sub,'X/1','Out1/1');
    add ('Sinks/Out1',y);
    add_line (name,[gate '/1'],[id '/Enable']);
    add_line (name,[u '/1'],[id '/1']);
    add_line (name,[id '/1'],[y '/1']);
  end
  set_param (name,'Solver','ode45','StopTime','2','MaxStep','.3', ...
             'RelTol','1e-7','AbsTol','1e-10','SaveFormat','Array');
  if ~octave
    set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on');
  end
  ref = sim (name);
  check_response (ref);
  if octave
    for mode = {'accelerator','rapid-accelerator'}
      fast = sim (name,'SimulationMode',mode{1});
      assert (fast.SimulationMetadata.Accelerated && strcmp (fast.result.compiled_mesh,'ode45'));
      check_response (fast);
      assert (numel (fast.tout) == fast.SimulationMetadata.IntegrationSteps+1);
      assert (max (abs (fast.tout(:)-ref.tout(:))) < 1e-8);
      assert (max (abs (fast.yout(:)-ref.yout(:))) < 1e-5);
    end
  end
  disp ('Switched ode45 plants passed');
end

function finish_test (name,octave,previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end

function check_response (out)
  t = out.tout(:);
  assert (all (diff(t)>0) && all (ismember (0:.5:2,t)));
  a = min (.5,max (0,t-.5)) + max (0,t-1.5);
  b = min (.5,max (0,t-1));
  assert (max (abs (out.yout(:,1)/1000 - (1-exp(-6*a)))) < 1e-6);
  assert (max (abs (out.yout(:,2) - (1-exp(-6*b)))) < 1e-6);
end
