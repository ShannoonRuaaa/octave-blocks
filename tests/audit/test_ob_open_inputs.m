function test_ob_open_inputs ()
  % Inputs without a wire read zero, so a conditional subsystem with an open
  % control port never runs. An output without InitialOutput starts at the
  % constant or initial output that reaches it. Expected values follow from
  % those rules, not from either product.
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
  check_data (octave);
  check_controls (octave);
  check_merge (octave);
  check_sources (octave);
  check_constant_enable (octave);
  check_messages (octave);
  check_reset (octave);
  check_initial_width (octave);
  check_trigger_location (octave);
  disp ('Open inputs passed');
end

function check_data (octave)
  % One block with some or all of its data inputs open.
  t = (0:5).'/4;
  zero = 0 * t;
  cases = {'Math Operations/Gain', {'Gain', '3'}, [], zero
           'Math Operations/Add', {}, 2, t
           'Math Operations/Product', {}, 1, zero
           'Math Operations/Divide', {}, [], NaN * zero
           'Signal Routing/Mux', {'Inputs', '3'}, 2, [zero t zero]
           'Signal Routing/Switch', {'Threshold', '.4'}, [1 2], zero + t .* (t >= .4)
           'Discrete/Unit Delay', {'InitialCondition', '4', 'SampleTime', '-1'}, [], [4; zero(2:end)]
           'Discrete/Discrete-Time Integrator', {'InitialCondition', '4', 'SampleTime', '.25'}, [], 4 + zero
           'Continuous/Integrator', {'InitialCondition', '4'}, [], 4 + zero
           'Ports & Subsystems/Subsystem', {}, [], zero
           'Ports & Subsystems/Enabled Subsystem', {}, 2, zero};
  for k = 1:size (cases, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Clock', [name '/Time']);
    add_block (['simulink/' cases{k,1}], [name '/Block'], cases{k,2}{:});
    for port = cases{k,3}
      target = sprintf ('Block/%d', port);
      if ~isempty (strfind (cases{k,1}, 'Enabled')), target = 'Block/Enable'; end
      add_line (name, 'Time/1', target);
    end
    finish_model (name, 'Block/1');
    check_run (name, t, cases{k,4}, octave, any (k == [2 5 9]));
    clear cleanup;
  end
  % An open Outport, at the root and in a virtual subsystem.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Ports & Subsystems/Subsystem', [name '/Body']);
  delete_line ([name '/Body'], 'In1/1', 'Out1/1');
  finish_model (name, 'Body/1');
  add_block ('simulink/Sinks/Out1', [name '/Out2']);
  check_run (name, t, [zero zero], octave, false);
end

function check_controls (octave)
  % KIND, whether the output waits for the first hit of the data.
  kinds = {'Enabled Subsystem', true; 'Triggered Subsystem', false; 'Enabled and Triggered Subsystem', false
           'If Action Subsystem', true; 'Function-Call Subsystem', false};
  t = (0:5).'/4;
  for k = 1:size (kinds, 1)
    for body = {'gain', 'state', 'constant'}
      for initial = {'[]', '5'}
        for source = {'clock', 'offset'}
          name = new_model (octave);
          cleanup = onCleanup (@() close_system (name, 0));
          add_source (name, source{1});
          add_body (name, 'Body', kinds{k,1}, body{1}, initial{1});
          add_line (name, 'Data/1', 'Body/1');
          if strncmp (kinds{k,1}, 'Enabled and', 11)
            % One wired port is not enough.
            add_block ('simulink/Sources/Sine Wave', [name '/Wave'], 'Frequency', '9');
            add_line (name, 'Wave/1', 'Body/Trigger');
          end
          finish_model (name, 'Body/1');
          value = 0;
          if strcmp (initial{1}, '5'), value = 5; elseif strcmp (body{1}, 'constant'), value = 7; end
          expected = value + 0 * t;
          if kinds{k,2} && strcmp (source{1}, 'offset'), expected(1) = 0; end
          check_run (name, t, expected, octave, strcmp (source{1}, 'offset') && strcmp (body{1}, 'state') && initial{1}(1) == '5');
          clear cleanup;
        end
      end
    end
  end
  % An open reset port leaves the body running.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_source (name, 'clock');
  add_body (name, 'Body', 'Resettable Subsystem', 'gain', '5');
  add_line (name, 'Data/1', 'Body/1');
  finish_model (name, 'Body/1');
  check_run (name, t, 3 * t, octave, false);
end

function check_merge (octave)
  % An idle branch and an open input leave the other branch in charge.
  t = (0:5).'/4;
  for kind = {'Enabled Subsystem', 'If Action Subsystem'}
    for other = {'idle', 'open', 'ground'}
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      add_source (name, 'clock');
      add_block ('simulink/Discrete/Zero-Order Hold', [name '/Hold'], 'SampleTime', '.25');
      add_line (name, 'Data/1', 'Hold/1');
      add_block ('simulink/Math Operations/Bias', [name '/Level'], 'Bias', '-.4');
      add_line (name, 'Hold/1', 'Level/1');
      add_body (name, 'Wired', kind{1}, 'gain', '[]');
      add_line (name, 'Hold/1', 'Wired/1');
      if kind{1}(1) == 'I'
        add_block ('simulink/Ports & Subsystems/If', [name '/Choose'], 'ShowElse', 'off');
        add_line (name, 'Level/1', 'Choose/1'); add_line (name, 'Choose/1', 'Wired/Ifaction');
      else
        add_line (name, 'Level/1', 'Wired/Enable');
      end
      add_block ('simulink/Signal Routing/Merge', [name '/Merge'], 'InitialOutput', '8');
      add_line (name, 'Wired/1', 'Merge/2');
      if strcmp (other{1}, 'idle')
        add_body (name, 'Idle', kind{1}, 'constant', '6');
        add_line (name, 'Hold/1', 'Idle/1'); add_line (name, 'Idle/1', 'Merge/1');
      elseif strcmp (other{1}, 'ground')
        add_block ('simulink/Sources/Ground', [name '/Zero']); add_line (name, 'Zero/1', 'Merge/1');
      end
      finish_model (name, 'Merge/1');
      expected = 3 * t; expected(t < .4) = 8;
      check_run (name, t, expected, octave, true);
      clear cleanup;
    end
  end
end

function check_sources (octave)
  % What an Outport without InitialOutput shows before its body runs.
  t = (0:5).'/4;
  routes = {'direct', 7; 'subsystem', 7; 'tags', 7; 'join', [7 8]; 'split', 8; 'select', 8; 'nested', 5; 'merged', 6
            'gain', 0; 'mixed', [0 0]};
  after = {7, 7, 7, [7 8], 8, 8, 5, 6, 21, [7 7]};
  for k = 1:size (routes, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_source (name, 'clock');
    body = [name '/Body'];
    add_block ('simulink/Ports & Subsystems/Enabled Subsystem', body);
    delete_line (body, 'In1/1', 'Out1/1');
    value = '7';
    if any (strcmp (routes{k,1}, {'split', 'select'})), value = '[7 8]'; end
    add_block ('simulink/Sources/Constant', [body '/Seven'], 'Value', value);
    add_block ('simulink/Sources/Constant', [body '/Eight'], 'Value', '8');
    last = 'Route/1';
    switch routes{k,1}
      case 'direct', last = 'Seven/1';
      case 'subsystem'
        add_block ('simulink/Ports & Subsystems/Subsystem', [body '/Route']);
        add_line (body, 'Seven/1', 'Route/1');
      case 'tags'
        add_block ('simulink/Signal Routing/Goto', [body '/Send'], 'GotoTag', 'Q');
        add_block ('simulink/Signal Routing/From', [body '/Route'], 'GotoTag', 'Q');
        add_line (body, 'Seven/1', 'Send/1');
      case {'join', 'mixed'}
        add_block ('simulink/Signal Routing/Mux', [body '/Route'], 'Inputs', '2');
        add_line (body, 'Seven/1', 'Route/1');
        if strcmp (routes{k,1}, 'join'), add_line (body, 'Eight/1', 'Route/2');
        else
          add_block ('simulink/Math Operations/Gain', [body '/Same']);
          add_line (body, 'Seven/1', 'Same/1'); add_line (body, 'Same/1', 'Route/2');
        end
      case 'split'
        add_block ('simulink/Signal Routing/Demux', [body '/Route'], 'Outputs', '2');
        add_line (body, 'Seven/1', 'Route/1'); last = 'Route/2';
      case 'select'
        add_block ('simulink/Signal Routing/Selector', [body '/Route'], 'InputPortWidth', '2', 'Indices', '2');
        add_line (body, 'Seven/1', 'Route/1');
      case 'gain'
        add_block ('simulink/Math Operations/Gain', [body '/Route'], 'Gain', '3');
        add_line (body, 'Seven/1', 'Route/1');
      case 'nested'
        add_body (body, 'Route', 'Enabled Subsystem', 'gain', '5');
      case 'merged'
        add_body (body, 'First', 'Enabled Subsystem', 'gain', '1');
        add_body (body, 'Second', 'Enabled Subsystem', 'gain', '2');
        add_block ('simulink/Signal Routing/Merge', [body '/Route'], 'InitialOutput', '6');
        add_line (body, 'First/1', 'Route/1'); add_line (body, 'Second/1', 'Route/2');
    end
    add_line (body, last, 'Out1/1');
    add_block ('simulink/Discrete/Zero-Order Hold', [name '/Hold'], 'SampleTime', '.25');
    add_block ('simulink/Math Operations/Bias', [name '/Level'], 'Bias', '-.4');
    add_line (name, 'Data/1', 'Hold/1'); add_line (name, 'Hold/1', 'Level/1');
    add_line (name, 'Data/1', 'Body/1'); add_line (name, 'Level/1', 'Body/Enable');
    finish_model (name, 'Body/1');
    expected = repmat (after{k}, numel (t), 1);
    expected(t < .4,:) = repmat (routes{k,2}, sum (t < .4), 1);
    check_run (name, t, expected, octave, any (k == [4 7]));
    clear cleanup;
  end
end

function check_constant_enable (octave)
  % A body that is always enabled still starts with the clock of its data.
  t = (0:5).'/4;
  for level = [0 1]
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_source (name, 'offset');
    add_body (name, 'Body', 'Enabled Subsystem', 'constant', '5');
    add_block ('simulink/Sources/Constant', [name '/On'], 'Value', sprintf ('%d', level));
    add_line (name, 'Data/1', 'Body/1'); add_line (name, 'On/1', 'Body/Enable');
    finish_model (name, 'Body/1');
    expected = 5 + 2 * level + 0 * t; expected(1) = 0;
    check_run (name, t, expected, octave, false);
    clear cleanup;
  end
end

function check_messages (octave)
  % UnconnectedInputMsg decides. An open action port is never reported.
  kinds = {'Math Operations/Gain', true; 'Ports & Subsystems/Triggered Subsystem', true
           'Ports & Subsystems/Function-Call Subsystem', true; 'Ports & Subsystems/If Action Subsystem', false};
  for k = 1:size (kinds, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_source (name, 'clock');
    add_block (['simulink/' kinds{k,1}], [name '/Block']);
    if k > 1, add_line (name, 'Data/1', 'Block/1'); end
    finish_model (name, 'Block/1');
    set_run (name, 0:.25:1, octave);
    for choice = {'none', 'warning', 'error'}
      set_param (name, 'UnconnectedInputMsg', choice{1});
      failed = false;
      try
        text = evalc ('sim (name);');
      catch err
        failed = true; text = err.message;
        assert (~isempty (strfind (err.identifier, 'InputNotConnected')));
      end
      reported = ~isempty (strfind (text, 'not connected'));
      assert (failed == (kinds{k,2} && strcmp (choice{1}, 'error')));
      assert (reported == (kinds{k,2} && ~strcmp (choice{1}, 'none')));
    end
    clear cleanup;
  end
  if ~octave, return; end
  check_saved ();
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  assert (strcmp (get_param (name, 'UnconnectedInputMsg'), 'none'));
  try
    set_param (name, 'UnconnectedInputMsg', 'sometimes');
    error ('test_ob_open_inputs:NoError', 'accepted');
  catch err
    assert (strcmp (err.identifier, 'ob_simulink:InvalidParameter'));
  end
end

function check_saved ()
  % The zeros belong to the run, not to the diagram: they are gone after
  % loading, and a port that is wired later works.
  folder = tempname ();
  mkdir (folder);
  remove = onCleanup (@() remove_folder (folder));
  file = fullfile (folder, 'audit_open_saved.mat');
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  add_source (name, 'clock');
  add_body (name, 'Body', 'If Action Subsystem', 'gain', '5');
  add_block ('simulink/Signal Routing/Merge', [name '/Merge'], 'InitialOutput', '8');
  add_line (name, 'Data/1', 'Body/1'); add_line (name, 'Body/1', 'Merge/1');
  finish_model (name, 'Merge/1');
  t = (0:4).'/4;
  set_run (name, t, true);
  out = sim (name);
  assert (isequal (out.yout, 8 + 0 * t));
  blocks = sort (find_system (name));
  [model, config, options] = ob_simulink ('get_model', name);
  ob_save_model (file, model, config, options);
  clear cleanup;
  load_system (file);
  name = 'audit_open_saved';
  cleanup = onCleanup (@() close_system (name, 0));
  assert (isequal (strrep (sort (find_system (name)), 'audit_open_saved', 'audit_open_inputs'), blocks));
  set_param (name, 'UnconnectedInputMsg', 'none');
  add_block ('simulink/Ports & Subsystems/If', [name '/Choose'], 'IfExpression', 'u1 > .4', 'ShowElse', 'off');
  add_line (name, 'Data/1', 'Choose/1'); add_line (name, 'Choose/1', 'Body/Ifaction');
  set_run (name, t, true);
  out = sim (name);
  expected = 3 * t; expected(t < .4) = 8;
  assert (max (abs (out.yout - expected)) < 1e-12);
end

function check_reset (octave)
  % An output cannot reset to a missing initial output. Triggered and
  % resettable subsystems ignore the setting.
  kinds = {'Enabled Subsystem', true; 'Enabled and Triggered Subsystem', true; 'If Action Subsystem', true
           'Function-Call Subsystem', true; 'Triggered Subsystem', false; 'Resettable Subsystem', false};
  for k = 1:size (kinds, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_source (name, 'clock');
    add_body (name, 'Body', kinds{k,1}, 'constant', '[]');
    set_param ([name '/Body/Out1'], 'OutputWhenDisabled', 'reset');
    add_line (name, 'Data/1', 'Body/1');
    finish_model (name, 'Body/1');
    set_run (name, 0:.25:1, octave);
    failed = false;
    try
      sim (name);
    catch err
      failed = true;
      if octave, assert (strcmp (err.identifier, 'ob_simulink:InvalidParameter')); end
    end
    assert (failed == kinds{k,2});
    clear cleanup;
  end
end

function check_initial_width (octave)
  % A vector InitialOutput needs an output of the same width.
  for width = {'1', '[1 1]', '[1 1 1]'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_source (name, 'clock');
    add_block ('simulink/Math Operations/Gain', [name '/Wide'], 'Gain', width{1});
    add_line (name, 'Data/1', 'Wide/1');
    add_body (name, 'Body', 'Enabled Subsystem', 'gain', '[5;6;7]');
    add_line (name, 'Wide/1', 'Body/1');
    finish_model (name, 'Body/1');
    failed = false;
    try
      check_run (name, (0:4).'/4, repmat ([5 6 7], 5, 1), octave, false);
    catch
      failed = true;
    end
    assert (failed == ~strcmp (width{1}, '[1 1 1]'));
    clear cleanup;
  end
end

function check_trigger_location (octave)
  % The Trigger port alone decides whether trigger edges are located.
  for trigger = {'on', 'off'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_source (name, 'clock');
    body = [name '/Body'];
    add_block ('simulink/Ports & Subsystems/Enabled and Triggered Subsystem', body);
    set_param ([body '/Enable'], 'ZeroCross', 'off');
    set_param ([body '/Trigger'], 'ZeroCross', trigger{1});
    add_block ('simulink/Sources/Constant', [name '/On']);
    add_block ('simulink/Math Operations/Bias', [name '/Edge'], 'Bias', '-.53');
    add_line (name, 'Data/1', 'Body/1'); add_line (name, 'Data/1', 'Edge/1');
    add_line (name, 'On/1', 'Body/Enable'); add_line (name, 'Edge/1', 'Body/Trigger');
    finish_model (name, 'Body/1');
    if ~octave, set_param (name, 'SolverType', 'Variable-step', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on'); end
    set_param (name, 'Solver', 'ode45', 'StopTime', '1', 'SaveFormat', 'Array', ...
               'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', '0:.25:1');
    out = sim (name);
    assert (all (out.yout(1:3) == 0));
    located = max (abs (out.yout(4:5) - .53)) < 1e-6;
    assert (located == strcmp (trigger{1}, 'on'));
    clear cleanup;
  end
end

function add_source (name, kind)
  if strcmp (kind, 'clock'), add_block ('simulink/Sources/Clock', [name '/Data']);
  else
    add_block ('simulink/Sources/Repeating Sequence Stair', [name '/Data'], 'OutValues', '[1 -1 2 5]', 'tsamp', '[.5 .25]');
  end
end

function add_body (name, id, kind, content, initial)
  body = [name '/' id];
  add_block (['simulink/Ports & Subsystems/' kind], body);
  set_param ([body '/Out1'], 'InitialOutput', initial);
  delete_line (body, 'In1/1', 'Out1/1');
  switch content
    case 'constant', add_block ('simulink/Sources/Constant', [body '/Work'], 'Value', '7');
    case 'gain', add_block ('simulink/Math Operations/Gain', [body '/Work'], 'Gain', '3');
    case 'state', add_block ('simulink/Discrete/Unit Delay', [body '/Work'], 'SampleTime', '-1', 'InitialCondition', '4');
  end
  if ~strcmp (content, 'constant'), add_line (body, 'In1/1', 'Work/1'); end
  add_line (body, 'Work/1', 'Out1/1');
end

function name = new_model (octave)
  name = 'audit_open_inputs';
  new_system (name);
  set_param (name, 'UnconnectedInputMsg', 'none');
end

function finish_model (name, source)
  add_block ('simulink/Sinks/Out1', [name '/Out1']);
  add_line (name, source, 'Out1/1');
end

function set_run (name, t, octave)
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
  set_param (name, 'Solver', 'ode4', 'FixedStep', '.25', 'StopTime', sprintf ('%.17g', t(end)), 'SaveFormat', 'Array');
end

function check_run (name, t, expected, octave, compiled)
  set_run (name, t, octave);
  modes = {'normal'};
  if octave && compiled, modes = {'normal', 'accelerator'}; end
  for mode = modes
    set_param (name, 'SimulationMode', mode{1});
    out = sim (name);
    actual = out.yout;
    if ndims (actual) == 3, actual = reshape (actual, [], numel (t)).'; end
    assert (isequal (size (actual), size (expected)));
    assert (isequal (isnan (actual), isnan (expected)));
    assert (all (isnan (expected(:)) | abs (actual(:) - expected(:)) < 1e-12));
    if strcmp (mode{1}, 'accelerator'), assert (out.SimulationMetadata.Accelerated); end
  end
  if ~(octave && compiled), return; end
  % The model behind the diagram has the same wires, also in generated C.
  [model, config, options] = ob_simulink ('get_model', name);
  result = ob_run (model, t.', options);
  port = find (strcmp ({model.blocks.type}, 'Outport'));
  values = result.values(:,port);
  actual = cell2mat (cellfun (@(v) reshape (v, 1, []), values, 'UniformOutput', false));
  assert (max (abs (actual(:) - expected(:))) < 1e-12);
  folder = tempname ();
  mkdir (folder);
  remove = onCleanup (@() remove_folder (folder));
  source = fullfile (folder, 'open.c');
  binary = fullfile (folder, 'open.exe');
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

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
