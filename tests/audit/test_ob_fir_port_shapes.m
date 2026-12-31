function test_ob_fir_port_shapes ()
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_fir_ports';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Constant','U','Value','4');
  add ('Sources/Constant','B','Value','[1 2 3]');
  if ~octave
    set_param ([name '/U'],'SampleTime','.5');
    set_param ([name '/B'],'SampleTime','.5');
  end
  add ('Discrete/Discrete FIR Filter','F','CoefSource','Input port','InitialStates','[5 7]');
  add ('Sinks/Out1','Y');
  wire ('U/1','F/1');
  wire ('B/1','F/2');
  wire ('F/1','Y/1');
  set_param (name,'StopTime','1','Solver','ode4','FixedStep','.5','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for weights = {'[1 2 3]','[1;2;3]'}
    set_param ([name '/B'],'Value',weights{1});
    check (name, octave, [35;27;24]);
  end
  set_param ([name '/U'],'Value','[4 1]');
  set_param ([name '/F'],'InitialStates','[5 6;7 8]');
  check (name, octave, [35 37;27 21;24 6]);
  set_param ([name '/B'],'Value','[1 2 3 4]');
  set_param ([name '/F'],'InitialStates','0');
  check (name, octave, [4 1;12 3;24 6]);
  set_param ([name '/B'],'Value','[1 2;3 4]');
  rejected = false;
  try
    sim (name);
  catch err
    if octave, assert (strcmp (err.identifier,'ob_simulink:InvalidParameter')); end
    rejected = true;
  end
  assert (rejected);
  set_param ([name '/B'],'Value','[1 2 3]');
  set_param ([name '/U'],'Value','[1 4;2 5;3 6]');
  set_param ([name '/F'],'InputProcessing','Columns as channels (frame based)');
  set_param (name,'SaveFormat','StructureWithTime');
  expected = cat (3,[1 4;4 13;10 28],[13 31;13 31;10 28],[13 31;13 31;10 28]);
  out = sim (name);
  assert (isequal (out.yout.signals.values, expected));
  if octave, compiled (name,expected); end
  delete_line (name,'B/1','F/2');
  set_param ([name '/F'],'CoefSource','Dialog parameters','Coefficients','[1 2 3]');
  out = sim (name);
  assert (isequal (out.yout.signals.values, expected));
  if octave, compiled (name,expected); end
  if octave
    file = [tempname() '.mat'];
    remove = onCleanup (@() delete (file));
    save_system (name,file);
    snapshot = ob_load_model (file);
    id = find (strcmp ({snapshot.blocks.type},'Outport'));
    r = ob_run (snapshot,0:.5:1);
    assert (isequal (cat (3,r.values{:,id}),expected));
  end
  disp ('FIR port inference passed');
end

function check (name, octave, expected)
  out = sim (name);
  assert (isequal (out.yout, expected));
  if octave, compiled (name,permute (expected,[3 2 1])); end
end

function compiled (name, expected)
  model = ob_simulink ('get_model', name);
  id = find (strcmp ({model.blocks.type},'Outport'));
  r = ob_accelerate (model,0:.5:1);
  assert (isequal (cat (3,r.values{:,id}),expected));
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
