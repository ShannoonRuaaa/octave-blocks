function test_ob_unit_feedback ()
  % Feedback that a state inside a subsystem breaks: the subsystem reads
  % u = t - y/2, where y is its own first output. Expected values are
  % stepped by hand, not taken from a product.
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
  % Subsystem, body, states, clock of the unit or its control, clock of the state.
  cases = {'atomic', 'delay', 'held', [.25 0], []
           'atomic', 'delay', 'held', [.5 .25], []
           'enabled', 'delay', 'held', [], []
           'enabled', 'delay', 'reset', [], []
           'enabled', 'delay', 'held', [], [.25 0]
           'enabled', 'delay', 'reset', [], [.5 0]
           'action', 'delay', 'held', [], []
           'action', 'delay', 'reset', [.25 0], []
           'enabled', 'integrator', 'held', [], []
           'enabled', 'integrator', 'reset', [], []};
  for k = 1:size (cases, 1)
    name = build (cases{k,:}, octave);
    cleanup = onCleanup (@() close_system (name, 0));
    [expected, used] = expected_output (cases{k,2:5});
    check (name, expected, used, octave, mod (k, 3) == 1);
    clear cleanup;
  end
  check_variable_step ();
  check_rejections (octave);
  if octave, check_renamed (); end
  disp ('Feedback through subsystem states passed');
end

function name = build (kind, body, states, clock, state_clock, octave)
  name = 'ob_unit_feedback';
  new_system (name);
  library = struct ('atomic', 'Atomic Subsystem', 'enabled', 'Enabled Subsystem', ...
                    'action', 'If Action Subsystem', 'triggered', 'Triggered Subsystem');
  unit = [name '/Unit'];
  add_block (['simulink/Ports & Subsystems/' library.(kind)], unit);
  add_block ('simulink/Sources/Clock', [name '/Time']);
  add_block ('simulink/Sources/Sine Wave', [name '/Wave'], 'Frequency', '4');
  add_block ('simulink/Math Operations/Add', [name '/Error']);
  add_block ('simulink/Math Operations/Gain', [name '/Half'], 'Gain', '-.5');
  delete_line (unit, 'In1/1', 'Out1/1');
  switch body
    case 'delay'
      add_block ('simulink/Discrete/Unit Delay', [unit '/F'], 'InitialCondition', '3', 'SampleTime', '-1');
      if ~isempty (state_clock), set_param ([unit '/F'], 'SampleTime', mat2str (state_clock)); end
    case 'integrator'
      add_block ('simulink/Continuous/Integrator', [unit '/F'], 'InitialCondition', '3');
    otherwise
      add_block ('simulink/Math Operations/Gain', [unit '/F'], 'Gain', '2');
  end
  add_line (unit, 'In1/1', 'F/1');
  add_line (unit, 'F/1', 'Out1/1');
  % A direct path from another input to another output.
  add_block ('simulink/Sources/In1', [unit '/In2']);
  add_block ('simulink/Sinks/Out1', [unit '/Out2']);
  add_block ('simulink/Math Operations/Gain', [unit '/Triple'], 'Gain', '3');
  add_line (unit, 'In2/1', 'Triple/1');
  add_line (unit, 'Triple/1', 'Out2/1');
  add_line (name, 'Time/1', 'Error/1');
  add_line (name, 'Half/1', 'Error/2');
  add_line (name, 'Error/1', 'Unit/1');
  add_line (name, 'Time/1', 'Unit/2');
  add_line (name, 'Unit/1', 'Half/1');
  for k = 1:2
    add_block ('simulink/Sinks/Out1', sprintf ('%s/Y%d', name, k));
    add_line (name, sprintf ('Unit/%d', k), sprintf ('Y%d/1', k));
  end
  source = 'Wave/1';
  if ~strcmp (kind, 'atomic') && ~isempty (clock)
    add_block ('simulink/Discrete/Zero-Order Hold', [name '/Sample'], 'SampleTime', mat2str (clock));
    add_line (name, source, 'Sample/1');
    source = 'Sample/1';
  end
  switch kind
    case 'atomic'
      set_param (unit, 'SystemSampleTime', mat2str (clock));
    case 'enabled'
      set_param ([unit '/Enable'], 'StatesWhenEnabling', states);
      add_line (name, source, 'Unit/Enable');
    case 'triggered'
      add_line (name, source, 'Unit/Trigger');
    otherwise
      set_param ([unit '/Action Port'], 'InitializeStates', states);
      add_block ('simulink/Ports & Subsystems/If', [name '/Choice'], 'ShowElse', 'off');
      add_line (name, source, 'Choice/1');
      add_line (name, 'Choice/1', 'Unit/Ifaction');
  end
  set_param (name, 'StopTime', '3', 'Solver', 'ode4', 'FixedStep', '.125', 'SaveFormat', 'Array');
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
end

function [y, used] = expected_output (body, states, clock, state_clock)
  h = .125;
  t = (0:24).' * h;
  atomic = isequal (clock, [.25 0]) && strcmp (states, 'held') || isequal (clock, [.5 .25]);
  if isempty (clock), clock = [h 0]; end
  if isempty (state_clock), state_clock = clock; end
  state = 3; shown = 0; value = [0 0]; before = false;
  y = zeros (numel (t), 2);
  used = true (numel (t), 2);
  for n = 1:numel (t)
    if hit (t(n), clock)
      active = atomic || sin (4 * t(n)) > 0;
      if active
        if ~before && strcmp (states, 'reset'), state = 3; end
        if strcmp (body, 'integrator')
          shown = state;
          f = @(s, x) s - x / 2;
          k1 = f (t(n), state);
          k2 = f (t(n) + h/2, state + h/2 * k1);
          k3 = f (t(n) + h/2, state + h/2 * k2);
          k4 = f (t(n) + h, state + h * k3);
          state = state + h/6 * (k1 + 2*k2 + 2*k3 + k4);
        elseif hit (t(n), state_clock)
          shown = state;
          state = t(n) - shown / 2;
        end
        value = [shown, 3 * t(n)];
      end
      before = active;
    end
    y(n,:) = value;
    % A subsystem that stops holds the value of its last evaluation, which
    % depends on the solver stages. Outputs that follow time then differ.
    used(n,:) = before | [strcmp(body, 'delay'), false];
  end
end

function yes = hit (t, clock)
  phase = (t - clock(2)) / clock(1);
  yes = phase >= 0 && phase == round (phase);
end

function check (name, expected, used, octave, reload)
  out = sim (name);
  assert (isequal (size (out.yout), size (expected)));
  compare (out.yout, expected, used);
  if ~octave, return; end
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  model = ob_simulink ('get_model', name);
  saved = ob_load_model (file);
  runs = {@ob_run, model; @ob_run, saved; @ob_accelerate, saved};
  % Compiling every case would take minutes.
  for k = 1:2 + reload
    id = find (strcmp ({runs{k,2}.blocks.type}, 'Outport'));
    r = runs{k,1} (runs{k,2}, (0:24)/8);
    compare (reshape ([r.values{:,id}], [], 2), expected, used);
  end
  if ~reload, return; end
  % A loaded diagram has only the original blocks and lines.
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup = onCleanup (@() close_system (copy, 0));
  a = find_system (name);
  b = find_system (copy);
  assert (isequal (sort (strrep (a, name, '')), sort (strrep (b, copy, ''))));
  a = ob_simulink ('get_model', copy);
  assert (isequal (sortrows (a.edges), sortrows (model.edges)));
  out = sim (copy, 'SaveFormat', 'Array');
  compare (out.yout, expected, used);
end

function compare (actual, expected, used)
  difference = abs (actual(used) - expected(used));
  assert (max (difference(:)) < 1e-12);
end

function check_variable_step ()
  % The helpers of a split loop must switch at the same located instants as
  % the subsystem itself.
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  name = build ('enabled', 'delay', 'held', [], [.25 0], octave);
  cleanup = onCleanup (@() close_system (name, 0));
  set_param (name, 'Solver', 'ode45', 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', '0:.125:3');
  out = sim (name);
  [expected, used] = expected_output ('delay', 'held', [], [.25 0]);
  compare (out.yout, expected, used);
  % The other output stops at the zero crossings of the enable signal.
  t = (0:24).'/8;
  for k = 1:2
    stopped = t > (2*k-1)*pi/4 & t < 2*k*pi/4;
    assert (max (abs (out.yout(stopped,2) - 3*(2*k-1)*pi/4)) < 1e-9);
  end
end

function check_rejections (octave)
  % A direct path is an algebraic loop. Simulink solves the first one.
  kinds = {'atomic', 'triggered'};
  bodies = {'gain', 'delay'};
  for k = 1:2
    if ~octave && k == 1, continue; end
    name = build (kinds{k}, bodies{k}, 'held', [.25 0], [], octave);
    cleanup = onCleanup (@() close_system (name, 0));
    message = '';
    try
      sim (name);
    catch err
      message = err.message;
    end
    assert (~isempty (message));
    if octave, assert (any (strfind (message, 'algebraic loop'))); end
    clear cleanup;
  end
end

function check_renamed ()
  % The editor can rename the subsystem of a saved model and add blocks.
  name = build ('atomic', 'delay', 'held', [.25 0], [], true);
  cleanup = onCleanup (@() close_system (name, 0));
  expected = sim (name);
  model = ob_simulink ('get_model', name);
  lines = size (model.edges, 1);
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  [model, config, options] = ob_load_model (file);
  model.blocks(strcmp ({model.blocks.name}, 'Unit')).name = 'Plant';
  last = numel (model.blocks) + 1;
  model.blocks(last) = model.blocks(1);
  model.blocks(last).type = 'Constant';
  model.blocks(last).value = 2;
  model.blocks(last).name = 'Added';
  model.blocks(last).simulink = [];
  model.sample_times(last,:) = 0;
  ob_save_model (file, model, config, options);
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup_copy = onCleanup (@() close_system (copy, 0));
  assert (numel (find_system (copy)) == numel (find_system (name)) + 1);
  out = sim (copy, 'SaveFormat', 'Array');
  assert (isequal (out.yout, expected.yout));
  model = ob_simulink ('get_model', copy);
  assert (size (model.edges, 1) == lines);
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
