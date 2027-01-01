function test_ob_vector_states ()
  % Widths of states, Bias and elementwise blocks: a scalar takes the width
  % of the vector that it meets, and a row pairs with a column element by
  % element. Expected values are stepped by hand from those rules, not taken
  % from either product.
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
  check_bias (octave);
  check_mux (octave);
  check_bodies (octave);
  check_refusals (octave);
  disp ('Vector states passed');
end

function check_states (octave)
  % A vector initial condition with a scalar input, and the reverse.
  states = {'simulink/Discrete/Unit Delay', {'SampleTime', '.25'}, 'delay'
            'simulink/Discrete/Memory', {}, 'delay'
            'simulink/Discrete/Delay', {'DelayLength', '1', 'SampleTime', '.25'}, 'delay'
            'simulink/Discrete/Discrete-Time Integrator', {'SampleTime', '.25'}, 'sum'
            'simulink/Continuous/Integrator', {}, 'ramp'};
  sizes = {'1', '[1 2 3]', [1 2 3]; '1', '[1;2;3]', [1 2 3]; '1', 'int8([1 2 3])', [1 2 3]
           '[1 2 3]', '7', [7 7 7]; '[1;2;3]', '[4 5 6]', [4 5 6]; '[1 2 3]', '[4;5;6]', [4 5 6]};
  t = (0:8).'/4;
  for k = 1:size (states, 1)
    for j = 1:size (sizes, 1)
      if strcmp (states{k,3}, 'ramp') && j == 3, continue; end
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      add_block ('simulink/Sources/Clock', [name '/Time']);
      add_block ('simulink/Math Operations/Gain', [name '/Scale'], 'Gain', sizes{j,1});
      add_block (states{k,1}, [name '/State'], 'InitialCondition', sizes{j,2}, states{k,2}{:});
      add_block ('simulink/Math Operations/Gain', [name '/Double'], 'Gain', '2');
      add_line (name, 'Time/1', 'Scale/1'); add_line (name, 'Scale/1', 'State/1');
      add_line (name, 'State/1', 'Double/1');
      finish_model (name, 'Double/1');
      scale = reshape (str2num (sizes{j,1}), 1, []) .* ones (1, 3);
      expected = zeros (numel (t), 3);
      switch states{k,3}
        case 'delay', expected(1,:) = sizes{j,3}; expected(2:end,:) = t(1:end-1) * scale;
        case 'sum', expected = repmat (sizes{j,3}, numel (t), 1) + [0; cumsum(t(1:end-1))] / 4 * scale;
        case 'ramp', expected = repmat (sizes{j,3}, numel (t), 1) + t.^2 / 2 * scale;
      end
      % Only a Delay keeps the orientation of its initial condition, which
      % Simulink shows in the layout of a logged signal, not in its values.
      check_run (name, t, 2 * expected, octave, j == 1);
      clear cleanup;
    end
  end
end

function check_bias (octave)
  cases = {'1', '[10 20 30]'; '1', '[10;20;30]'; '[1 2 3]', '[10;20;30]'; '[1;2;3]', '[10 20 30]'
           '[1 2 3]', '5'; '1', 'int8([10 20 30])'; '1', '[true false true]'};
  t = (0:8).'/4;
  for k = 1:size (cases, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Clock', [name '/Time']);
    add_block ('simulink/Math Operations/Gain', [name '/Scale'], 'Gain', cases{k,1});
    add_block ('simulink/Math Operations/Bias', [name '/Shift'], 'Bias', cases{k,2});
    add_line (name, 'Time/1', 'Scale/1'); add_line (name, 'Scale/1', 'Shift/1');
    finish_model (name, 'Shift/1');
    scale = reshape (str2num (cases{k,1}), 1, []) .* ones (1, 3);
    bias = double (reshape (eval (cases{k,2}), 1, [])) .* ones (1, 3);
    check_run (name, t, t * scale + repmat (bias, numel (t), 1), octave, k == 1);
    clear cleanup;
  end
end

function check_mux (octave)
  % Mux output meets row and column parameters of several blocks.
  t = (0:8).'/4;
  u = [t 3*ones(size (t))];
  for shape = {'[10 100]', '[10;100]'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Clock', [name '/Time']);
    add_block ('simulink/Sources/Constant', [name '/Three'], 'Value', '3');
    add_block ('simulink/Signal Routing/Mux', [name '/Join'], 'Inputs', '2');
    add_line (name, 'Time/1', 'Join/1'); add_line (name, 'Three/1', 'Join/2');
    add_block ('simulink/Math Operations/Gain', [name '/Scale'], 'Gain', shape{1});
    add_line (name, 'Join/1', 'Scale/1');
    add_block ('simulink/Sources/Constant', [name '/Pair'], 'Value', shape{1});
    add_block ('simulink/Math Operations/Add', [name '/Sum']);
    add_line (name, 'Scale/1', 'Sum/1'); add_line (name, 'Pair/1', 'Sum/2');
    add_block ('simulink/Math Operations/Product', [name '/Times']);
    add_line (name, 'Pair/1', 'Times/1'); add_line (name, 'Sum/1', 'Times/2');
    % The width reaches a second Mux behind the state.
    add_block ('simulink/Discrete/Unit Delay', [name '/Last'], 'SampleTime', '.25', 'InitialCondition', '9');
    add_line (name, 'Times/1', 'Last/1');
    add_block ('simulink/Signal Routing/Mux', [name '/All'], 'Inputs', '2');
    add_line (name, 'Last/1', 'All/1'); add_line (name, 'Time/1', 'All/2');
    finish_model (name, 'All/1');
    pair = repmat ([10 100], numel (t), 1);
    value = (u .* pair + pair) .* pair;
    check_run (name, t, [[9 9; value(1:end-1,:)] t], octave, true);
    clear cleanup;
  end
end

function check_bodies (octave)
  % The width of a state inside a conditional body reaches its output.
  lib = 'simulink/Ports & Subsystems/';
  t = (0:8).'/4;
  for kind = {'Enabled Subsystem', 'Triggered Subsystem', 'Atomic Subsystem', 'Subsystem'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Clock', [name '/Time']);
    add_block ('simulink/Discrete/Zero-Order Hold', [name '/Hold'], 'SampleTime', '.25');
    add_line (name, 'Time/1', 'Hold/1');
    add_block ([lib kind{1}], [name '/Body']);
    delete_line ([name '/Body'], 'In1/1', 'Out1/1');
    add_block ('simulink/Discrete/Unit Delay', [name '/Body/State'], 'InitialCondition', '[1 2 3]', 'SampleTime', '-1');
    add_line ([name '/Body'], 'In1/1', 'State/1'); add_line ([name '/Body'], 'State/1', 'Out1/1');
    add_line (name, 'Hold/1', 'Body/1');
    active = true (size (t));
    if any (strcmp (kind{1}, {'Enabled Subsystem', 'Triggered Subsystem'}))
      add_block ('simulink/Math Operations/Bias', [name '/Control'], 'Bias', '-.875');
      add_line (name, 'Hold/1', 'Control/1');
      active = t > .875;
      port = '/Enable';
      if kind{1}(1) == 'T', port = '/Trigger'; active = t == 1; end
      add_line (name, 'Control/1', ['Body' port]);
    end
    finish_model (name, 'Body/1');
    state = [1 2 3]; held = [0 0 0]; expected = zeros (numel (t), 3);
    for k = 1:numel (t)
      if active(k), held = state; state = t(k) * [1 1 1]; end
      expected(k,:) = held;
    end
    check_run (name, t, expected, octave, kind{1}(1) == 'E');
    clear cleanup;
  end
end

function check_refusals (octave)
  bad = {'[1 2 3]', 'simulink/Discrete/Unit Delay', {'InitialCondition', '[1 2]'}
         '[1 2 3]', 'simulink/Discrete/Discrete-Time Integrator', {'InitialCondition', '[1 2]', 'SampleTime', '.25'}
         '[1 2 3]', 'simulink/Discrete/Delay', {'DelayLength', '2', 'InitialCondition', '[1 2]', 'SampleTime', '.25'}
         '[1 2 3]', 'simulink/Math Operations/Bias', {'Bias', '[1 2]'}
         '[1 2 3]', 'simulink/Math Operations/Gain', {'Gain', '[1 2]'}
         '1', 'simulink/Math Operations/Bias', {'Bias', '[1 NaN]'}
         '1', 'simulink/Math Operations/Bias', {'Bias', '[]'}};
  for k = 1:size (bad, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Clock', [name '/Time']);
    add_block ('simulink/Math Operations/Gain', [name '/Scale'], 'Gain', bad{k,1});
    failed = false;
    identifier = '';
    try
      add_block (bad{k,2}, [name '/Block'], bad{k,3}{:});
      add_line (name, 'Time/1', 'Scale/1'); add_line (name, 'Scale/1', 'Block/1');
      finish_model (name, 'Block/1');
      set_run (name, (0:4).'/4, octave);
      sim (name);
    catch err
      failed = true;
      identifier = err.identifier;
    end
    assert (failed);
    if octave, assert (strncmp (identifier, 'ob_', 3), identifier); end
    clear cleanup;
  end
end

function name = new_model (octave)
  name = 'audit_vector_states';
  new_system (name);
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
    assert (max (abs (actual(:) - expected(:))) < 1e-12);
    if strcmp (mode{1}, 'accelerator'), assert (out.SimulationMetadata.Accelerated); end
  end
  if ~octave, return; end
  check_reload (name);
  if ~compiled, return; end
  % The model behind the diagram has the same widths, also in generated C.
  [model, config, options] = ob_simulink ('get_model', name);
  result = ob_run (model, t.', options);
  port = find (strcmp ({model.blocks.type}, 'Outport'));
  values = result.values(:,port);
  actual = cell2mat (cellfun (@(v) reshape (v, 1, []), values, 'UniformOutput', false));
  assert (max (abs (actual(:) - expected(:))) < 1e-12);
  folder = tempname ();
  mkdir (folder);
  remove = onCleanup (@() remove_folder (folder));
  source = fullfile (folder, 'vectors.c');
  binary = fullfile (folder, 'vectors.exe');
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

function check_reload (name)
  % Blocks that only the executable model has do not appear in the diagram
  % that load_system opens, and the results stay the same.
  expected = sim (name);
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup = onCleanup (@() close_system (copy, 0));
  assert (isequal (sort (strrep (find_system (copy), copy, '')), sort (strrep (find_system (name), name, ''))));
  out = sim (copy);
  assert (isequal (out.yout, expected.yout));
end

function remove_folder (folder)
  confirm_recursive_rmdir (false, 'local');
  rmdir (folder, 's');
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
