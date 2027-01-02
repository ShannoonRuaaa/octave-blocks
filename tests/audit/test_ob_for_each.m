function test_ob_for_each ()
  % For Each Subsystem: partitions, joined results and one set of states per
  % iteration. Expected values are computed here element by element.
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
  check_vector_partitions (octave);
  check_matrix_partitions (octave);
  check_bodies (octave);
  check_inputs_and_outputs (octave);
  check_parents (octave);
  check_variable_step (octave);
  check_late_input (octave);
  check_parameters (octave);
  check_rejections (octave);
  if octave, check_index (); check_root_input (); check_saved (); check_generated_code (); end
  disp ('For Each passed');
end

function check_vector_partitions (octave)
  % WIDTH and OFFSET of a six-element input, and its first elements.
  cases = {1, 0, 1:6; 2, 0, 1:2:5; 3, 0, [1 4]; 6, 0, 1; 2, -1, 1:5; 4, -2, [1 3]; 3, -2, 1:4};
  u = [2 3 5 7 11 13];
  for k = 1:size (cases, 1)
    [width, offset, first] = cases{k,:};
    parts = [];
    for n = first, parts = [parts; u(n:n+width-1)]; end
    for value = {u, u.'}
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      add_block ('simulink/Sources/Constant', [name '/U'], 'Value', mat2str (value{1}));
      body = add_body (name, 'U/1');
      set_param ([body '/For Each'], 'InputPartitionWidth', {num2str(width)}, 'InputPartitionOffset', {num2str(offset)});
      put (body, 'Math Operations/Gain', 'Gain', '10');
      finish (name);
      check_final (name, reshape (10 * parts.', [], 1));
      % One sum per iteration.
      replace (body, 'Math Operations/Sum of Elements');
      check_final (name, sum (parts, 2));
      clear cleanup;
    end
  end
  % Joined along dimension 2, vectors become the columns of a matrix.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Constant', [name '/U'], 'Value', mat2str (u));
  body = add_body (name, 'U/1');
  set_param ([body '/For Each'], 'InputPartitionWidth', {'2'}, 'OutputConcatenationDimension', {'2'});
  put (body, 'Math Operations/Gain', 'Gain', '10');
  finish (name);
  check_final (name, 10 * reshape (u, 2, 3));
  % A given number of iterations can leave elements out.
  set_param ([body '/For Each'], 'InputPartitionWidth', {'4'}, 'OutputConcatenationDimension', {'1'}, 'SpecifiedNumIters', '1');
  check_final (name, 10 * u(1:4));
  set_param ([body '/For Each'], 'InputPartitionWidth', {'1'}, 'SpecifiedNumIters', '4');
  check_final (name, 10 * u(1:4));
  set_param ([body '/For Each'], 'SpecifiedNumIters', '-1');
  % Dimension 2 of a vector has one element, so the body runs once.
  set_param ([body '/For Each'], 'InputPartitionWidth', {'1'}, 'InputPartitionDimension', {'2'});
  replace (body, 'Math Operations/Sum of Elements');
  check_final (name, sum (u));
end

function check_matrix_partitions (octave)
  u = [1 2 3 4; 5 6 7 8];
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Constant', [name '/U'], 'Value', mat2str (u));
  body = add_body (name, 'U/1');
  put (body, 'Math Operations/Gain', 'Gain', '10');
  finish (name);
  % Split along DIM into pieces of WIDTH and join them along JOIN.
  cases = {'1', '1', '1', 10*u; '1', '1', '2', 10*[u(1,:) u(2,:)]; '2', '1', '1', 10*u(:); '2', '1', '2', 10*u
           '2', '2', '1', 10*[u(:,1:2); u(:,3:4)]; '2', '2', '2', 10*u};
  for k = 1:size (cases, 1)
    set_param ([body '/For Each'], 'InputPartitionDimension', cases(k,1), 'InputPartitionWidth', cases(k,2), ...
               'OutputConcatenationDimension', cases(k,3));
    check_final (name, cases{k,4});
  end
  replace (body, 'Math Operations/Sum of Elements');
  set_param ([body '/For Each'], 'InputPartitionDimension', {'1'}, 'InputPartitionWidth', {'1'}, 'OutputConcatenationDimension', {'1'});
  check_final (name, sum (u, 2));
end

function check_bodies (octave)
  % Every iteration has its own states, which start from the same value.
  D = 'Discrete/'; P = 'Ports & Subsystems/';
  kinds = {'delay', [D 'Unit Delay'], {'SampleTime', '-1', 'InitialCondition', '4'}
           'wide delay', [D 'Unit Delay'], {'SampleTime', '-1', 'InitialCondition', '[4 5]'}
           'narrow delay', [D 'Unit Delay'], {'SampleTime', '-1', 'InitialCondition', '4'}
           'sum', [D 'Discrete-Time Integrator'], {'SampleTime', '-1', 'InitialCondition', '4'}
           'continuous', 'Continuous/Integrator', {'InitialCondition', '4'}
           'enabled', [P 'Enabled Subsystem'], {}
           'nested', [P 'For Each Subsystem'], {}};
  t = (0:8).'/4;
  data = [1 -1 2 5 -3];
  held = data(floor (t/.5) + 1).';
  for k = 1:size (kinds, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_vector (name, '[.5 0]');
    body = add_body (name, 'U/1');
    put (body, kinds{k,2}, kinds{k,3}{:});
    if strcmp (kinds{k,1}, 'narrow delay')
      % A vector of two reaches a state with a scalar initial value.
      add_block ('simulink/Signal Routing/Mux', [body '/M'], 'Inputs', '2');
      delete_line (body, 'In1/1', 'B/1');
      add_line (body, 'In1/1', 'M/1'); add_line (body, 'In1/1', 'M/2'); add_line (body, 'M/1', 'B/1');
    elseif strcmp (kinds{k,1}, 'nested')
      inner = [body '/B'];
      add_block ([ 'simulink/' D 'Unit Delay'], [inner '/Z'], 'SampleTime', '-1', 'InitialCondition', '4');
      delete_line (inner, 'In1/1', 'Out1/1');
      add_line (inner, 'In1/1', 'Z/1'); add_line (inner, 'Z/1', 'Out1/1');
    end
    if strcmp (kinds{k,1}, 'enabled'), add_line (body, 'In1/1', 'B/Enable'); end
    finish (name);
    expected = [];
    for scale = [1 -2 3]
      u = scale * held;
      switch kinds{k,1}
        case 'delay', y = previous_value (u, 4);
        case 'narrow delay', y = previous_value (u, 4) * [1 1];
        case 'wide delay', y = [previous_value(u, 4) previous_value(u, 5)];
        case 'sum'
          y = 4 * ones (size (u));
          for n = 3:numel (u), y(n) = y(n-2) + .5 * u(n-2); end
          y(2:2:end) = y(1:2:end-1);
        case 'continuous', y = 4 + [0; .25 * cumsum(u(1:end-1))];
        case 'enabled'
          y = zeros (size (u));
          last = 0;
          for n = 1:numel (u)
            if u(n) > 0, last = u(n); end
            y(n) = last;
          end
        case 'nested', y = previous_value (u, 4);
      end
      expected = [expected y];
    end
    check_run (name, expected, octave && any (k == [1 3 5 6 7]));
    clear cleanup;
  end
end

function check_inputs_and_outputs (octave)
  % A whole second input, a second output, and the output fed back.
  t = (0:8).'/4;
  data = [1 -1 2 5 -3];
  held = data(floor (t/.5) + 1).';
  scales = [1 -2 3];
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_vector (name, '[.5 0]');
  body = add_body (name, 'U/1');
  add_block ('simulink/Sources/In1', [body '/In2']);
  add_block ('simulink/Sinks/Out1', [body '/Out2']);
  assert (isequal (get_param ([name '/H'], 'Ports'), [2 2 0 0 0 0 0 0 0 0]));
  delete_line (body, 'In1/1', 'Out1/1');
  add_block ('simulink/Math Operations/Add', [body '/B']);
  add_line (body, 'In1/1', 'B/1'); add_line (body, 'In2/1', 'B/2'); add_line (body, 'B/1', 'Out1/1');
  add_block ('simulink/Discrete/Unit Delay', [body '/D'], 'SampleTime', '-1');
  add_line (body, 'In1/1', 'D/1'); add_line (body, 'D/1', 'Out2/1');
  add_block ('simulink/Sources/Constant', [name '/V'], 'Value', '[10 20]');
  add_line (name, 'V/1', 'H/2');
  finish (name);
  add_block ('simulink/Sinks/Out1', [name '/Y2']);
  add_line (name, 'H/2', 'Y2/1');
  first = []; second = [];
  for scale = scales
    first = [first scale*held+10 scale*held+20];
    second = [second previous_value(scale * held, 0)];
  end
  check_run (name, [first second], octave);
  % Both inputs partitioned: three and three elements.
  set_param ([name '/V'], 'Value', '[10 20 30]');
  set_param ([body '/For Each'], 'InputPartition', {'on', 'on'});
  first = [];
  for k = 1:3, first = [first scales(k)*held+10*k]; end
  check_run (name, [first second], false);
  % An open partitioned input gives zeros, whatever its partition width.
  delete_line (name, 'V/1', 'H/2');
  set_param ([body '/For Each'], 'InputPartitionWidth', {'1', '2'});
  first = [];
  for k = 1:3, first = [first scales(k)*held*[1 1]]; end
  check_run (name, [first second], false);
  if octave, check_reload (name); end
  clear cleanup;
  % The loop has no other width than that of the vector entering it.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_vector (name, '[.5 0]');
  add_block ('simulink/Math Operations/Add', [name '/A']);
  add_line (name, 'U/1', 'A/1');
  body = add_body (name, 'A/1');
  put (body, 'Discrete/Unit Delay', 'SampleTime', '-1');
  add_block ('simulink/Math Operations/Gain', [name '/G'], 'Gain', '.5');
  add_line (name, 'H/1', 'G/1'); add_line (name, 'G/1', 'A/2');
  finish (name);
  expected = [];
  for scale = scales
    y = zeros (size (held));
    for n = 3:numel (held), y(n) = scale*held(n-2) + .5*y(n-2); end
    y(2:2:end) = y(1:2:end-1);
    expected = [expected y];
  end
  check_run (name, expected, octave);
  if octave, check_reload (name); end
end

function check_parents (octave)
  % Inside a virtual and an enabled subsystem, with an offset clock.
  t = (0:8).'/4;
  data = [1 -1 2 5 -3];
  held = [0; data(floor ((t(2:end) - .25)/.5) + 1).'];
  enable = [0; 1; 1; 0; 0; 1; 1; 1; 1];
  for kind = {'Subsystem', 'Enabled Subsystem'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_vector (name, '[.5 .25]');
    outer = [name '/P'];
    add_block (['simulink/Ports & Subsystems/' kind{1}], outer);
    delete_line (outer, 'In1/1', 'Out1/1');
    body = add_body (outer, 'In1/1');
    put (body, 'Discrete/Unit Delay', 'SampleTime', '-1', 'InitialCondition', '4');
    add_line (outer, 'H/1', 'Out1/1');
    add_line (name, 'U/1', 'P/1');
    add_block ('simulink/Sinks/Out1', [name '/Y']); add_line (name, 'P/1', 'Y/1');
    active = ones (size (t));
    if strcmp (kind{1}, 'Enabled Subsystem')
      add_block ('simulink/Sources/Repeating Sequence Stair', [name '/E'], 'OutValues', '[1 0 1 1]', 'tsamp', '[.5 .25]');
      add_line (name, 'E/1', 'P/Enable');
      active = enable;
    end
    expected = [];
    for scale = [1 -2 3]
      state = 4; y = zeros (size (t));
      for n = 2:numel (t)
        y(n) = y(n-1);
        if mod (n, 2) == 0 && active(n), y(n) = state; state = scale * held(n); end
      end
      expected = [expected y];
    end
    check_run (name, expected, octave);
    clear cleanup;
  end
end

function check_variable_step (octave)
  % One integrator per iteration: each output is a ramp of the input's slope.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  if ~ octave, set_param (name, 'SolverType', 'Variable-step'); end
  set_param (name, 'Solver', 'ode45', 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', '0:.5:2');
  add_block ('simulink/Sources/Constant', [name '/U'], 'Value', '[2 -3 5]');
  body = add_body (name, 'U/1');
  put (body, 'Continuous/Integrator', 'InitialCondition', '1');
  finish (name);
  y = run_output (name);
  assert (isequal (size (y), [5 3]));
  assert (max (max (abs (y - (1 + (0:.5:2).' * [2 -3 5])))) < 1e-9);
end

function check_late_input (octave)
  % The output is zero until the first hit of a sampled input.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Repeating Sequence Stair', [name '/S'], 'OutValues', '[4 2 3]', 'tsamp', '[.5 .25]');
  add_block ('simulink/Math Operations/Gain', [name '/U'], 'Gain', '[1;-2]');
  add_line (name, 'S/1', 'U/1');
  body = add_body (name, 'U/1');
  put (body, 'Math Operations/Bias', 'Bias', '1');
  finish (name);
  set_param (name, 'StopTime', '1');
  assert (isequal (run_output (name), [0 0;5 -7;5 -7;3 -3;3 -3]));
end

function check_parameters (octave)
  % The lists of the For Each block follow the ports of its subsystem.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  body = [name '/H'];
  add_block ('simulink/Ports & Subsystems/For Each Subsystem', body);
  block = [body '/For Each'];
  assert (strcmp (get_param (block, 'BlockType'), 'ForEach'));
  assert (isequal (get_param (block, 'Ports'), zeros (1, 10)));
  assert (isequal (get_param (block, 'InputPartition'), {'on'}));
  add_block ('simulink/Sources/In1', [body '/In2']);
  assert (isequal (get_param (block, 'InputPartition'), {'on'; 'off'}));
  assert (isequal (get_param (block, 'InputPartitionOffset'), {'0'; '0'}));
  set_param (block, 'InputPartition', {'on', 'on'}, 'InputPartitionWidth', {'2', '3'});
  delete_block ([body '/In1']);
  assert (isequal (get_param (block, 'InputPartitionWidth'), {'3'}));
  add_block ('simulink/Sinks/Out1', [body '/Out2']);
  assert (isequal (get_param (block, 'OutputConcatenationDimension'), {'1'; '1'}));
  assert (strcmp (get_param (block, 'SpecifiedNumIters'), '-1'));
  values = {{'on', 'on'}, {'maybe'}, 'on'};
  for k = 1:3
    failed = false;
    try, set_param (block, 'InputPartition', values{k}); catch, failed = true; end
    assert (failed);
  end
  set_param (block, 'ShowIterationIndex', 'on');
  assert (isequal (get_param (block, 'Ports'), [0 1 0 0 0 0 0 0 0 0]));
  for target = {body, name}
    failed = false;
    try, add_block (block, [target{1} '/Second']); catch, failed = true; end
    assert (failed);
  end
end

function check_rejections (octave)
  % Partitions that do not divide the input.
  edits = {{'InputPartitionWidth', {'4'}}, {'InputPartitionWidth', {'0'}}, {'InputPartitionOffset', {'1'}}, ...
           {'InputPartition', {'off'}}, {'SpecifiedNumIters', '7'}, {'SpecifiedNumIters', '0'}, {'InputPartitionWidth', {'missing_name'}}};
  for k = 1:numel (edits)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Constant', [name '/U'], 'Value', '[1 2 3 4 5 6]');
    body = add_body (name, 'U/1');
    put (body, 'Math Operations/Gain', 'Gain', '10');
    finish (name);
    failed = false;
    try
      set_param ([body '/For Each'], edits{k}{:});
      sim (name);
    catch
      failed = true;
    end
    assert (failed);
    clear cleanup;
  end
end

function check_index ()
  % The iteration number starts at zero. Simulink gives an int32 signal.
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Constant', [name '/U'], 'Value', '[5 6 7]');
  body = add_body (name, 'U/1');
  set_param ([body '/For Each'], 'ShowIterationIndex', 'on');
  put (body, 'Math Operations/Product');
  add_line (body, 'For Each/1', 'B/2');
  finish (name);
  check_final (name, [0; 6; 14]);
  ports = get_param ({[body '/B'], [name '/H']}, 'CompiledPortDimensions');
  assert (prod (ports{1}.Outport) == 1 && any (ports{2}.Outport == 3));
  add_block ('simulink/Sinks/To Workspace', [body '/T']);
  add_line (body, 'In1/1', 'T/1');
  identifier = '';
  try, sim (name); catch err, identifier = err.identifier; end
  assert (strcmp (identifier, 'ob_simulink:UnsupportedFeature'));
end

function check_saved ()
  % The file keeps the diagram, not the copies of the body.
  name = new_model (true);
  add_vector (name, '[.5 0]');
  body = add_body (name, 'U/1');
  put (body, 'Discrete/Unit Delay', 'SampleTime', '-1', 'InitialCondition', '4');
  finish (name);
  expected = run_output (name);
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  close_system (name, 0);
  loaded = get_param (load_system (file), 'Name');
  cleanup = onCleanup (@() close_system (loaded, 0));
  names = regexprep (find_system ([loaded '/H']), '^.*/', '');
  assert (isequal (sort (reshape (names, 1, [])), {'B', 'For Each', 'H', 'In1', 'Out1'}));
  assert (isequal (run_output (loaded), expected));
  % ob_run takes the saved copies.
  [model, config, options] = ob_load_model (file);
  result = ob_run (model, 0:.25:2, options);
  id = find (strcmp ({model.blocks.type}, 'Outport'));
  assert (isequal (cell2mat (cellfun (@(v) reshape (v, 1, []), result.values(:,id), 'UniformOutput', false)), expected));
  set_param ([loaded '/H/B'], 'InitialCondition', '5');
  actual = run_output (loaded);
  assert (isequal (actual(1,:), [5 5 5]));
  % A diagram that cannot run yet is saved, but refused by ob_run.
  set_param ([loaded '/H/For Each'], 'InputPartitionWidth', {'2'});
  save_system (loaded, file);
  failed = false;
  try, ob_run (ob_load_model (file), 0:.25:2); catch, failed = true; end
  assert (failed);
  close_system (loaded, 0);
  loaded = get_param (load_system (file), 'Name');
  set_param ([loaded '/H/For Each'], 'InputPartitionWidth', {'3'});
  assert (isequal (size (run_output (loaded)), size (expected)));
end

function check_root_input ()
  % A root Inport without data is a scalar, also for linmod.
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/In1', [name '/In']);
  add_block ('simulink/Math Operations/Gain', [name '/U'], 'Gain', '[1 -2 3]');
  add_line (name, 'In/1', 'U/1');
  body = add_body (name, 'U/1');
  put (body, 'Continuous/Transfer Fcn', 'Denominator', '[1 2]');
  finish (name);
  assert (isequal (run_output (name), zeros (9, 3)));
  assert (isequal (ob_simulink ('linmod', name), -2 * eye (3)));
end

function check_generated_code ()
  % The exported C has one state per iteration.
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  add_vector (name, '[.5 0]');
  body = add_body (name, 'U/1');
  put (body, 'Discrete/Unit Delay', 'SampleTime', '-1', 'InitialCondition', '4');
  finish (name);
  expected = run_output (name);
  [model, config, options] = ob_simulink ('get_model', name);
  folder = tempname ();
  mkdir (folder);
  remove = onCleanup (@() remove_folder (folder));
  source = fullfile (folder, 'each.c');
  binary = fullfile (folder, 'each.exe');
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

function y = previous_value (u, initial)
  % Unit Delay with period 1/2 on the 1/4 grid.
  y = initial * ones (size (u));
  y(3:end) = u(1:end-2);
end

function add_vector (name, clock)
  add_block ('simulink/Sources/Repeating Sequence Stair', [name '/U0'], 'OutValues', '[1 -1 2 5 -3]', 'tsamp', clock);
  add_block ('simulink/Math Operations/Gain', [name '/U'], 'Gain', '[1 -2 3]');
  add_line (name, 'U0/1', 'U/1');
end

function body = add_body (name, source)
  body = [name '/H'];
  add_block ('simulink/Ports & Subsystems/For Each Subsystem', body);
  add_line (name, source, 'H/1');
end

function put (body, block, varargin)
  delete_line (body, 'In1/1', 'Out1/1');
  add_block (['simulink/' block], [body '/B'], varargin{:});
  add_line (body, 'In1/1', 'B/1');
  add_line (body, 'B/1', 'Out1/1');
end

function replace (body, block)
  delete_line (body, 'In1/1', 'B/1');
  delete_line (body, 'B/1', 'Out1/1');
  delete_block ([body '/B']);
  add_block (['simulink/' block], [body '/B']);
  add_line (body, 'In1/1', 'B/1');
  add_line (body, 'B/1', 'Out1/1');
end

function finish (name)
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'H/1', 'Y/1');
end

function y = run_output (name)
  out = sim (name);
  y = out.yout;
end

function check_final (name, expected)
  % The last value of the output, whose form depends on its dimensions.
  actual = run_output (name);
  if iscell (actual), actual = actual{1}; end
  if ndims (actual) == 3, actual = actual(:,:,end); else, actual = actual(end,:); end
  if numel (expected) ~= max (size (expected)), assert (isequal (size (actual), size (expected))); end
  assert (isequal (actual(:), expected(:)));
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

function check_run (name, expected, compiled)
  modes = {'normal'};
  if compiled, modes = {'normal', 'accelerator'}; end
  for mode = modes
    set_param (name, 'SimulationMode', mode{1});
    out = sim (name);
    actual = out.yout;
    if ndims (actual) == 3, actual = reshape (actual, [], size (expected, 1)).'; end
    assert (isequal (size (actual), size (expected)));
    assert (max (abs (actual(:) - expected(:))) < 1e-12);
    if strcmp (mode{1}, 'accelerator'), assert (out.SimulationMetadata.Accelerated); end
  end
end

function name = new_model (octave)
  name = sprintf ('ob_each_%d', round (rand () * 1e8));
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
