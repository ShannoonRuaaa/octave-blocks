function test_ob_trigger_mesh ()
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
  if evalin ('base','exist(''ob_trigger_table'',''var'')')
    saved = {evalin('base','ob_trigger_table')};
  end
  cleanup = onCleanup (@() restore_table (saved));
  assignin ('base','ob_trigger_table',[(0:.5:3)' mod((0:6)',2) [1 1 0 0 1 1 1]']);
  for combined = [false true]
    check_body (octave,combined);
  end
  disp ('Adaptive sampled trigger traces passed');
end

function restore_table (saved)
  if isempty (saved), evalin ('base','clear ob_trigger_table');
  else, assignin ('base','ob_trigger_table',saved{1}); end
end

function check_body (octave,combined)
  name = 'ob_trigger_mesh';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Sources/From Workspace','Gate','VariableName','ob_trigger_table(:,[1 2])', ...
       'SampleTime','.5','Interpolate','off','OutputAfterFinalValue','Holding final value');
  if combined
    add ('Ports & Subsystems/Enabled and Triggered Subsystem','Body');
    add ('Sources/Constant','Active','Value','1');
    wire ('Active/1','Body/Enable');
  else
    add ('Ports & Subsystems/Triggered Subsystem','Body');
  end
  wire ('Gate/1','Body/Trigger'); wire ('Time/1','Body/1');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('Body/1','Y/1'); wire ('Body/1','Area/1'); wire ('Area/1','Z/1');
  set_param (name,'StopTime','3','MaxStep','.2','Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  sub = [name '/Body'];
  for delayed = [false true]
    if delayed
      delete_line (sub,'In1/1','Out1/1');
      add ('Discrete/Unit Delay','Body/Memory','SampleTime','-1');
      add_line (sub,'In1/1','Memory/1'); add_line (sub,'Memory/1','Out1/1');
    end
    for offset = [0 .125]
      set_param ([name '/Gate'],'SampleTime',mat2str ([.5 offset]));
      for edge = {'rising','falling','either'}
        set_param ([sub '/Trigger'],'TriggerType',edge{1});
        out = sim (name);
        t = out.tout(:);
        ticks = offset:.5:3;
        mesh = unique ([0 ticks ticks+.2 ticks+.4 3]);
        mesh = mesh(mesh <= 3);
        assert (numel (t) == numel (mesh) && max (abs (t-mesh(:))) < 1e-10);
        switch edge{1}
          case 'rising', hits = ticks(2:2:end);
          case 'falling', hits = ticks(3:2:end);
          case 'either', hits = ticks(2:end);
        end
        % Only accepted edges advance memory. The plant integrates the
        % previous held value up to each event, then sees the new sample.
        held = zeros (size (t));
        for j = 1+delayed:numel (hits)
          held(t >= hits(j)) = hits(j-delayed);
        end
        area = [0; cumsum(diff(t).*held(1:end-1))];
        assert (max (abs (out.yout(:,1)-held)) < 1e-10);
        assert (max (abs (out.yout(:,2)-area)) < 1e-10);
        if octave
          fast = sim (name,'SimulationMode','accelerator');
          assert (fast.SimulationMetadata.Accelerated);
          assert (isequal (fast.tout,t) && max (abs (fast.yout(:)-out.yout(:))) < 1e-9);
        end
      end
    end
  end
  if combined
    % Keep the inherited delay, either-edge trigger and 125 ms offset.
    % The faster enable suppresses two edges without advancing memory.
    delete_line (name,'Active/1','Body/Enable');
    delete_block ([name '/Active']);
    add ('Sources/From Workspace','EnableSignal','VariableName','ob_trigger_table(:,[1 3])', ...
         'SampleTime','.25','Interpolate','off','OutputAfterFinalValue','Holding final value');
    wire ('EnableSignal/1','Body/Enable');
    out = sim (name);
    t = out.tout(:);
    mesh = sort ([0:.25:3 .125:.5:3 .45:.5:3]);
    assert (numel (t) == numel (mesh) && max (abs (t-mesh(:))) < 1e-10);
    held = .625*(t >= 2.125) + 1.5*(t >= 2.625);
    area = [0; cumsum(diff(t).*held(1:end-1))];
    assert (max (abs (out.yout(:,1)-held)) < 1e-10);
    assert (max (abs (out.yout(:,2)-area)) < 1e-10);
    if octave
      fast = sim (name,'SimulationMode','accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (isequal (fast.tout,t) && max (abs (fast.yout(:)-out.yout(:))) < 1e-9);
    end
  end
end
