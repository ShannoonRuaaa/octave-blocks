function test_ob_merge ()
  % A Merge block outputs the action subsystem that ran last. Expected
  % values are stepped by hand from that rule, not taken from either product.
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
  % Clock, else branch, gains per branch, Merge InitialOutput, Integrator
  % after the Merge.
  cases = {[], true, [1 2 3], '[]', false
           [.25 0], true, [1 2 3], '[]', false
           [.5 .25], true, [1 2 3; 4 5 6], '[]', false
           [], false, [1 2], '42', false
           [.25 0], false, [1 2; 10 20], '42', false
           [.5 .25], false, [1 2], '42', false
           [], true, [1 2 3], '[]', true
           [], false, [1 2], '3', true};
  t = (0:24).'/8;
  for k = 1:size (cases, 1)
    name = build (cases{k,:}, octave);
    cleanup = onCleanup (@() close_system (name, 0));
    check (name, expected_output (cases{k,:}, t), octave, mod (k, 3) == 0);
    clear cleanup;
  end
  check_controls (octave);
  check_rejections (octave);
  check_stages (octave);
  check_crossings (octave);
  check_start (octave);
  check_triggered_parent (octave);
  if octave, check_unresolved (); end
  disp ('Merge passed');
end

function name = build (clock, otherwise_branch, gains, initial, integrate, octave)
  name = 'ob_merge';
  library = 'simulink/Ports & Subsystems/';
  count = size (gains, 2);
  new_system (name);
  add_block ('simulink/Sources/Clock', [name '/Time']);
  add_block ('simulink/Sources/Sine Wave', [name '/Wave'], 'Frequency', '4');
  source = 'Wave/1';
  if ~isempty (clock)
    add_block ('simulink/Discrete/Zero-Order Hold', [name '/Sample'], 'SampleTime', mat2str (clock));
    add_line (name, source, 'Sample/1');
    source = 'Sample/1';
  end
  add_block ([library 'If'], [name '/Select'], 'IfExpression', 'u1 > .5', 'ElseIfExpressions', 'u1 < -.5');
  if ~otherwise_branch, set_param ([name '/Select'], 'ShowElse', 'off'); end
  add_line (name, source, 'Select/1');
  add_block ('simulink/Signal Routing/Merge', [name '/Join'], 'Inputs', num2str (count), 'InitialOutput', initial);
  for k = 1:count
    block = sprintf ('Body%d', k);
    parent = [name '/' block];
    add_block ([library 'If Action Subsystem'], parent);
    delete_line (parent, 'In1/1', 'Out1/1');
    add_block ('simulink/Math Operations/Gain', [parent '/F'], 'Gain', mat2str (gains(:,k)));
    add_line (parent, 'In1/1', 'F/1');
    add_line (parent, 'F/1', 'Out1/1');
    add_line (name, 'Time/1', [block '/1']);
    add_line (name, sprintf ('Select/%d', k), [block '/Ifaction']);
    add_line (name, [block '/1'], sprintf ('Join/%d', k));
  end
  source = 'Join/1';
  if integrate
    add_block ('simulink/Continuous/Integrator', [name '/Total']);
    add_line (name, source, 'Total/1');
    source = 'Total/1';
  end
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, source, 'Y/1');
  fixed_step (name, octave);
end

function fixed_step (name, octave)
  set_param (name, 'StopTime', '3', 'Solver', 'ode4', 'FixedStep', '.125', 'SaveFormat', 'Array');
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
end

function y = expected_output (clock, otherwise_branch, gains, initial, integrate, t)
  if isempty (clock), clock = [.125 0]; end
  phase = (t - clock(2)) / clock(1);
  hit = phase >= 0 & phase == round (phase);
  value = zeros (size (gains, 1), 1);
  total = 0;
  y = zeros (numel (t), numel (value));
  for n = 1:numel (t)
    active = 0;
    if hit(n) && ~any (hit(1:n-1)) && ~strcmp (initial, '[]')
      % The output is zero before a positive offset.
      value(:) = str2double (initial);
    end
    if hit(n)
      u = sin (4 * t(n));
      if u > .5, active = 1; elseif u < -.5, active = 2; elseif otherwise_branch, active = 3; end
      if active > 0, value = gains(:,active) * t(n); end
    end
    y(n,:) = value.';
    if integrate
      y(n,:) = total;
      if active > 0
        % The active branch follows time within the step, and its last
        % stage is the value that stays when no branch is active.
        total = total + gains(active) * ((t(n) + .125)^2 - t(n)^2) / 2;
        value = gains(active) * (t(n) + .125);
      else
        total = total + .125 * value;
      end
    end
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
  t = (0:24)/8;
  runs = {@ob_run, ob_simulink('get_model', name); @ob_run, saved; @ob_accelerate, saved};
  for k = 1:3
    id = find (strcmp ({runs{k,2}.blocks.type}, 'Outport'));
    r = runs{k,1} (runs{k,2}, t);
    actual = [r.values{:,id}].';
    assert (max (abs (actual(:) - expected(:))) < 1e-12);
  end
  if ~reload, return; end
  % A loaded diagram has the original ports, lines and blocks.
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup = onCleanup (@() close_system (copy, 0));
  for block = {'Join', 'Body1'}
    assert (isequal (get_param ([copy '/' block{1}], 'Ports'), get_param ([name '/' block{1}], 'Ports')));
  end
  assert (numel (find_system (copy)) == numel (find_system (name)));
  out = sim (copy, 'SaveFormat', 'Array');
  assert (max (abs (out.yout(:) - expected(:))) < 1e-12);
end

function check_controls (octave)
  % Enabled and triggered branches also merge in the order they run.
  t = (0:24).'/8;
  u = sin (4 * t);
  rising = [false; u(2:end) > 0 & u(1:end-1) <= 0];
  falling = [false; u(2:end) < 0 & u(1:end-1) >= 0];
  kinds = {'Enabled', 'Enabled', u > 0, u < 0
           'Triggered', 'Triggered', rising, falling
           'Enabled', 'Triggered', u > 0, falling};
  for j = 1:size (kinds, 1)
    name = 'ob_merge_controls';
    new_system (name);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Clock', [name '/Time']);
    add_block ('simulink/Sources/Sine Wave', [name '/Wave'], 'Frequency', '4');
    add_block ('simulink/Math Operations/Gain', [name '/Opposite'], 'Gain', '-1');
    add_line (name, 'Wave/1', 'Opposite/1');
    add_block ('simulink/Signal Routing/Merge', [name '/Join'], 'InitialOutput', '42');
    sources = {'Wave/1', 'Opposite/1'};
    for k = 1:2
      parent = sprintf ('%s/Body%d', name, k);
      add_block (['simulink/Ports & Subsystems/' kinds{j,k} ' Subsystem'], parent);
      delete_line (parent, 'In1/1', 'Out1/1');
      add_block ('simulink/Math Operations/Gain', [parent '/F'], 'Gain', num2str (k));
      add_line (parent, 'In1/1', 'F/1');
      add_line (parent, 'F/1', 'Out1/1');
      add_line (name, 'Time/1', sprintf ('Body%d/1', k));
      port = 'Enable';
      if strcmp (kinds{j,k}, 'Triggered'), port = 'Trigger'; end
      add_line (name, sources{k}, sprintf ('Body%d/%s', k, port));
      add_line (name, sprintf ('Body%d/1', k), sprintf ('Join/%d', k));
    end
    add_block ('simulink/Sinks/Out1', [name '/Y']);
    add_line (name, 'Join/1', 'Y/1');
    fixed_step (name, octave);
    value = 42;
    expected = zeros (size (t));
    for n = 1:numel (t)
      for k = 1:2
        if kinds{j,2+k}(n), value = k * t(n); end
      end
      expected(n) = value;
    end
    check (name, expected, octave, j == 3);
    clear cleanup;
  end
end

function check_rejections (octave)
  % Each input is the unbranched, held output of its own action subsystem.
  edits = {@branched_signal, 'ob_simulink:ActionConnection'
           @other_source, 'ob_simulink:ActionConnection'
           @reset_output, 'ob_simulink:ActionConnection'
           @one_input, 'ob_simulink:InvalidParameter'};
  for k = 1:size (edits, 1)
    name = build ([.25 0], true, [1 2 3], '[]', false, octave);
    cleanup = onCleanup (@() close_system (name, 0));
    identifier = '';
    try
      edits{k,1} (name);
      sim (name);
    catch err
      identifier = err.identifier;
    end
    assert (~isempty (identifier));
    if octave, assert (strcmp (identifier, edits{k,2})); end
    clear cleanup;
  end
end

function branched_signal (name)
  add_block ('simulink/Sinks/Out1', [name '/Extra']);
  add_line (name, 'Body1/1', 'Extra/1');
end

function other_source (name)
  delete_line (name, 'Body2/1', 'Join/2');
  add_block ('simulink/Sources/Constant', [name '/K']);
  add_line (name, 'K/1', 'Join/2');
end

function reset_output (name)
  set_param ([name '/Body1/Out1'], 'OutputWhenDisabled', 'reset');
end

function one_input (name)
  set_param ([name '/Join'], 'Inputs', '1');
end

function check_stages (octave)
  % An enabled body without states is evaluated at every solver stage, so
  % an Integrator after it accumulates no first-order error.
  name = 'ob_merge_stages';
  new_system (name);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Clock', [name '/Time']);
  add_block ('simulink/Sources/Constant', [name '/On']);
  add_block ('simulink/Ports & Subsystems/Enabled Subsystem', [name '/Body']);
  add_block ('simulink/Continuous/Integrator', [name '/Total']);
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'Time/1', 'Body/1');
  add_line (name, 'On/1', 'Body/Enable');
  add_line (name, 'Body/1', 'Total/1');
  add_line (name, 'Total/1', 'Y/1');
  fixed_step (name, octave);
  out = sim (name);
  t = (0:24).'/8;
  assert (max (abs (out.yout - t.^2/2)) < 1e-12);
  set_param (name, 'Solver', 'ode45', 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', '0:.125:3');
  out = sim (name);
  assert (max (abs (out.yout - t.^2/2)) < 1e-12);
end

function check_crossings (octave)
  % While no branch is active, the Merge holds the value the last branch had
  % when it stopped, between two outputs of a variable-step run.
  name = build ([], false, [1 2], '42', false, octave);
  cleanup = onCleanup (@() close_system (name, 0));
  set_param (name, 'Solver', 'ode45', 'RelTol', '1e-8', 'AbsTol', '1e-10', 'MaxStep', '.125', ...
             'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', '0:.125:3');
  out = sim (name);
  t = (0:24).'/8;
  assert (all (out.yout(t < .13) == 42));
  assert (max (abs (out.yout(t > .7 & t < .9) - 5*pi/24)) < 1e-6);
  assert (max (abs (out.yout(t > 1.45 & t < 1.7) - 2*11*pi/24)) < 1e-6);
  assert (max (abs (out.yout(t > 2.2 & t < 2.5) - 17*pi/24)) < 1e-6);
end

function check_start (octave)
  % The first hit of an offset clock is the first one after StartTime.
  name = build ([.5 .25], false, [1 2], '42', false, octave);
  cleanup = onCleanup (@() close_system (name, 0));
  set_param (name, 'StartTime', '1');
  out = sim (name);
  t = (8:24).'/8;
  expected = expected_output ([.5 .25], false, [1 2], '42', false, t);
  assert (isequal (expected(1:2), [0; 0]) && expected(3) ~= 0);
  assert (max (abs (out.yout - expected)) < 1e-12);
end

function check_triggered_parent (octave)
  % A triggered body chooses its branch only when it is triggered, also
  % with a variable-step solver.
  name = 'ob_merge_parent';
  library = 'simulink/Ports & Subsystems/';
  new_system (name);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Constant', [name '/Two'], 'Value', '2');
  add_block ('simulink/Sources/Sine Wave', [name '/Wave'], 'Frequency', '4', 'Phase', '-1');
  parent = [name '/Parent'];
  add_block ([library 'Triggered Subsystem'], parent);
  delete_line (parent, 'In1/1', 'Out1/1');
  add_block ([library 'If'], [parent '/Select'], 'IfExpression', 'u1 > 3');
  add_block ('simulink/Signal Routing/Merge', [parent '/Join']);
  add_line (parent, 'In1/1', 'Select/1');
  for k = 1:2
    block = sprintf ('Body%d', k);
    add_block ([library 'If Action Subsystem'], [parent '/' block]);
    delete_line ([parent '/' block], 'In1/1', 'Out1/1');
    add_block ('simulink/Math Operations/Gain', [parent '/' block '/F'], 'Gain', num2str (10 * k));
    add_line ([parent '/' block], 'In1/1', 'F/1');
    add_line ([parent '/' block], 'F/1', 'Out1/1');
    add_line (parent, 'In1/1', [block '/1']);
    add_line (parent, sprintf ('Select/%d', k), [block '/Ifaction']);
    add_line (parent, [block '/1'], sprintf ('Join/%d', k));
  end
  add_line (parent, 'Join/1', 'Out1/1');
  add_line (name, 'Two/1', 'Parent/1');
  add_line (name, 'Wave/1', 'Parent/Trigger');
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'Parent/1', 'Y/1');
  fixed_step (name, octave);
  set_param (name, 'StopTime', '1', 'Solver', 'ode45', 'MaxStep', '.05', ...
             'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', '[0 .125 .5 1]');
  out = sim (name);
  assert (isequal (out.yout, [0; 0; 40; 40]));
end

function check_unresolved ()
  % A diagram whose Merge has a wrong or missing input can be saved, but
  % the saved model must not run as if the Merge were another block.
  for wired = [true false]
    name = 'ob_merge_unresolved';
    new_system (name);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Signal Routing/Merge', [name '/Join']);
    add_block ('simulink/Sinks/Out1', [name '/Y']);
    add_line (name, 'Join/1', 'Y/1');
    for k = 1:2 * wired
      add_block ('simulink/Sources/Constant', sprintf ('%s/K%d', name, k), 'Value', num2str (k + 2));
      add_line (name, sprintf ('K%d/1', k), sprintf ('Join/%d', k));
    end
    file = [tempname() '.mat'];
    remove = onCleanup (@() delete (file));
    save_system (name, file);
    failed = false;
    try
      ob_run (ob_load_model (file), 0:1);
    catch
      failed = true;
    end
    assert (failed);
    clear remove cleanup;
  end
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
