function test_ob_atomic_subsystems ()
  % An atomic subsystem with SystemSampleTime runs as one unit at that
  % clock. Expected values are stepped by hand, not taken from a product.
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
  end
  restore = onCleanup (@() finish_test (octave, previous));
  % Unit clock, data clock and body.
  cases = {[], [], 'gain'
           [.5 0], [], 'gain'
           [.5 .25], [], 'gain'
           [.5 0], [.25 0], 'gain'
           [.5 0], [], 'delay'
           [.5 .25], [], 'delay'};
  t = (0:16).'/8;
  for k = 1:size (cases, 1)
    name = build (cases{k,:}, octave);
    cleanup = onCleanup (@() close_system (name, 0));
    check (name, expected_output (cases{k,:}, t), octave, mod (k, 3) == 0);
    clear cleanup;
  end
  check_rejections (octave);
  check_copy (octave);
  if octave
    check_edited_file ();
    check_native ();
  end
  disp ('Atomic subsystems passed');
end

function name = build (clock, data_clock, body, octave)
  name = 'ob_atomic';
  new_system (name);
  add_block ('simulink/Sources/Clock', [name '/Time']);
  source = 'Time/1';
  if ~isempty (data_clock)
    add_block ('simulink/Discrete/Zero-Order Hold', [name '/Sample'], 'SampleTime', mat2str (data_clock));
    add_line (name, source, 'Sample/1');
    source = 'Sample/1';
  end
  unit = [name '/Unit'];
  if isempty (clock)
    add_block ('simulink/Ports & Subsystems/Subsystem', unit);
    assert (strcmp (get_param (unit, 'TreatAsAtomicUnit'), 'off'));
    set_param (unit, 'TreatAsAtomicUnit', 'on');
  else
    add_block ('simulink/Ports & Subsystems/Atomic Subsystem', unit, 'SystemSampleTime', mat2str (clock));
  end
  assert (strcmp (get_param (unit, 'TreatAsAtomicUnit'), 'on'));
  delete_line (unit, 'In1/1', 'Out1/1');
  if strcmp (body, 'gain')
    add_block ('simulink/Math Operations/Gain', [unit '/F'], 'Gain', '[2; 3]');
  else
    add_block ('simulink/Discrete/Unit Delay', [unit '/F'], 'InitialCondition', '7', 'SampleTime', '-1');
  end
  add_line (unit, 'In1/1', 'F/1');
  add_line (unit, 'F/1', 'Out1/1');
  add_line (name, source, 'Unit/1');
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'Unit/1', 'Y/1');
  set_param (name, 'StopTime', '2', 'Solver', 'ode4', 'FixedStep', '.125', 'SaveFormat', 'Array');
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
end

function y = expected_output (clock, data_clock, body, t)
  if isempty (clock), clock = [.125 0]; end
  if isempty (data_clock), data_clock = [.125 0]; end
  gain = strcmp (body, 'gain');
  state = 7;
  if gain, value = [0 0]; else, value = 0; end
  y = zeros (numel (t), numel (value));
  for n = 1:numel (t)
    phase = (t(n) - clock(2)) / clock(1);
    if phase >= 0 && phase == round (phase)
      u = data_clock(1) * floor (t(n) / data_clock(1));
      if gain
        value = [2 3] * u;
      else
        value = state;
        state = u;
      end
    end
    y(n,:) = value;
  end
end

function check (name, expected, octave, reload)
  out = sim (name);
  assert (isequal (size (out.yout), size (expected)));
  assert (max (abs (out.yout(:) - expected(:))) < 1e-12);
  if ~octave, return; end
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  saved = ob_load_model (file);
  runs = {@ob_run, ob_simulink('get_model', name); @ob_run, saved; @ob_accelerate, saved};
  t = (0:16)/8;
  for k = 1:3
    id = find (strcmp ({runs{k,2}.blocks.type}, 'Outport'));
    r = runs{k,1} (runs{k,2}, t);
    actual = [r.values{:,id}].';
    assert (max (abs (actual(:) - expected(:))) < 1e-12);
  end
  if ~reload, return; end
  % A loaded diagram has the original blocks, ports and settings.
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup = onCleanup (@() close_system (copy, 0));
  assert (numel (find_system (copy)) == numel (find_system (name)));
  for parameter = {'Ports', 'TreatAsAtomicUnit', 'SystemSampleTime', 'CompiledSampleTime'}
    assert (isequal (get_param ([copy '/Unit'], parameter{1}), get_param ([name '/Unit'], parameter{1})));
  end
  out = sim (copy, 'SaveFormat', 'Array');
  assert (max (abs (out.yout(:) - expected(:))) < 1e-12);
end

function check_rejections (octave)
  % A block in the unit cannot have another clock, or continuous states.
  for k = 1:2
    name = build ([.5 0], [], 'delay', octave);
    cleanup = onCleanup (@() close_system (name, 0));
    if k == 1
      set_param ([name '/Unit/F'], 'SampleTime', '.25');
    else
      delete_line ([name '/Unit'], 'In1/1', 'F/1');
      delete_line ([name '/Unit'], 'F/1', 'Out1/1');
      delete_block ([name '/Unit/F']);
      add_block ('simulink/Continuous/Integrator', [name '/Unit/F']);
      add_line ([name '/Unit'], 'In1/1', 'F/1');
      add_line ([name '/Unit'], 'F/1', 'Out1/1');
    end
    identifier = '';
    try
      sim (name);
    catch err
      identifier = err.identifier;
    end
    assert (~isempty (identifier));
    if octave, assert (strcmp (identifier, 'ob_simulink:ActionSampleTime')); end
    clear cleanup;
  end
end

function check_copy (octave)
  % A copied subsystem keeps its contents and settings.
  name = build ([.5 .25], [], 'delay', octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ([name '/Unit'], [name '/Copy']);
  add_line (name, 'Time/1', 'Copy/1');
  add_block ('simulink/Sinks/Out1', [name '/Z']);
  add_line (name, 'Copy/1', 'Z/1');
  set_param ([name '/Unit/F'], 'InitialCondition', '9');
  assert (strcmp (get_param ([name '/Copy'], 'SystemSampleTime'), get_param ([name '/Unit'], 'SystemSampleTime')));
  out = sim (name);
  assert (isequal (out.yout([1 3 7],:), [0 0; 9 7; .25 .25]));
  rejected = false;
  try
    set_param ([name '/Unit'], 'TreatAsAtomicUnit', 'maybe');
  catch
    rejected = true;
  end
  assert (rejected);
end

function check_edited_file ()
  % Blocks that exist only to run the model are removed on loading, even
  % when the editor has added blocks after them. Similar names are kept.
  name = build ([.5 0], [], 'gain', true);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Constant', [name '/On']);
  add_block ('simulink/Ports & Subsystems/Enabled Subsystem', [name '/Body']);
  add_block ('simulink/Math Operations/Gain', [name '/Body/Solver stages']);
  add_block ('simulink/Continuous/Integrator', [name '/Total']);
  add_block ('simulink/Sources/Constant', [name '/Atomic subsystem control']);
  add_line ([name '/Body'], 'In1/1', 'Solver stages/1');
  add_line (name, 'Time/1', 'Body/1');
  add_line (name, 'On/1', 'Body/Enable');
  add_line (name, 'Body/1', 'Total/1');
  expected = sim (name);
  blocks = numel (find_system (name));
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  [model, config, options] = ob_load_model (file);
  id = find (strcmp ({model.blocks.name}, 'Body'));
  body = model.blocks(id).value;
  assert (numel (model.blocks) == 8 && numel (body.blocks) == 5);
  model.blocks(id).value = append_gain (body);
  ob_save_model (file, append_gain (model), config, options);
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup_copy = onCleanup (@() close_system (copy, 0));
  assert (numel (find_system (copy)) == blocks + 2);
  assert (isequal (get_param ([copy '/Unit'], 'Ports'), [1 1 0 0 0 0 0 0 0 0]));
  out = sim (copy, 'SaveFormat', 'Array');
  assert (isequal (out.yout, expected.yout));
end

function model = append_gain (model)
  last = numel (model.blocks) + 1;
  model.blocks(last) = model.blocks(1);
  model.blocks(last).type = 'Gain';
  model.blocks(last).value = 2;
  model.blocks(last).name = 'Added';
  model.blocks(last).simulink = [];
  model.edges = [ob_edges(model); 1 1 last 1];
  if isfield (model, 'sample_times') && ~isempty (model.sample_times), model.sample_times(last,:) = 0; end
end

function check_native ()
  % Native mode has no periodic atomic subsystems. It says so instead of
  % ignoring the clock. It does copy the clock of an enabled subsystem.
  name = build ([.5 0], [], 'gain', true);
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  for value = {'-3', '[1 2]', 'Inf', 'undefined_name'}
    identifier = '';
    try
      set_param ([name '/Unit'], 'SystemSampleTime', value{1});
    catch err
      identifier = err.identifier;
    end
    assert (strcmp (identifier, 'ob_simulink:InvalidParameter'));
  end
  assert (strcmp (get_param ([name '/Unit'], 'SystemSampleTime'), '[0.5 0]'));
  close_system (name, 0);
  ob_simulink ('compatibility', 'native');
  restore = onCleanup (@() ob_simulink ('compatibility', 'R2026b'));
  load_system (file);
  [~, copy] = fileparts (file);
  identifier = '';
  try
    sim (copy);
  catch err
    identifier = err.identifier;
  end
  close_system (copy, 0);
  assert (strcmp (identifier, 'ob_simulink:UnsupportedFeature'));
  name = 'ob_native_copy';
  new_system (name);
  add_block ('simulink/Sources/Clock', [name '/T']);
  add_block ('simulink/Sources/Constant', [name '/K']);
  add_block ('simulink/Ports & Subsystems/Enabled Subsystem', [name '/E']);
  file = [tempname() '.mat'];
  remove_copy = onCleanup (@() delete (file));
  save_system (name, file);
  close_system (name, 0);
  [model, config, options] = ob_load_model (file);
  model.sample_times = [0 0; 0 0; .5 0];
  ob_save_model (file, model, config, options);
  load_system (file);
  [~, name] = fileparts (file);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ([name '/E'], [name '/F']);
  for block = {'E', 'F'}
    add_line (name, 'T/1', [block{1} '/1']);
    add_line (name, 'K/1', [block{1} '/Enable']);
    add_block ('simulink/Sinks/Out1', [name '/Y' block{1}]);
    add_line (name, [block{1} '/1'], ['Y' block{1} '/1']);
  end
  set_param (name, 'StopTime', '1', 'Solver', 'ode4', 'FixedStep', '.25');
  out = sim (name);
  assert (isequal (out.yout, [0 0 .5 .5 1; 0 0 .5 .5 1].'));
  clear cleanup;
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
