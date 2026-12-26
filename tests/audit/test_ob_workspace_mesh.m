function test_ob_workspace_mesh ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_workspace_mesh';
  new_system (name);
  saved = {};
  if evalin ('base','exist(''ob_mesh_input'',''var'')')
    saved = {evalin('base','ob_mesh_input')};
  end
  cleanup = onCleanup (@() finish_test (name, octave, previous, saved));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  data = [0 2; .22 -1; .37 4; .68 3; 1.21 0; 1.63 6; 2 2];
  assignin ('base','ob_mesh_input',data);
  add ('Sources/From Workspace','Input','VariableName','ob_mesh_input', ...
       'OutputAfterFinalValue','Holding final value','SampleTime','.5');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('Input/1','Area/1'); wire ('Area/1','Y/1'); wire ('Input/1','Z/1');
  set_param (name,'StopTime','2','MaxStep','.3','Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for rate = {'.5','[.5 .125]','0'}
    for interp = {'off','on'}
      set_param ([name '/Input'],'SampleTime',rate{1},'Interpolate',interp{1});
      check_trace (name,octave,data,rate{1},strcmp (interp{1},'on'));
    end
  end
  delete_line (name,'Input/1','Area/1'); delete_line (name,'Input/1','Z/1');
  delete_block ([name '/Input']);
  add ('Sources/In1','Input');
  wire ('Input/1','Area/1'); wire ('Input/1','Z/1');
  set_param (name,'LoadExternalInput','on','ExternalInput','ob_mesh_input');
  check_trace (name,octave,data,'0',true);
  disp ('Adaptive workspace traces passed');
end

function check_trace (name,octave,data,rate,linear)
  out = sim (name);
  t = out.tout(:);
  sampled = ~strcmp (rate,'0');
  method = 'previous';
  if linear, method = 'linear'; end
  if sampled
    if strcmp (rate,'.5')
      hits = 0:.5:2;
      h = .8*(1e-3)^.2*1e-3/2;
      start = cumsum (h*5.^(0:4));
      mesh = [0 start start(end)+.3 .5 .8 1 1.3 1.5 1.8 2];
    else
      hits = .125:.5:2;
      mesh = [0 .125 .425 .625 .925 1.125 1.425 1.625 1.925 2];
    end
    samples = interp1 (data(:,1),data(:,2),hits,method);
    signal = zeros (size (t)); area = signal;
    for j = 1:numel (hits)
      signal(t >= hits(j)) = samples(j);
      area = area + samples(j)*min (.5,max (0,t-hits(j)));
    end
  else
    [mesh, area] = continuous_reference (linear);
    signal = interp1 (data(:,1),data(:,2),t,method);
  end
  assert (numel (t) == numel (mesh) && max (abs (t-mesh(:))) < 1e-9);
  assert (max (abs (out.yout(:,1)-area(:))) < 1e-8);
  assert (max (abs (out.yout(:,2)-signal)) < 1e-9);
  if octave
    fast = sim (name,'SimulationMode','accelerator');
    assert (fast.SimulationMetadata.Accelerated);
    assert (strcmp (fast.result.compiled_mesh,'ode45'));
    assert (isequal (fast.tout,t) && max (abs (fast.yout(:)-out.yout(:))) < 1e-8);
    if ~sampled
      % Native integration honors the knots, independent of compatibility.
      [model,~,opts] = ob_simulink ('get_model',name);
      result = ob_run (model,[0 2],opts);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      exact = sum (diff (data(:,1)).*data(1:end-1,2));
      if linear, exact = trapz (data(:,1),data(:,2)); end
      assert (abs (result.values{end,ids(1)}-exact) < 1e-10);
    end
  end
end

function [mesh, area] = continuous_reference (linear)
  % Simulink R2026b accepted samples at the default tolerances.
  if linear
    mesh = [0 0.0001004754572604 0.0006028527435623 0.003114739175072 ...
      0.01567417133262 0.07847133212036 0.248739904883 0.3698956289048 ...
      0.4910513529265 0.7910513529265 1.091051352926 1.391051352926 ...
      1.691051352926 1.951701256223 2];
    area = [0 0.0002008820828105 0.001203227545554 0.006163331076539 ...
      0.02967325416321 0.1149580053902 0.08040645309357 0.3199626862729 ...
      0.7809088989852 1.702003773205 2.158709022952 2.434479332479 ...
      3.855200777828 4.879833005385 4.989040053211];
  else
    mesh = [0 0.0001004754572604 0.0006028527435623 0.003114739175072 ...
      0.01567417133262 0.07847133212036 0.1921483368656 0.2368105243121 ...
      0.2814727117587 0.3458800628351 0.3675769144036 0.3892737659721 ...
      0.4110124741329 0.5197060149367 0.8197060149367 1.099238540054 ...
      1.399238540054 1.533109762344 1.666980984633 1.783107751729 ...
      1.925822632367 2];
    area = [0 0.0002009509145208 0.001205705487125 0.006229478350144 ...
      0.03134834266524 0.1569426642407 0.3842966737313 0.4120384304511 ...
      0.3673762430046 0.3029688919282 0.2812720403596 0.3581715585491 ...
      0.4451263911921 0.8799005544073 1.942015193895 2.780612769248 ...
      3.266956687712 3.266956687712 3.636134322663 4.33289492524 ...
      5.189184209065 5.595393603247];
  end
end

function finish_test (name, octave, previous, saved)
  close_system (name,0);
  if isempty (saved), evalin ('base','clear ob_mesh_input');
  else, assignin ('base','ob_mesh_input',saved{1}); end
  if octave, ob_simulink ('compatibility',previous); end
end
