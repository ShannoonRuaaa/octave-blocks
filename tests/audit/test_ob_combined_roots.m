function test_ob_combined_roots ()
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
  if evalin ('base','exist(''ob_pair_data'',''var'')')
    saved = {evalin('base','ob_pair_data')};
  end
  cleanup = onCleanup (@() restore_table (saved));
  data = [(0:.5:3)' [-1 1 -1 1 -1 1 -1]' [1 1 -1 -1 1 1 1]' [1 1 -3 -5 -1 3 3]'];
  assignin ('base','ob_pair_data',data);
  check_pair (octave,false);
  check_pair (octave,true);
  disp ('Combined control crossings passed (23 traces)');
end

function restore_table (saved)
  if isempty (saved), evalin ('base','clear ob_pair_data');
  else, assignin ('base','ob_pair_data',saved{1}); end
end

function check_pair (octave,memory)
  name = 'ob_pair_roots';
  new_system (name);
  cleanup = onCleanup (@() close_system (name,0));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Sources/From Workspace','Gate','VariableName','ob_pair_data(:,[1 2])', ...
       'SampleTime','0','Interpolate','on','OutputAfterFinalValue','Holding final value');
  add ('Sources/From Workspace','Active','VariableName','ob_pair_data(:,[1 3])', ...
       'SampleTime','0','Interpolate','on','OutputAfterFinalValue','Holding final value');
  add ('Ports & Subsystems/Enabled and Triggered Subsystem','Body');
  wire ('Active/1','Body/Enable');
  wire ('Gate/1','Body/Trigger'); wire ('Time/1','Body/1');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('Body/1','Y/1'); wire ('Body/1','Area/1'); wire ('Area/1','Z/1');
  set_param (name,'StopTime','3','MaxStep','.17','Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  if memory
    set_param ([name '/Active'],'VariableName','ob_pair_data(:,[1 4])');
    check_memory (name,octave);
    return;
  end
  % R2026b suppresses a trigger arriving at an exactly zero Enable.
  % A shared state crossing into positive values qualifies the edge.
  rising = {[.25 2.25],[],[1.25 2.25],.875,.875};
  falling = {2.75,[],[1.75 2.75],[],[]};
  for variant = 1:5
    if variant == 2
      delete_line (name,'Active/1','Body/Enable'); delete_block ([name '/Active']);
      wire ('Gate/1','Body/Enable');
    elseif variant == 3
      delete_line (name,'Gate/1','Body/Enable');
      add ('Continuous/Integrator','X','InitialCondition','-.875');
      add ('Sources/Constant','Speed','Value','1'); wire ('Speed/1','X/1');
      wire ('X/1','Body/Enable');
    elseif variant == 4
      delete_line (name,'Gate/1','Body/Trigger'); delete_block ([name '/Gate']);
      wire ('X/1','Body/Trigger');
    elseif variant == 5
      delete_line (name,'X/1','Body/Enable');
      add ('Sources/Constant','Bias','Value','.25');
      add ('Math Operations/Sum','Early','Inputs','++');
      wire ('X/1','Early/1'); wire ('Bias/1','Early/2'); wire ('Early/1','Body/Enable');
    end
    for edge = {'rising','falling','either'}
      set_param ([name '/Body/Trigger'],'TriggerType',edge{1});
      switch edge{1}
        case 'rising', hits = rising{variant};
        case 'falling', hits = falling{variant};
        case 'either', hits = sort ([rising{variant} falling{variant}]);
      end
      check_trace (name,octave,[0 hits],[0 hits]);
    end
  end
end

function check_memory (name,octave)
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  sub = [name '/Body'];
  set_param ([sub '/Trigger'],'TriggerType','either');
  delete_line (sub,'In1/1','Out1/1');
  add ('Discrete/Unit Delay','Body/Memory','SampleTime','-1','InitialCondition','-3');
  add_line (sub,'In1/1','Memory/1'); add_line (sub,'Memory/1','Out1/1');
  for sample = {'0','.5'}
    set_param ([name '/Gate'],'SampleTime',sample{1});
    for states = {'held','reset'}
      set_param ([sub '/Enable'],'StatesWhenEnabling',states{1});
      for outputs = {'held','reset'}
        set_param ([sub '/Out1'],'InitialOutput','-9','OutputWhenDisabled',outputs{1});
        % A continuous trigger sees the disable at .625 s. A sampled
        % trigger checks Enable on its own clock, first at 1 s.
        if strcmp (sample{1},'0')
          hits = [0 .25 .625 2.25 2.75];
        else
          hits = [0 .5 1 2.5 3];
        end
        levels = [-9 -3 -3 hits(2) hits(4)];
        if strcmp (outputs{1},'reset'), levels(3) = -9; end
        if strcmp (states{1},'reset'), levels(4) = -3; end
        check_trace (name,octave,hits,levels);
      end
    end
  end
end

function check_trace (name,octave,hits,levels)
  out = sim (name);
  t = out.tout(:); y = out.yout(:,1);
  changed = [true abs(diff(levels)) > 1e-9];
  idx = [1; find(abs(diff(y)) > 1e-9)+1];
  assert (numel (idx) == sum (changed));
  assert (max (abs (t(idx)-hits(changed)')) < 1e-9);
  assert (max (abs (y(idx)-levels(changed)')) < 1e-9);
  area = zeros (size (t)); stops = [hits 3];
  for j = 1:numel (hits)
    area = area + levels(j)*max (0,min (t,stops(j+1))-hits(j));
  end
  assert (max (abs (out.yout(:,2)-area)) < 1e-8);
  if octave
    fast = sim (name,'SimulationMode','accelerator');
    assert (~fast.SimulationMetadata.Accelerated);
    assert (isequal (fast.tout,t) && isequal (fast.yout,out.yout));
  end
end
