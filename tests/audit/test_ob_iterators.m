function test_ob_iterators ()
  % For Iterator and While Iterator subsystems: all iterations run at one
  % instant, and a delay hands its value to the next iteration. Expected
  % values come from ordinary loops in this file.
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
  check_states (octave);
  check_widths (octave);
  check_output_clock (octave);
  check_limits (octave);
  check_while (octave);
  check_nested (octave);
  check_branches (octave);
  check_parents (octave);
  check_rejections (octave);
  if octave
    check_unsupported ();
    check_ports ();
    check_saved ();
    check_generated_code ();
    check_solver_steps ();
  end
  disp ('Iterators passed');
end

function check_states (octave)
  % A sum over the iterations, with states that are held or reset.
  u = [1 1 -1 -1 2 2 5 5 1].';
  for reset = {'held', 'reset'}
    for initial = [0 4]
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      body = add_loop (name, 'For', 'ResetStates', reset{1}, 'IterationLimit', '3');
      add_sum (body, 'In1/1', num2str (initial));
      add_line (body, 'A/1', 'Out1/1');
      % A second output shows the state before the last iteration.
      add_block ('simulink/Ports & Subsystems/Out1', [body '/Out2']);
      add_line (body, 'Z/1', 'Out2/1');
      add_block ('simulink/Sinks/Out1', [name '/Y2']);
      add_line (name, 'H/2', 'Y2/1');
      % A delay of two iterations needs two states.
      add_block ('simulink/Discrete/Delay', [body '/D'], 'DelayLength', '2', 'InitialCondition', '7', 'SampleTime', '-1');
      add_block ('simulink/Ports & Subsystems/Out1', [body '/Out3']);
      add_line (body, 'A/1', 'D/1');
      add_line (body, 'D/1', 'Out3/1');
      add_block ('simulink/Sinks/Out1', [name '/Y3']);
      add_line (name, 'H/3', 'Y3/1');
      expected = zeros (numel (u), 3);
      x = initial;
      d = [7 7];
      for k = 1:numel (u)
        if strcmp (reset{1}, 'reset'), x = initial; d = [7 7]; end
        for n = 1:3
          y = x + u(k);
          expected(k,:) = [y x d(1)];
          x = y;
          d = [d(2) y];
        end
      end
      check_run (name, expected, octave && initial == 4);
      clear cleanup;
    end
  end
end

function check_widths (octave)
  % States and their restart values take the width of the signal.
  u = [1 1 -1 -1 2 2 5 5 1].' * [1 2];
  for reset = {'held', 'reset'}
    for initial = {'4', '[4 -4]'}
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      body = add_loop (name, 'For', 'ResetStates', reset{1}, 'IterationLimit', '2');
      add_block ('simulink/Math Operations/Gain', [body '/G'], 'Gain', '[1 2]');
      add_line (body, 'In1/1', 'G/1');
      add_sum (body, 'G/1', initial{1});
      add_line (body, 'Z/1', 'Out1/1');
      start = zeros (1, 2) + str2num (initial{1}); %#ok<ST2NM>
      expected = zeros (size (u));
      x = start;
      for k = 1:size (u, 1)
        if strcmp (reset{1}, 'reset'), x = start; end
        expected(k,:) = x + u(k,:);
        x = x + 2 * u(k,:);
      end
      check_run (name, expected, false);
      clear cleanup;
    end
  end
end

function check_output_clock (octave)
  % A delay behind a loop runs at the clock of the loop, also when the last
  % block of the loop consists of several functions.
  for kind = {'For', 'While'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Repeating Sequence Stair', [name '/U'], 'OutValues', '[1.4 -1.1 2.2 5]', 'tsamp', '.5');
    body = [name '/H'];
    add_block (['simulink/Ports & Subsystems/' kind{1} ' Iterator Subsystem'], body);
    delete_line (body, 'In1/1', 'Out1/1');
    if strcmp (kind{1}, 'For')
      set_param ([body '/For Iterator'], 'IterationLimit', '2');
    else
      set_param ([body '/While Iterator'], 'MaxIters', '2', 'WhileBlockType', 'do-while');
      add_block ('simulink/Sources/Constant', [body '/Go']);
      add_line (body, 'Go/1', 'While Iterator/1');
    end
    add_block ('simulink/Discontinuities/Quantizer', [body '/Q'], 'QuantizationInterval', '1');
    add_block ('simulink/Discrete/Unit Delay', [name '/Z'], 'SampleTime', '-1', 'InitialCondition', '7');
    add_block ('simulink/Sinks/Out1', [name '/Y']);
    add_line (body, 'In1/1', 'Q/1');
    add_line (body, 'Q/1', 'Out1/1');
    add_line (name, 'U/1', 'H/1');
    add_line (name, 'H/1', 'Z/1');
    add_line (name, 'Z/1', 'Y/1');
    check_run (name, [7 7 1 1 -1 -1 2 2 5].', false);
    clear cleanup
  end
end

function check_limits (octave)
  % The number of iterations, the iteration number and the output of a loop
  % that never runs.
  cases = {'IterationLimit', '4', 'One-based', 4, 10; 'IterationLimit', '4', 'Zero-based', 3, 6
           'external', '3.7', 'One-based', 3, 6; 'external', '-2', 'One-based', 9, 0
           'IterationLimit', '0', 'One-based', 9, 0};
  for k = 1:size (cases, 1)
    [source, limit, index, last, total] = cases{k,:};
    for part = 1:2
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      body = add_loop (name, 'For', 'IndexMode', index, 'ResetStates', 'reset');
      if strcmp (source, 'external')
        set_param ([body '/Loop'], 'IterationSource', 'external');
        add_block ('simulink/Sources/In1', [body '/N']);
        add_line (body, 'N/1', 'Loop/1');
        add_block ('simulink/Sources/Constant', [name '/N'], 'Value', limit);
        add_line (name, 'N/1', 'H/2');
      else
        set_param ([body '/Loop'], source, limit);
      end
      add_sum (body, 'Loop/1', '0');
      expected = [last total];
      if part == 1
        add_line (body, 'Loop/1', 'Out1/1');
        set_param ([body '/Out1'], 'InitialOutput', '9');
      else
        add_line (body, 'A/1', 'Out1/1');
      end
      check_run (name, repmat (expected(part), 9, 1), false);
      clear cleanup;
    end
  end
end

function check_while (octave)
  % The sum continues while it is below six. A loop that does not start
  % keeps its output and its state.
  u = [1 1 -1 -1 2 2 5 5 1].';
  starts = {'1', ones(9, 1); '0', zeros(9, 1); '-2.5', ones(9, 1); 'stair', [0 1 1 0 0 1 1 0 0].'};
  for type = {'while', 'do-while'}
    for reset = {'held', 'reset'}
      for k = 1:size (starts, 1)
        if strcmp (type{1}, 'do-while') && k > 1, continue; end
        name = new_model (octave);
        cleanup = onCleanup (@() close_system (name, 0));
        body = add_loop (name, 'While', 'WhileBlockType', 'while', 'ResetStates', reset{1}, 'MaxIters', '4', 'ShowIterationPort', 'on');
        if strcmp (type{1}, 'do-while')
          delete_line (body, 'IC/1', 'Loop/2');
          delete_block ([body '/IC']);
          set_param ([body '/Loop'], 'WhileBlockType', 'do-while');
        elseif strcmp (starts{k,1}, 'stair')
          add_block ('simulink/Sources/Repeating Sequence Stair', [name '/S'], 'OutValues', '[0 1 1 0]', 'tsamp', '.25');
          set_param ([name '/S'], 'OutValues', '[0 1 1 0 0 1 1 0 0]');
          add_line (name, 'S/1', 'H/2');
        else
          add_block ('simulink/Sources/Constant', [name '/S'], 'Value', starts{k,1});
          add_line (name, 'S/1', 'H/2');
        end
        add_sum (body, 'In1/1', '0');
        add_condition (body, 'A/1', '6');
        set_param ([body '/Out1'], 'InitialOutput', '-3');
        add_line (body, 'A/1', 'Out1/1');
        add_block ('simulink/Ports & Subsystems/Out1', [body '/Out2']);
        add_line (body, 'Loop/1', 'Out2/1');
        add_block ('simulink/Sinks/Out1', [name '/Y2']);
        add_line (name, 'H/2', 'Y2/1');
        expected = zeros (9, 2);
        shown = [-3 0];
        x = 0;
        for m = 1:9
          running = starts{k,2}(m) ~= 0;
          if running && strcmp (reset{1}, 'reset'), x = 0; end
          n = 0;
          while running && n < 4
            n = n + 1;
            x = x + u(m);
            shown = [x n];
            running = x < 6;
          end
          expected(m,:) = shown;
        end
        check_run (name, expected, octave && strcmp (starts{k,1}, 'stair'));
        clear cleanup;
      end
    end
  end
end

function check_nested (octave)
  % ResetStates of the outer loop also resets the states of plain and atomic
  % subsystems, but not those of an inner loop.
  u = [1 1 -1 -1 2 2 5 5 1].';
  for outer = {'held', 'reset'}
    for kind = {'Subsystem', 'Atomic Subsystem', 'held', 'reset', 'While'}
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      body = add_loop (name, 'For', 'ResetStates', outer{1}, 'IterationLimit', '3');
      runs = 1;
      restart = strcmp (outer{1}, 'reset');
      if any (strcmp (kind{1}, {'held', 'reset'}))
        inner = add_loop (body, 'For', 'ResetStates', kind{1}, 'IterationLimit', '2');
        runs = 2;
        restart = false;
      elseif strcmp (kind{1}, 'While')
        inner = add_loop (body, 'While', 'MaxIters', '2');
        % The inner loop does not start in the first outer iteration.
        add_block ('simulink/Math Operations/Bias', [body '/S'], 'Bias', '-1');
        add_line (body, 'Loop/1', 'S/1');
        add_line (body, 'S/1', 'H/2');
        add_block ('simulink/Sources/Constant', [inner '/C'], 'Value', '1');
        add_line (inner, 'C/1', 'Loop/1');
        runs = 2;
        restart = false;
      else
        inner = [body '/H'];
        add_block (['simulink/Ports & Subsystems/' kind{1}], inner);
        delete_line (inner, 'In1/1', 'Out1/1');
      end
      add_sum (inner, 'In1/1', '.5');
      add_line (inner, 'A/1', 'Out1/1');
      add_line (body, 'In1/1', 'H/1');
      add_line (body, 'H/1', 'Out1/1');
      expected = zeros (9, 1);
      x = .5;
      for k = 1:9
        if restart, x = .5; end
        for n = 1:3
          if strcmp (kind{1}, 'While') && n == 1, continue; end
          if strcmp (kind{1}, 'reset'), x = .5; end
          for m = 1:runs, x = x + u(k); end
        end
        expected(k) = x;
      end
      check_run (name, expected, octave && strcmp (kind{1}, 'While'));
      clear cleanup;
    end
  end
end

function check_branches (octave)
  % If branches with a Merge, and an enabled subsystem, inside a loop.
  u = [1 1 -1 -1 2 2 5 5 1].';
  for outer = {'held', 'reset'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    body = add_loop (name, 'For', 'ResetStates', outer{1}, 'IterationLimit', '4');
    P = 'simulink/Ports & Subsystems/';
    add_block ([P 'If'], [body '/If'], 'IfExpression', 'u1 > 2', 'ElseIfExpressions', 'u1 == 1');
    set_param ([body '/If'], 'ShowElse', 'off');
    add_line (body, 'Loop/1', 'If/1');
    add_block ('simulink/Signal Routing/Merge', [body '/M']);
    set_param ([body '/M'], 'InitialOutput', '8');
    for k = 1:2
      branch = sprintf ('%s/P%d', body, k);
      add_block ([P 'If Action Subsystem'], branch);
      delete_line (branch, 'In1/1', 'Out1/1');
      add_sum (branch, 'In1/1', num2str (10 * k));
      add_line (branch, 'A/1', 'Out1/1');
      add_line (body, 'In1/1', sprintf ('P%d/1', k));
      add_line (body, sprintf ('If/%d', k), sprintf ('P%d/Ifaction', k));
      add_line (body, sprintf ('P%d/1', k), sprintf ('M/%d', k));
    end
    add_block ([P 'Enabled Subsystem'], [body '/E']);
    add_block ('simulink/Math Operations/Bias', [body '/B'], 'Bias', '-3');
    add_line (body, 'Loop/1', 'B/1');
    add_line (body, 'B/1', 'E/Enable');
    add_line (body, 'M/1', 'E/1');
    add_line (body, 'E/1', 'Out1/1');
    add_block ([P 'Out1'], [body '/Out2']);
    add_block ('simulink/Discrete/Unit Delay', [body '/D'], 'SampleTime', '-1', 'InitialCondition', '6');
    add_line (body, 'M/1', 'D/1');
    add_line (body, 'D/1', 'Out2/1');
    add_block ('simulink/Sinks/Out1', [name '/Y2']);
    add_line (name, 'H/2', 'Y2/1');
    % Iterations 1, 3 and 4 run a branch; the last one enables E.
    expected = zeros (9, 2);
    x = [10 20];
    merged = 8;
    d = 6;
    shown = 0;
    for k = 1:9
      if strcmp (outer{1}, 'reset'), d = 6; end
      for n = 1:4
        if n > 2, x(1) = x(1) + u(k); merged = x(1); elseif n == 1, x(2) = x(2) + u(k); merged = x(2); end
        if n > 3, shown = merged; end
        expected(k,:) = [shown d];
        d = merged;
      end
    end
    check_run (name, expected, octave);
    clear cleanup;
  end
end

function check_parents (octave)
  % A loop in an enabled subsystem and in a For Each subsystem, and a loop
  % inside a feedback path with a delay.
  u = [1 1 -1 -1 2 2 5 5 1].';
  for place = {'Enabled Subsystem', 'For Each Subsystem', 'feedback'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    P = 'simulink/Ports & Subsystems/';
    if strcmp (place{1}, 'feedback')
      body = add_loop (name, 'For', 'IterationLimit', '2');
      delete_line (name, 'U/1', 'H/1');
      add_block ('simulink/Math Operations/Add', [name '/A']);
      add_block ('simulink/Discrete/Unit Delay', [name '/Z'], 'SampleTime', '.25', 'InitialCondition', '.5');
      add_line (name, 'U/1', 'A/1');
      add_line (name, 'H/1', 'Z/1');
      add_line (name, 'Z/1', 'A/2');
      add_line (name, 'A/1', 'H/1');
      expected = zeros (9, 1);
      x = 0;
      z = .5;
      for k = 1:9, x = x + 2 * (u(k) + z); z = x; expected(k) = x; end
    else
      add_input (name);
      outer = [name '/H'];
      add_block ([P place{1}], outer);
      delete_line (outer, 'In1/1', 'Out1/1');
      body = add_loop (outer, 'For', 'IterationLimit', '2');
      add_line (outer, 'In1/1', 'H/1');
      add_line (outer, 'H/1', 'Out1/1');
      add_block ('simulink/Sinks/Out1', [name '/Y']);
      add_line (name, 'H/1', 'Y/1');
      if strcmp (place{1}, 'Enabled Subsystem')
        add_line (name, 'U/1', 'H/1');
        add_block ('simulink/Sources/Repeating Sequence Stair', [name '/E'], 'OutValues', '[0 1 1]', 'tsamp', '.25');
        add_line (name, 'E/1', 'H/Enable');
        expected = cumsum (2 * u .* [0 1 1 0 1 1 0 1 1].');
      else
        add_block ('simulink/Math Operations/Gain', [name '/G'], 'Gain', '[1 -2 3]');
        add_line (name, 'U/1', 'G/1');
        add_line (name, 'G/1', 'H/1');
        expected = cumsum (2 * u) * [1 -2 3];
      end
    end
    add_sum (body, 'In1/1', '0');
    add_line (body, 'A/1', 'Out1/1');
    check_run (name, expected, false);
    clear cleanup;
  end
end

function check_rejections (octave)
  % Blocks that need time to pass between two updates.
  blocks = {'Discrete/Discrete-Time Integrator', {'SampleTime', '-1'}; 'Discrete/Memory', {}
            'Discrete/Unit Delay', {'SampleTime', '.25'}; 'Continuous/Integrator', {}
            'Continuous/Transfer Fcn', {}};
  for k = 1:size (blocks, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    body = add_loop (name, 'For');
    add_block (['simulink/' blocks{k,1}], [body '/B'], blocks{k,2}{:});
    add_line (body, 'In1/1', 'B/1');
    add_line (body, 'B/1', 'Out1/1');
    assert (fails (@() sim (name)));
    clear cleanup;
  end
  for limit = {'-1', '2.5', '[2 3]', 'ob_no_such_limit'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    body = add_loop (name, 'For');
    add_line (body, 'In1/1', 'Out1/1');
    assert (fails (@() set_and_run (name, [body '/Loop'], 'IterationLimit', limit{1})));
    clear cleanup;
  end
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  body = add_loop (name, 'While');
  add_condition (body, 'In1/1', '6');
  delete_line (body, 'IC/1', 'Loop/2');
  delete_block ([body '/IC']);
  set_param ([body '/Loop'], 'WhileBlockType', 'do-while');
  add_line (body, 'In1/1', 'Out1/1');
  assert (fails (@() set_and_run (name, [body '/Loop'], 'MaxIters', '0')));
  clear cleanup;
  % Conditions are scalars.
  for place = 1:2
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    body = add_loop (name, 'While');
    values = {'1', '1'};
    add_block ('simulink/Sources/Constant', [name '/S']);
    add_block ('simulink/Sources/Constant', [body '/C']);
    add_line (name, 'S/1', 'H/2');
    add_line (body, 'C/1', 'Loop/1');
    add_line (body, 'In1/1', 'Out1/1');
    sim (name);
    values{place} = '[1 1]';
    set_param ([name '/S'], 'Value', values{1});
    set_param ([body '/C'], 'Value', values{2});
    assert (fails (@() sim (name)));
    clear cleanup;
  end
end

function check_unsupported ()
  % Simulink runs these; Octave Blocks says that it does not.
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  body = add_loop (name, 'While');
  check_error (@() set_param ([body '/Loop'], 'MaxIters', '-1'), 'ob_simulink:UnsupportedFeature');
  clear cleanup;
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  body = add_loop (name, 'For', 'IterationSource', 'external');
  add_block ('simulink/Sources/In1', [body '/N']);
  add_line (body, 'N/1', 'Loop/1');
  add_line (name, 'U/1', 'H/2');
  add_line (body, 'In1/1', 'Out1/1');
  check_error (@() sim (name), 'ob_simulink:UnsupportedFeature');
  clear cleanup;
  for kind = {'For Each Subsystem', 'Triggered Subsystem'}
    name = new_model (true);
    cleanup = onCleanup (@() close_system (name, 0));
    body = add_loop (name, 'For');
    add_block (['simulink/Ports & Subsystems/' kind{1}], [body '/B']);
    add_line (body, 'In1/1', 'B/1');
    if strcmp (kind{1}, 'Triggered Subsystem'), add_line (body, 'In1/1', 'B/Trigger'); end
    add_line (body, 'B/1', 'Out1/1');
    check_error (@() sim (name), 'ob_simulink:UnsupportedFeature');
    clear cleanup;
  end
  % An iteration number that its data type cannot hold.
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  body = add_loop (name, 'For', 'IterationLimit', '200', 'IterationVariableDataType', 'int8');
  add_line (body, 'In1/1', 'Out1/1');
  check_error (@() sim (name), 'ob_simulink:InvalidParameter');
  clear cleanup;
  % Native mode keeps rejecting the blocks.
  name = 'ob_loop_native';
  ob_simulink ('compatibility', 'native');
  back = onCleanup (@() ob_simulink ('compatibility', 'R2026b'));
  new_system (name);
  added = onCleanup (@() close_system (name, 0));
  check_error (@() add_block ('simulink/Ports & Subsystems/For Iterator Subsystem', [name '/N']), 'ob_simulink:UnsupportedBlock');
  clear added back;
end

function check_ports ()
  % Ports, dimensions and the names in the diagram.
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  body = add_loop (name, 'While', 'ShowIterationPort', 'on');
  assert (isequal (ports (body), [2 1]));
  assert (isequal (ports ([body '/Loop']), [2 1]));
  assert (strcmp (get_param ([body '/Loop'], 'BlockType'), 'WhileIterator'));
  set_param ([body '/Loop'], 'ShowIterationPort', 'off', 'WhileBlockType', 'DO-WHILE');
  assert (isequal (ports ([body '/Loop']), [1 0]));
  assert (strcmp (get_param ([body '/Loop'], 'WhileBlockType'), 'do-while'));
  delete_block ([body '/IC']);
  add_block ('simulink/Math Operations/Gain', [body '/G'], 'Gain', '[1 2 3]');
  add_line (body, 'In1/1', 'G/1');
  add_line (body, 'G/1', 'Out1/1');
  add_condition (body, 'In1/1', '6');
  for block = {body, [body '/G']}
    sizes = get_param (block{1}, 'CompiledPortDimensions');
    assert (isequal (sizes.Inport, [1 1]) && isequal (sizes.Outport, [1 3]));
  end
  assert (isequal (get_param (body, 'CompiledSampleTime'), [.25 0]));
  % An open condition reads zero.
  lines = get_param (body, 'CompiledPortWidths');
  delete_line (body, 'C/1', 'Loop/1');
  state = warning ('off');
  rate = get_param (body, 'CompiledSampleTime');
  warning (state);
  assert (isequal (lines.Inport, 1) && isequal (rate, [.25 0]));
end

function counts = ports (block)
  counts = get_param (block, 'Ports');
  counts = counts(1:2);
end

function check_saved ()
  % The file keeps the diagram, not the copies of the body.
  name = new_model (true);
  body = add_loop (name, 'While', 'MaxIters', '3');
  add_block ('simulink/Sources/Constant', [name '/S']);
  add_line (name, 'S/1', 'H/2');
  add_sum (body, 'In1/1', '4');
  add_condition (body, 'A/1', '6');
  add_line (body, 'A/1', 'Out1/1');
  expected = run_output (name);
  folder = tempname ();
  mkdir (folder);
  remove = onCleanup (@() remove_folder (folder));
  file = fullfile (folder, 'ob_loop_saved.mat');
  names = sort (find_system (name));
  save_system (name, file);
  close_system (name, 0);
  load_system (file);
  loaded = 'ob_loop_saved';
  cleanup = onCleanup (@() close_system (loaded, 0));
  assert (isequal (sort (find_system (loaded)), strrep (names, name, loaded)));
  assert (isequal (run_output (loaded), expected));
  [model, config, options] = ob_load_model (file);
  result = ob_run (model, 0:.25:2, options);
  id = find (strcmp ({model.blocks.type}, 'Outport'));
  assert (isequal (cell2mat (result.values(:,id)), expected));
  set_param ([loaded '/H/Loop'], 'MaxIters', '1');
  actual = run_output (loaded);
  assert (isequal (actual(1), 5));
  % A diagram that cannot run yet is saved, but refused by ob_run.
  set_param ([loaded '/H/Z'], 'SampleTime', '.5');
  save_system (loaded, file);
  assert (fails (@() ob_run (ob_load_model (file), 0:.25:2)));
end

function check_generated_code ()
  % Exported C and the other backends give the interpreter's values.
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  body = add_loop (name, 'While', 'MaxIters', '4', 'ResetStates', 'reset');
  add_block ('simulink/Sources/Constant', [name '/S']);
  add_line (name, 'S/1', 'H/2');
  add_block ('simulink/Math Operations/Gain', [body '/G'], 'Gain', '[1 2]');
  add_line (body, 'In1/1', 'G/1');
  add_sum (body, 'G/1', '1');
  add_block ('simulink/Math Operations/Sum of Elements', [body '/Q']);
  add_line (body, 'A/1', 'Q/1');
  add_condition (body, 'Q/1', '12');
  add_line (body, 'A/1', 'Out1/1');
  expected = run_output (name);
  assert (isequal (size (expected), [9 2]));
  folder = tempname ();
  mkdir (folder);
  remove = onCleanup (@() remove_folder (folder));
  [model, config, options] = ob_simulink ('get_model', name);
  id = find (strcmp ({model.blocks.type}, 'Outport'));
  for backend = {'octave', true}
    options.accelerate = backend{1};
    result = ob_run (model, 0:.25:2, options);
    assert (isequal (cell2mat (cellfun (@(v) v(:).', result.values(:,id), 'UniformOutput', false)), expected));
  end
  options.accelerate = 'engine';
  check_error (@() ob_run (model, 0:.25:2, options), 'octave_blocks:accelerate_unsupported');
  options = rmfield (options, 'accelerate');
  source = fullfile (folder, 'loop.c');
  binary = fullfile (folder, 'loop.exe');
  ob_codegen (model, source, config, options, struct ('standalone', true));
  [status, text] = system (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE "%s" -lm -o "%s"', source, binary));
  assert (status == 0, text);
  [status, text] = system (['"' binary '"']);
  assert (status == 0);
  lines = strsplit (strtrim (text), sprintf ('\n'));
  lines = lines(~cellfun (@isempty, regexp (lines, '^[-+0-9.]')));
  values = str2num (strjoin (lines, ';'));
  for k = 1:size (expected, 2)
    column = max (abs (values - repmat (expected(:,k), 1, size (values, 2))), [], 1);
    assert (any (column < 1e-9));
  end
end

function check_solver_steps ()
  % With a continuous input and a variable-step solver, Simulink advances
  % the states at every solver step; sim says that the result differs.
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  body = add_loop (name, 'For');
  add_block ('simulink/Sources/Sine Wave', [name '/W']);
  delete_line (name, 'U/1', 'H/1');
  add_line (name, 'W/1', 'H/1');
  add_sum (body, 'In1/1', '0');
  add_line (body, 'A/1', 'Out1/1');
  set_param (name, 'Solver', 'ode45');
  state = warning ('error', 'ob_simulink:SolverStepStates');
  back = onCleanup (@() warning (state));
  check_error (@() sim (name), 'ob_simulink:SolverStepStates');
  set_param ([body '/Loop'], 'ResetStates', 'reset');
  sim (name);
  clear cleanup;
  % So does the output that remains when the loop stops.
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  body = add_loop (name, 'While');
  add_block ('simulink/Sources/Sine Wave', [name '/W']);
  delete_line (name, 'U/1', 'H/1');
  add_line (name, 'W/1', 'H/1');
  add_line (name, 'W/1', 'H/2');
  add_line (body, 'In1/1', 'Out1/1');
  add_condition (body, 'In1/1', '6');
  set_param (name, 'Solver', 'ode45');
  check_error (@() sim (name), 'ob_simulink:SolverStepStates');
end

function body = add_loop (parent, kind, varargin)
  % A loop named H with an iterator block named Loop. At the top level its
  % input is a staircase and its first output goes to an Outport.
  body = [parent '/H'];
  add_block (['simulink/Ports & Subsystems/' kind ' Iterator Subsystem'], body);
  set_param ([body '/' kind ' Iterator'], 'Name', 'Loop');
  delete_line (body, 'In1/1', 'Out1/1');
  types = {'IterationVariableDataType', 'OutputDataType'};
  set_param ([body '/Loop'], types{1 + strcmp (kind, 'While')}, 'double', varargin{:});
  if any (parent == '/'), return; end
  add_input (parent);
  add_line (parent, 'U/1', 'H/1');
  add_block ('simulink/Sinks/Out1', [parent '/Y']);
  add_line (parent, 'H/1', 'Y/1');
end

function add_input (name)
  add_block ('simulink/Sources/Repeating Sequence Stair', [name '/U'], 'OutValues', '[1 1 -1 -1 2 2 5 5 1]', 'tsamp', '.25');
end

function add_sum (body, source, initial)
  % A = SOURCE + Z, where Z is A of the iteration before.
  add_block ('simulink/Math Operations/Add', [body '/A']);
  add_block ('simulink/Discrete/Unit Delay', [body '/Z'], 'SampleTime', '-1', 'InitialCondition', initial);
  add_line (body, source, 'A/1');
  add_line (body, 'Z/1', 'A/2');
  add_line (body, 'A/1', 'Z/1');
end

function add_condition (body, source, limit)
  add_block ('simulink/Logic and Bit Operations/Compare To Constant', [body '/C'], 'relop', '<', 'const', limit);
  add_line (body, source, 'C/1');
  add_line (body, 'C/1', 'Loop/1');
end

function set_and_run (name, block, varargin)
  set_param (block, varargin{:});
  sim (name);
end

function yes = fails (command)
  yes = false;
  try, command (); catch, yes = true; end
end

function check_error (command, identifier)
  try
    command ();
  catch err
    assert (strcmp (err.identifier, identifier), err.message);
    return;
  end
  error ('test_ob_iterators:NoError', 'Expected %s', identifier);
end

function y = run_output (name)
  out = sim (name);
  y = out.yout;
end

function check_run (name, expected, compiled)
  modes = {'normal'};
  if compiled, modes = {'normal', 'accelerator'}; end
  for mode = modes
    set_param (name, 'SimulationMode', mode{1});
    out = sim (name);
    actual = double (out.yout);
    assert (isequal (size (actual), size (expected)));
    assert (max (abs (actual(:) - expected(:))) < 1e-12);
    if strcmp (mode{1}, 'accelerator'), assert (out.SimulationMetadata.Accelerated); end
  end
end

function name = new_model (octave)
  name = sprintf ('ob_loop_%d', round (rand () * 1e8));
  new_system (name);
  if octave
    set_param (name, 'Solver', 'ode4');
  else
    set_param (name, 'SolverType', 'Fixed-step', 'Solver', 'ode4', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
  set_param (name, 'FixedStep', '.25', 'StopTime', '2', 'SaveFormat', 'Array');
end

function remove_folder (folder)
  confirm_recursive_rmdir (false, 'local');
  rmdir (folder, 's');
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
