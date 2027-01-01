function test_ob_start_time ()
  % Sample times count from zero whatever StartTime is, a block outputs zero
  % before its own first hit, and inherited states find their clock. Expected
  % values are stepped by hand from those rules, not taken from either product.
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
  rates = [.5 0; .5 .125; .75 .5];
  starts = [0 .5 1.25 -.625];
  for k = 1:size (rates, 1)
    for start = starts
      check_blocks (rates(k,:), start, octave);
    end
  end
  for start = starts
    check_transfer (start, octave);
    check_initial_output (start, octave);
  end
  check_constant (octave);
  check_continuous (octave);
  check_solver_steps (octave);
  check_reset_edges (octave);
  disp ('Start time passed');
end

function check_blocks (rate, start, octave)
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  text = mat2str (rate);
  add_block ('simulink/Sources/Clock', [name '/Time']);
  add_block ('simulink/Discrete/Zero-Order Hold', [name '/Hold'], 'SampleTime', text);
  add_line (name, 'Time/1', 'Hold/1');
  blocks = {'simulink/Discrete/Unit Delay', {'SampleTime', text, 'InitialCondition', '9'}
            'simulink/Discrete/Unit Delay', {'SampleTime', '-1', 'InitialCondition', '9'}
            'simulink/Math Operations/Bias', {'Bias', '3'}
            'simulink/Discrete/Discrete Transfer Fcn', {'Numerator', '[1]', 'Denominator', '[1 .5]', 'SampleTime', '-1'}
            'simulink/Discrete/Discrete State-Space', {'A', '.5', 'B', '1', 'C', '1', 'D', '0', 'InitialCondition', '3', 'SampleTime', '-1'}};
  add_block ('simulink/Sinks/Out1', [name '/Out1']);
  add_line (name, 'Hold/1', 'Out1/1');
  for k = 1:size (blocks, 1)
    label = sprintf ('Block%d', k);
    add_block (blocks{k,1}, [name '/' label], blocks{k,2}{:});
    add_line (name, 'Hold/1', [label '/1']);
    add_block ('simulink/Sinks/Out1', sprintf ('%s/Out%d', name, k + 1));
    add_line (name, [label '/1'], sprintf ('Out%d/1', k + 1));
  end
  add_block ('simulink/Sinks/To Workspace', [name '/Log'], 'VariableName', 'logged', 'SaveFormat', 'Timeseries');
  add_line (name, 'Hold/1', 'Log/1');

  t = start + (0:28).'/8;
  hits = (ceil ((start - rate(2)) / rate(1)):floor ((t(end) - rate(2)) / rate(1))).' * rate(1) + rate(2);
  samples = zeros (numel (hits), 6);
  delay = 9; filter = 0; state = 3;
  for k = 1:numel (hits)
    samples(k,:) = [hits(k) delay delay hits(k)+3 filter state];
    delay = hits(k); filter = hits(k) - .5*filter; state = .5*state + hits(k);
  end
  expected = zeros (numel (t), 6);
  for k = 1:numel (hits), expected(t >= hits(k),:) = repmat (samples(k,:), sum (t >= hits(k)), 1); end
  modes = {'normal'};
  if octave, modes = {'normal', 'accelerator'}; end
  for solver = {'ode4', 'ode45'}
    for mode = modes
      set_solver (name, solver{1}, start, t, octave);
      set_param (name, 'SimulationMode', mode{1});
      out = sim (name);
      assert (isequal (size (out.yout), size (expected)));
      assert (isequal (size (out.yout), size (expected)));
      assert (max (abs (out.yout(:) - expected(:))) < 1e-12);
      assert (max (abs (out.logged.Time(:) - hits)) < 1e-12);
      assert (max (abs (out.logged.Data(:) - hits)) < 1e-12);
    end
  end
  if octave
    set_solver (name, 'ode4', start, t, octave);
    check_model (name, t, expected, start == 1.25);
  end
  clear cleanup;
end

function check_transfer (start, octave)
  % A slow-to-fast transfer starts at the first hit of its output rate.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Clock', [name '/Time']);
  add_block ('simulink/Discrete/Zero-Order Hold', [name '/Hold'], 'SampleTime', '.75');
  add_block ('simulink/Signal Attributes/Rate Transition', [name '/Transfer'], ...
             'InitialCondition', '9', 'OutPortSampleTime', '.25');
  if octave, set_param ([name '/Transfer'], 'OctaveInputSampleTime', 'auto'); end
  add_block ('simulink/Sinks/Out1', [name '/Out1']);
  add_line (name, 'Time/1', 'Hold/1'); add_line (name, 'Hold/1', 'Transfer/1'); add_line (name, 'Transfer/1', 'Out1/1');
  t = start + (0:28).'/8;
  slow = ceil (start / .75) * .75;
  latest = floor (t / .75) * .75;
  expected = latest - .75;
  expected(latest - .75 < slow) = 9;
  expected(t < ceil (start / .25) * .25) = 0;
  set_solver (name, 'ode4', start, t, octave);
  out = sim (name);
  assert (max (abs (out.yout - expected)) < 1e-12);
  clear cleanup;
end

function check_initial_output (start, octave)
  % The Outport's InitialOutput appears at the first hit of the control, not
  % at the start, and holds until the subsystem first runs.
  lib = 'simulink/Ports & Subsystems/';
  for kind = {'enabled', 'action', 'call'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    rate = [.5 .125];
    add_block ('simulink/Sources/Clock', [name '/Time']);
    add_block ('simulink/Sources/Constant', [name '/Five'], 'Value', '5');
    add_block ('simulink/Sinks/Out1', [name '/Out1']);
    turn = start + 1.5;
    if ~strcmp (kind{1}, 'call')
      add_block ('simulink/Discrete/Zero-Order Hold', [name '/Hold'], 'SampleTime', mat2str (rate));
      add_line (name, 'Time/1', 'Hold/1');
    end
    switch kind{1}
      case 'enabled'
        add_block ([lib 'Enabled Subsystem'], [name '/Body']);
        add_block ('simulink/Math Operations/Bias', [name '/Shift'], 'Bias', sprintf ('%.17g', -turn));
        add_line (name, 'Hold/1', 'Shift/1');
        add_line (name, 'Shift/1', 'Body/Enable');
      case 'action'
        add_block ([lib 'If'], [name '/If'], 'IfExpression', sprintf ('u1 > %.17g', turn), 'ShowElse', 'off');
        add_block ([lib 'If Action Subsystem'], [name '/Body']);
        add_line (name, 'Hold/1', 'If/1');
        add_line (name, 'If/1', 'Body/Ifaction');
      case 'call'
        add_block ([lib 'Function-Call Generator'], [name '/Caller'], 'SampleTime', mat2str (rate));
        add_block ([lib 'Function-Call Subsystem'], [name '/Body']);
        add_line (name, 'Caller/1', 'Body/Trigger');
        turn = -Inf;
    end
    set_param ([name '/Body/Out1'], 'InitialOutput', '3');
    add_line (name, 'Five/1', 'Body/1');
    add_line (name, 'Body/1', 'Out1/1');
    t = start + (0:28).'/8;
    hit = floor ((t - rate(2)) / rate(1)) * rate(1) + rate(2);
    expected = 3 * ones (size (t));
    expected(hit > turn) = 5;
    expected(hit < start) = 0;
    set_solver (name, 'ode4', start, t, octave);
    out = sim (name);
    assert (max (abs (out.yout - expected)) < 1e-12);
    if octave, check_model (name, t, expected, start == 1.25); end
    clear cleanup;
  end
end

function check_model (name, t, expected, export)
  % The model behind the diagram gives the result of sim by itself and in C.
  [model, config, options] = ob_simulink ('get_model', name);
  assert (config(1:3), [t(1) t(end) .125]);
  ports = strcmp ({model.blocks.type}, 'Outport');
  result = ob_run (model, t.', options);
  actual = cell2mat (result.values(:,ports));
  assert (max (abs (actual(:) - expected(:))) < 1e-12);
  if ~export, return; end
  folder = tempname ();
  mkdir (folder);
  remove = onCleanup (@() remove_folder (folder));
  source = fullfile (folder, 'late.c');
  binary = fullfile (folder, 'late.exe');
  ob_codegen (model, source, config, options, struct ('standalone', true));
  [status, text] = system (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE "%s" -lm -o "%s"', source, binary));
  assert (status == 0, text);
  [status, text] = system (['"' binary '"']);
  assert (status == 0);
  lines = strsplit (strtrim (text), sprintf ('\n'));
  lines = lines(~cellfun (@isempty, regexp (lines, '^[-+0-9.]')));
  values = str2num (strjoin (lines, ';'));
  assert (size (values, 1) == numel (t));
  for k = 1:size (expected, 2)
    column = max (abs (values - repmat (expected(:,k), 1, size (values, 2))), [], 1);
    assert (any (column < 1e-9));
  end
end

function remove_folder (folder)
  confirm_recursive_rmdir (false, 'local');
  rmdir (folder, 's');
end

function check_reset_edges (octave)
  % The control is evaluated at its own hits and at those of the body. When it
  % is zero for one of these between two signs, there is one edge, whatever
  % the solver step is. A faster body sees the zero twice, so two edges.
  signs = [-1 -1 0 1 1 1 0 0 1 0 -1 -1];
  kinds = {'rising', 'falling', 'either'};
  for j = 0:5
    k = mod (j, 3) + 1;
    fast = j > 2;
    period = '.25';
    if fast, period = '.125'; end
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Constant', [name '/One'], 'Value', '1');
    add_block ('simulink/Sources/Repeating Sequence Stair', [name '/Signs'], 'OutValues', mat2str (signs), 'tsamp', '.25');
    add_block ('simulink/Ports & Subsystems/Resettable Subsystem', [name '/Body']);
    set_param ([name '/Body/Reset'], 'ResetTriggerType', kinds{k});
    delete_line ([name '/Body'], 'In1/1', 'Out1/1');
    add_block ('simulink/Math Operations/Add', [name '/Body/Sum']);
    add_block ('simulink/Discrete/Unit Delay', [name '/Body/Count'], 'SampleTime', period);
    add_line ([name '/Body'], 'In1/1', 'Sum/1'); add_line ([name '/Body'], 'Sum/1', 'Count/1');
    add_line ([name '/Body'], 'Count/1', 'Sum/2'); add_line ([name '/Body'], 'Count/1', 'Out1/1');
    add_block ('simulink/Sinks/Out1', [name '/Out1']);
    add_line (name, 'One/1', 'Body/1'); add_line (name, 'Signs/1', 'Body/Reset'); add_line (name, 'Body/1', 'Out1/1');
    t = (0:22).'/8;
    expected = zeros (size (t));
    count = 0; last = [false false];
    for n = 1:numel (t)
      hit = mod (n, 2) == 1;
      if (hit || fast) && n > 1
        before = signs(ceil ((n - 1)/2)); now = signs(ceil (n/2));
        if ~fast, before = signs((n - 1)/2); end
        edge = [before < 0 && now >= 0 || before == 0 && now > 0, before > 0 && now <= 0 || before == 0 && now < 0];
        active = edge & ~last & [k ~= 2, k ~= 1];
        if any (active), count = 0; end
        last = edge;
      end
      if hit || fast, held = count; count = count + 1; end
      expected(n) = held;
    end
    set_solver (name, 'ode4', 0, t, octave);
    out = sim (name);
    assert (max (abs (out.yout - expected)) < 1e-12);
    if octave, check_reload (name, expected); end
    clear cleanup;
  end
end

function check_reload (name, expected)
  % The block that finds the edges is in the saved model, but not in the
  % diagram that load_system opens.
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup = onCleanup (@() close_system (copy, 0));
  assert (isequal (sort (strrep (find_system (copy), copy, '')), sort (strrep (find_system (name), name, ''))));
  assert (strcmp (get_param ([copy '/Body/Reset'], 'ResetTriggerType'), get_param ([name '/Body/Reset'], 'ResetTriggerType')));
  out = sim (copy, 'SaveFormat', 'Array');
  assert (max (abs (out.yout - expected)) < 1e-12);
end

function check_constant (octave)
  % A state with a constant input runs at the clock of the block it feeds.
  for offset = [0 .125]
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Clock', [name '/Time']);
    add_block ('simulink/Sources/Constant', [name '/Two'], 'Value', '2');
    add_block ('simulink/Discrete/Zero-Order Hold', [name '/Hold'], 'SampleTime', mat2str ([.5 offset]));
    add_block ('simulink/Discrete/Discrete Transfer Fcn', [name '/Filter'], ...
               'Numerator', '[1]', 'Denominator', '[1 .5]', 'SampleTime', '-1');
    add_block ('simulink/Discrete/Unit Delay', [name '/Delay'], 'SampleTime', '-1', 'InitialCondition', '7');
    add_block ('simulink/Math Operations/Add', [name '/Sum']);
    add_block ('simulink/Sinks/Out1', [name '/Out1']);
    add_line (name, 'Time/1', 'Hold/1'); add_line (name, 'Two/1', 'Filter/1'); add_line (name, 'Filter/1', 'Delay/1');
    add_line (name, 'Delay/1', 'Sum/1'); add_line (name, 'Hold/1', 'Sum/2'); add_line (name, 'Sum/1', 'Out1/1');
    t = (0:24).'/8;
    expected = zeros (size (t));
    filter = 0; delay = 7;
    for hit = offset:.5:3
      expected(t >= hit) = delay + hit;
      delay = filter; filter = 2 - .5*filter;
    end
    for solver = {'ode4', 'ode45'}
      set_solver (name, solver{1}, 0, t, octave);
      out = sim (name);
      assert (max (abs (out.yout - expected)) < 1e-12);
    end
    clear cleanup;
  end
end

function check_continuous (octave)
  % Under a variable-step solver an inherited state of a continuous signal
  % runs at the common period of the model, not at the requested outputs.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Sine Wave', [name '/Sine'], 'Frequency', '2');
  add_block ('simulink/Math Operations/Abs', [name '/Abs']);
  add_block ('simulink/Discrete/Zero-Order Hold', [name '/Hold'], 'SampleTime', '.25');
  add_block ('simulink/Sinks/Terminator', [name '/End']);
  add_block ('simulink/Discrete/Discrete Transfer Fcn', [name '/Filter'], ...
             'Numerator', '[1]', 'Denominator', '[1 .5]', 'SampleTime', '-1');
  add_block ('simulink/Discrete/Unit Delay', [name '/Delay'], 'SampleTime', '-1', 'InitialCondition', '4');
  add_block ('simulink/Sinks/Out1', [name '/Out1']);
  add_block ('simulink/Sinks/Out1', [name '/Out2']);
  add_line (name, 'Sine/1', 'Abs/1'); add_line (name, 'Sine/1', 'Hold/1'); add_line (name, 'Hold/1', 'End/1');
  add_line (name, 'Abs/1', 'Filter/1'); add_line (name, 'Abs/1', 'Delay/1');
  add_line (name, 'Filter/1', 'Out1/1'); add_line (name, 'Delay/1', 'Out2/1');
  t = (0:24).'/8;
  expected = zeros (numel (t), 2);
  filter = 0; delay = 4;
  for hit = 0:.25:3
    expected(t >= hit,:) = repmat ([filter delay], sum (t >= hit), 1);
    delay = abs (sin (2*hit)); filter = delay - .5*filter;
  end
  set_solver (name, 'ode45', 0, t, octave);
  out = sim (name);
  assert (max (abs (out.yout(:) - expected(:))) < 1e-12);
  clear cleanup;
end

function check_solver_steps (octave)
  % The default output times include the hits of the clock.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Clock', [name '/Time']);
  add_block ('simulink/Discrete/Zero-Order Hold', [name '/Hold'], 'SampleTime', '.5');
  add_block ('simulink/Sinks/Out1', [name '/Out1']);
  add_line (name, 'Time/1', 'Hold/1'); add_line (name, 'Hold/1', 'Out1/1');
  set_param (name, 'StartTime', '1.25', 'StopTime', '3');
  if octave, set_param (name, 'Solver', 'ode45');
  else, set_param (name, 'SolverType', 'Variable-step', 'Solver', 'ode45'); end
  out = sim (name);
  hits = ismember (out.tout, 1.5:.5:3);
  assert (sum (hits) == 4 && out.tout(1) == 1.25 && out.yout(1) == 0);
  assert (max (abs (out.yout(hits) - out.tout(hits))) < 1e-12);
  clear cleanup;
end

function name = new_model (octave)
  name = 'audit_start_time';
  new_system (name);
  set_param (name, 'SaveFormat', 'Array');
  if ~octave
    set_param (name, 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
end

function set_solver (name, solver, start, t, octave)
  if ~octave
    kind = 'Fixed-step';
    if strcmp (solver, 'ode45'), kind = 'Variable-step'; end
    set_param (name, 'SolverType', kind);
  end
  set_param (name, 'Solver', solver, 'StartTime', sprintf ('%.17g', start), 'StopTime', sprintf ('%.17g', t(end)));
  if strcmp (solver, 'ode4')
    set_param (name, 'FixedStep', '.125');
  else
    set_param (name, 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', mat2str (t.', 17));
  end
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
