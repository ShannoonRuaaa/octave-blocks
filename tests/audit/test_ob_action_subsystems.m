function test_ob_action_subsystems ()
  % If and Switch Case blocks activate at most one action subsystem at each
  % hit of their inherited clock. Expected values come from the activation
  % rule stepped by hand, not from either product.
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
  % Selector, clock of the control signal, body and state/output policy.
  cases = {'if', [], 'gain', 'held'
           'if', [.25 0], 'gain', 'held'
           'if', [.5 .25], 'gain', 'held'
           'if', [], 'delay', 'held'
           'if', [.5 .25], 'delay', 'held'
           'if', [.25 0], 'delay', 'reset'
           'if', [.25 0], 'euler', 'held'
           'if', [.25 0], 'euler', 'reset'
           'elseif', [.25 0], 'gain', 'held'
           'elseif', [.25 0], 'delay', 'reset'
           'case', [], 'gain', 'held'
           'case', [.25 0], 'delay', 'held'
           'case', [.25 0], 'gain', 'reset'};
  t = (0:24).'/8;
  for k = 1:size (cases, 1)
    [name, count] = build (cases{k,:}, octave);
    cleanup = onCleanup (@() close_system (name, 0));
    check (name, expected_outputs (cases{k,:}, count, t), octave, mod (k, 3) == 0);
    clear cleanup;
  end
  check_rejections (octave);
  check_crossings (octave);
  check_elements (octave);
  if octave, check_converted_file (); end
  check_offset_initial (octave);
  if octave, check_api (); end
  disp ('Action subsystems passed');
end

function [name, count] = build (selector, clock, body, policy, octave)
  name = 'ob_actions';
  new_system (name);
  add_block ('simulink/Sources/Clock', [name '/Time']);
  add_block ('simulink/Sources/Sine Wave', [name '/Wave'], 'Frequency', '4');
  source = 'Wave/1';
  if ~isempty (clock)
    add_block ('simulink/Discrete/Zero-Order Hold', [name '/Sample'], 'SampleTime', mat2str (clock));
    add_line (name, source, 'Sample/1');
    source = 'Sample/1';
  end
  library = 'simulink/Ports & Subsystems/';
  if strcmp (selector, 'case')
    add_block ('simulink/Math Operations/Gain', [name '/Scale'], 'Gain', '3');
    add_line (name, source, 'Scale/1');
    source = 'Scale/1';
    add_block ([library 'Switch Case'], [name '/Select'], 'CaseConditions', '{1,[2 -1]}');
    action = 'Switch Case Action Subsystem';
    count = 3;
  else
    add_block ([library 'If'], [name '/Select']);
    action = 'If Action Subsystem';
    count = 2;
    if strcmp (selector, 'elseif')
      set_param ([name '/Select'], 'IfExpression', 'u1 > 0.5', 'ElseIfExpressions', '(u1 > 0) | u1 == 2, ~(u1 >= -.5)');
      count = 4;
    end
  end
  add_line (name, source, 'Select/1');
  for k = 1:count
    block = sprintf ('Body%d', k);
    parent = [name '/' block];
    add_block ([library action], parent);
    delete_line (parent, 'In1/1', 'Out1/1');
    if strcmp (policy, 'reset')
      set_param ([parent '/Action Port'], 'InitializeStates', 'reset');
      set_param ([parent '/Out1'], 'OutputWhenDisabled', 'reset', 'InitialOutput', num2str (-k));
    end
    switch body
      case 'gain'
        add_block ('simulink/Math Operations/Gain', [parent '/F'], 'Gain', num2str (k));
      case 'delay'
        add_block ('simulink/Discrete/Unit Delay', [parent '/F'], 'InitialCondition', '7', 'SampleTime', '-1');
      case 'euler'
        add_block ('simulink/Discrete/Discrete-Time Integrator', [parent '/F'], 'InitialCondition', '7', 'SampleTime', '-1');
    end
    add_line (parent, 'In1/1', 'F/1');
    add_line (parent, 'F/1', 'Out1/1');
    add_line (name, 'Time/1', [block '/1']);
    add_line (name, sprintf ('Select/%d', k), [block '/Ifaction']);
    add_block ('simulink/Sinks/Out1', sprintf ('%s/Y%d', name, k));
    add_line (name, [block '/1'], sprintf ('Y%d/1', k));
  end
  set_param (name, 'StopTime', '3', 'Solver', 'ode4', 'FixedStep', '.125', 'SaveFormat', 'Array');
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
end

function y = expected_outputs (selector, clock, body, policy, count, t)
  if isempty (clock), clock = [.125 0]; end
  phase = (t - clock(2)) / clock(1);
  hit = phase >= 0 & phase == round (phase);
  reset = strcmp (policy, 'reset');
  y = zeros (numel (t), count);
  value = zeros (1, count);
  if reset, value = -(1:count); end
  state = 7 * ones (1, count);
  previous = 0;
  for n = 1:numel (t)
    if hit(n)
      u = sin (4 * t(n));
      switch selector
        case 'if', active = 2 - (u > 0);
        case 'elseif'
          if u > .5, active = 1; elseif u > 0, active = 2; elseif u < -.5, active = 3; else, active = 4; end
        case 'case'
          v = fix (3 * u);
          if v == 1, active = 1; elseif v == 2 || v == -1, active = 2; else, active = 3; end
      end
      if reset
        value = -(1:count);
        if active ~= previous, state(active) = 7; end
      end
      switch body
        case 'gain', value(active) = active * t(n);
        case 'delay', value(active) = state(active); state(active) = t(n);
        case 'euler', value(active) = state(active); state(active) = state(active) + clock(1) * t(n);
      end
      previous = active;
    end
    y(n,:) = value;
  end
end

function check (name, expected, octave, reload)
  out = sim (name);
  assert (isequal (size (out.yout), size (expected)));
  assert (max (abs (out.yout(:) - expected(:))) < 1e-12);
  if ~octave, return; end
  % The compiled model and a saved copy keep the activation clock.
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  saved = ob_load_model (file);
  runs = {@ob_run, ob_simulink('get_model', name); @ob_run, saved; @ob_accelerate, saved};
  for k = 1:3
    ids = find (strcmp ({runs{k,2}.blocks.type}, 'Outport'));
    r = runs{k,1} (runs{k,2}, (0:24)/8);
    actual = cell2mat (r.values(:,ids));
    assert (max (abs (actual(:) - expected(:))) < 1e-12);
  end
  if ~reload, return; end
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup = onCleanup (@() close_system (copy, 0));
  assert (isequal (get_param ([copy '/Body1'], 'Ports'), [1 1 0 0 0 0 0 1 0 0]));
  out = sim (copy, 'SaveFormat', 'Array');
  assert (max (abs (out.yout(:) - expected(:))) < 1e-12);
end

function check_rejections (octave)
  % A body block cannot run at another clock than the activating block,
  % and each activation drives the action port of one action subsystem.
  edits = {@wrong_period, 'ob_simulink:ActionSampleTime'
           @second_target, 'ob_simulink:ActionConnection'
           @wrong_control, 'ob_simulink:ActionConnection'};
  for k = 1:size (edits, 1)
    name = build ('if', [.25 0], 'delay', 'held', octave);
    cleanup = onCleanup (@() close_system (name, 0));
    edits{k,1} (name);
    identifier = '';
    try
      sim (name);
    catch err
      identifier = err.identifier;
    end
    assert (~isempty (identifier));
    if octave, assert (strcmp (identifier, edits{k,2})); end
    clear cleanup;
  end
end

function wrong_period (name)
  set_param ([name '/Body1/F'], 'SampleTime', '.5');
end

function second_target (name)
  add_block ('simulink/Ports & Subsystems/If Action Subsystem', [name '/Extra']);
  add_line (name, 'Time/1', 'Extra/1');
  add_line (name, 'Select/1', 'Extra/Ifaction');
end

function wrong_control (name)
  delete_line (name, 'Select/1', 'Body1/Ifaction');
  add_line (name, 'Sample/1', 'Body1/Ifaction');
end

function check_crossings (octave)
  % A variable-step run stops the body at the located sign change.
  name = build ('if', [], 'gain', 'held', octave);
  cleanup = onCleanup (@() close_system (name, 0));
  set_param (name, 'Solver', 'ode45', 'RelTol', '1e-8', 'AbsTol', '1e-10', 'ZeroCrossControl', 'EnableAll', ...
             'MaxStep', '.05', 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', '0:.125:3');
  out = sim (name);
  t = (0:24).'/8;
  assert (max (abs (out.yout(t > .8 & t < 1.5,1) - pi/4)) < 1e-6);
  assert (max (abs (out.yout(t > 1.6 & t < 2.3,2) - pi)) < 1e-6);
end

function check_elements (octave)
  % A condition can use the elements of a vector input, not the vector.
  t = (0:24).'/8;
  u = sin (4 * t);
  tests = {'u1(1) > .5', u > .5
           'u1(2) > .5 & u1(1) < 0', -u > .5
           'u1(1) > u1(2)', u > -u};
  for k = 1:size (tests, 1) + 1
    name = build ('if', [], 'gain', 'held', octave);
    cleanup = onCleanup (@() close_system (name, 0));
    delete_line (name, 'Wave/1', 'Select/1');
    add_block ('simulink/Math Operations/Gain', [name '/Pair'], 'Gain', '[1;-1]');
    add_line (name, 'Wave/1', 'Pair/1');
    add_line (name, 'Pair/1', 'Select/1');
    if k <= size (tests, 1)
      set_param ([name '/Select'], 'IfExpression', tests{k,1});
      expected = zeros (numel (t), 2);
      value = [0 0];
      for n = 1:numel (t)
        active = 2 - tests{k,2}(n);
        value(active) = active * t(n);
        expected(n,:) = value;
      end
      check (name, expected, octave, k == 2);
    else
      for expression = {'u1 > 0', 'u1(3) > 0'}
        set_param ([name '/Select'], 'IfExpression', expression{1});
        identifier = '';
        try
          sim (name);
        catch err
          identifier = err.identifier;
        end
        assert (~isempty (identifier));
        if octave, assert (strcmp (identifier, 'ob_simulink:InvalidParameter')); end
      end
    end
    clear cleanup;
  end
end

function check_converted_file ()
  % The activation clock of a saved action subsystem does not remain when
  % its Action Port is replaced after loading.
  name = build ('if', [.5 0], 'gain', 'held', true);
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  close_system (name, 0);
  load_system (file);
  [~, name] = fileparts (file);
  cleanup = onCleanup (@() close_system (name, 0));
  delete_line (name, 'Select/1', 'Body1/Ifaction');
  delete_block ([name '/Body1/Action Port']);
  assert (isequal (get_param ([name '/Body1'], 'Ports'), [1 1 0 0 0 0 0 0 0 0]));
  add_block ('simulink/Ports & Subsystems/Enable', [name '/Body1/Enable']);
  assert (isequal (get_param ([name '/Body1'], 'Ports'), [1 1 1 0 0 0 0 0 0 0]));
  add_block ('simulink/Sources/Constant', [name '/On']);
  add_line (name, 'On/1', 'Body1/Enable');
  out = sim (name, 'SaveFormat', 'Array');
  assert (max (abs (out.yout(:,1) - (0:24).'/8)) < 1e-12);
end

function check_offset_initial (octave)
  % The first decision is at .5. Before that hit the output is zero.
  name = 'ob_action_api';
  new_system (name);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Ports & Subsystems/If', [name '/C'], 'NumInputs', '2', 'ShowElse', 'off');
  add_block ('simulink/Sources/Clock', [name '/T']);
  add_block ('simulink/Sources/Constant', [name '/K'], 'Value', '2');
  add_block ('built-in/SubSystem', [name '/A']);
  add_block ('built-in/ActionPort', [name '/A/Run']);
  add_block ('simulink/Sources/Constant', [name '/A/One']);
  add_block ('simulink/Sinks/Out1', [name '/A/Y'], 'OutputWhenDisabled', 'reset');
  add_line ([name '/A'], 'One/1', 'Y/1');
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'T/1', 'C/1');
  add_line (name, 'K/1', 'C/2');
  add_line (name, 'C/1', 'A/Ifaction');
  add_line (name, 'A/1', 'Y/1');
  set_param ([name '/C'], 'IfExpression', 'u1 > u2', 'SampleTime', '[1 .5]');
  set_param ([name '/A/Y'], 'InitialOutput', '3');
  set_param (name, 'StopTime', '3', 'Solver', 'ode4', 'FixedStep', '.5', 'SaveFormat', 'Array');
  if ~octave
    set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on');
  end
  out = sim (name);
  assert (isequal (out.yout, [0;3;3;3;3;1;1]));
  % Resetting to an unspecified value is invalid, even for a constant.
  set_param ([name '/A/Y'], 'InitialOutput', '[]');
  rejected = false;
  try
    sim (name);
  catch err
    rejected = true;
    if octave, assert (strcmp (err.identifier,'ob_simulink:InvalidParameter')); end
  end
  assert (rejected);
end

function check_api ()
  % Expressions follow the M operator precedence. Unsupported syntax and
  % misplaced ports are identified errors.
  name = 'ob_action_api';
  new_system (name);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Ports & Subsystems/If', [name '/C'], 'NumInputs', '2', 'ShowElse', 'off');
  add_block ('simulink/Sources/Clock', [name '/T']);
  add_block ('simulink/Sources/Constant', [name '/K'], 'Value', '2');
  add_block ('built-in/SubSystem', [name '/A']);
  add_block ('built-in/ActionPort', [name '/A/Run']);
  add_block ('simulink/Sources/Constant', [name '/A/One']);
  add_block ('simulink/Sinks/Out1', [name '/A/Y'], 'OutputWhenDisabled', 'reset', 'InitialOutput', '0');
  add_line ([name '/A'], 'One/1', 'Y/1');
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'T/1', 'C/1');
  add_line (name, 'K/1', 'C/2');
  add_line (name, 'C/1', 'A/Ifaction');
  add_line (name, 'A/1', 'Y/1');
  assert (isequal (get_param ([name '/A'], 'Ports'), [0 1 0 0 0 0 0 1 0 0]));
  assert (isequal (get_param ([name '/C'], 'CompiledSampleTime'), [0 0]));
  assert (isequal (get_param ([name '/A'], 'CompiledSampleTime'), [0 0]));
  set_param (name, 'StopTime', '3', 'Solver', 'ode4', 'FixedStep', '.5');
  t = (0:6)'/2;
  tests = {'u1 >= 1 & u1 < u2', t >= 1 & t < 2
           'u1 < 1 | u1 > 2 & u1 ~= 3', t < 1 | (t > 2 & t ~= 3)
           '~(u1 > 1) && abs(-u1) > .2e0', ~(t > 1) & t > .2
           '-u1 + u2 * 2 - 1 > 1', -t + 3 > 1
           '~u1 == 1', t == 0
           '2 / u2 == u1;', t == 1
           'u1 - 1', t ~= 1
           'u1 > pi - 1', t > pi - 1};
  for k = 1:size (tests, 1)
    set_param ([name '/C'], 'IfExpression', tests{k,1});
    out = sim (name);
    assert (isequal (out.yout, double (tests{k,2})));
  end
  failures = {'IfExpression', 'u1 +', 'ob_simulink:InvalidParameter'
              'IfExpression', 'u1 != 0', 'ob_simulink:InvalidParameter'
              'IfExpression', 'u3 > 0', 'ob_simulink:InvalidParameter'
              'IfExpression', 'max(u1) > 0', 'ob_simulink:UnsupportedFeature'
              'IfExpression', 'u1(0) > 0', 'ob_simulink:InvalidParameter'
              'IfExpression', 'u1(1 > 0', 'ob_simulink:InvalidParameter'
              'NumInputs', '1.5', 'ob_simulink:InvalidParameter'};
  for k = 1:size (failures, 1)
    old = get_param ([name '/C'], failures{k,1});
    expect_error (@() set_param ([name '/C'], failures{k,1}, failures{k,2}), failures{k,3});
    set_param ([name '/C'], failures{k,1}, old);
  end
  for value = {'1', '{1,1}', '{1.5}'}
    expect_error (@() add_block ('simulink/Ports & Subsystems/Switch Case', [name '/W'], 'CaseConditions', value{1}), ...
                  'ob_simulink:InvalidParameter');
  end
  expect_error (@() add_block ('simulink/Ports & Subsystems/Enable', [name '/A/Enable']), 'ob_simulink:UnsupportedFeature');
  expect_error (@() add_line (name, 'T/1', 'A/Enable'), 'ob_simulink:NotFound');
end

function expect_error (action, identifier)
  actual = '';
  try
    action ();
  catch err
    actual = err.identifier;
  end
  assert (strcmp (actual, identifier), 'action subsystem error identifier');
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
