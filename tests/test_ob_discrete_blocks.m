function test_ob_discrete_blocks ()
  % Zero-Order Hold, Memory and Delay in the command API (doc/ROADMAP.md
  % 1.0 targets). With no recorded Simulink traces for them yet, each is
  % checked against its closed-form difference equation in interpreted,
  % accelerated and exported C runs (three cases each), and its rejected
  % settings raise identified errors.
  test_path_cleanup = ob_test_setup ();
  root = fileparts (fileparts (mfilename ('fullpath')));
  addpath (fullfile (root, 'inst', 'simulink'));
  accelerate = isempty (getenv ('OB_SKIP_ACCELERATOR'));
  ob_simulink ('bdclose', 'all');
  folder = tempname (); mkdir (folder);
  checked = 0;
  unwind_protect
    % Zero-Order Hold of the time at three rates: y(t) = T*floor((t-o)/T)+o
    % after the first hit at the offset o, 0 before it.
    for rate = {'0.5', '0.3', '[0.4 0.1]'}
      build ('zoh', {'simulink/Discrete/Zero-Order Hold', 'SampleTime', rate{1}});
      ts = eval (rate{1}); period = ts(1); offset = 0;
      if (numel (ts) == 2), offset = ts(2); endif
      t = (0:0.1:2)';
      hits = period * floor ((t - offset) / period + 1e-9) + offset;
      expected = hits .* (t >= offset - 1e-12);
      checked += compare ('zoh', t, expected, folder, accelerate);
    endfor
    % Memory of a held signal: y(t_k) = u(t_{k-1}), y(t_0) = InitialCondition.
    for ic = {'0', '-2', '7'}
      build ('mem', {'simulink/Discrete/Memory', 'InitialCondition', ic{1}}, '0.5');
      t = (0:0.5:3)'; u = t;
      expected = [eval(ic{1}); u(1:end-1)];
      checked += compare ('mem', t, expected, folder, accelerate);
    endfor
    % Delay of N samples at Ts = 0.5: y(t_k) = u(t_{k-N}), InitialCondition before.
    for n = [1 2 3]
      build ('del', {'simulink/Discrete/Delay', 'DelayLength', num2str(n), ...
                     'InitialCondition', '-1', 'SampleTime', '0.5'}, '0.5');
      t = (0:0.5:3)'; u = t;
      expected = [-ones(n, 1); u(1:end-n)];
      checked += compare ('del', t, expected, folder, accelerate);
    endfor
    % Library defaults (Simulink R2026b, simulink-edge-cases-reference.json):
    % Discrete/Delay is a two-step delay from 0.0, the Commonly Used copy a
    % one-step delay from 0 (1.2.0 bug fix; it was two steps before).
    build ('cdel', {'simulink/Commonly Used Blocks/Delay', 'SampleTime', '0.5'}, '0.5');
    assert ({get_param('cdel/B', 'DelayLength'), get_param('cdel/B', 'InitialCondition'), ...
             get_param('cdel/B', 'SampleTime')}, {'1', '0', '0.5'});
    t = (0:0.5:3)';
    checked += compare ('cdel', t, [0; t(1:end-1)], folder, accelerate);
    build ('ddel', {'simulink/Discrete/Delay', 'SampleTime', '0.5'}, '0.5');
    assert ({get_param('ddel/B', 'DelayLength'), get_param('ddel/B', 'InitialCondition')}, {'2', '0.0'});
    checked += compare ('ddel', t, [0; 0; t(1:end-2)], folder, accelerate);
    assert (strcmp (get_param ('del/B', 'BlockType'), 'Delay'));
    assert (strcmp (get_param ('mem/B', 'BlockType'), 'Memory'));
    assert (strcmp (get_param ('zoh/B', 'BlockType'), 'ZeroOrderHold'));

    % Rejections. Simulink's default inherited Zero-Order Hold can be added
    % but not simulated; a non-finite, zero or non-integer DelayLength is
    % refused when set; Memory is refused in a model with continuous states.
    new_system ('bad');
    add_block ('simulink/Sources/Clock', 'bad/t');
    add_block ('simulink/Discrete/Zero-Order Hold', 'bad/Z');
    add_block ('simulink/Sinks/Out1', 'bad/y');
    add_line ('bad', 't/1', 'Z/1'); add_line ('bad', 'Z/1', 'y/1');
    expect_id (@() sim ('bad'), 'ob_simulink:InvalidParameter', 'needs an explicit SampleTime');
    set_param ('bad/Z', 'SampleTime', '0.5'); sim ('bad', 'StopTime', '1');
    add_block ('simulink/Discrete/Delay', 'bad/D');
    expect_id (@() set_param ('bad/D', 'DelayLength', '0'), 'ob_simulink:InvalidParameter', 'positive integer');
    expect_id (@() set_param ('bad/D', 'DelayLength', '1.5'), 'ob_simulink:InvalidParameter', 'positive integer');
    for invalid = {'Inf', '-Inf', 'NaN'}
      expect_id (@() set_param ('bad/D', 'DelayLength', invalid{1}), 'ob_simulink:InvalidParameter', 'positive integer');
    endfor
    expect_id (@() set_param ('bad/D', 'ExternalReset', 'Rising'), 'ob_simulink:UnknownParameter', 'ExternalReset');
    add_block ('simulink/Discrete/Memory', 'bad/M'); add_block ('simulink/Sinks/Terminator', 'bad/T');
    add_line ('bad', 'Z/1', 'M/1'); add_line ('bad', 'M/1', 'T/1');
    add_block ('simulink/Continuous/Integrator', 'bad/I'); add_block ('simulink/Sinks/Terminator', 'bad/T2');
    add_line ('bad', 't/1', 'I/1'); add_line ('bad', 'I/1', 'T2/1');
    expect_id (@() sim ('bad', 'StopTime', '1'), 'ob_simulink:UnsupportedFeature', 'Memory block bad/M');
  unwind_protect_cleanup
    ob_simulink ('bdclose', 'all');
    confirm = confirm_recursive_rmdir (false);
    rmdir (folder, 's');
    confirm_recursive_rmdir (confirm);
  end_unwind_protect
  printf ('Zero-Order Hold, Memory and Delay: %d interpreted/accelerated/C comparisons passed\n', checked);
endfunction

function build (name, block, source_rate = '')
  % Clock -> [optional Zero-Order Hold at SOURCE_RATE] -> BLOCK -> Out1.
  if (ob_simulink ('bdIsLoaded', name)), ob_simulink ('close_system', name, 0); endif
  new_system (name);
  add_block ('simulink/Sources/Clock', [name '/t']);
  from = 't';
  if (! isempty (source_rate))
    add_block ('simulink/Discrete/Zero-Order Hold', [name '/S'], 'SampleTime', source_rate);
    add_line (name, 't/1', 'S/1'); from = 'S';
  endif
  add_block (block{1}, [name '/B'], block{2:end});
  add_block ('simulink/Sinks/Out1', [name '/y']);
  add_line (name, [from '/1'], 'B/1'); add_line (name, 'B/1', 'y/1');
endfunction

function count = compare (name, t, expected, folder, accelerate)
  % Interpreted sim, accelerated sim and the compiled C export against EXPECTED.
  stop = num2str (t(end), 17); step = num2str (t(2) - t(1), 17);
  out = sim (name, 'StopTime', stop, 'FixedStep', step);
  assert (max (abs (out.tout(:) - t)) < 1e-12, '%s: output times', name);
  assert (max (abs (out.yout(:) - expected)) < 1e-12, '%s: interpreted %s, expected %s', ...
          name, mat2str (out.yout(:)', 4), mat2str (expected', 4));
  count = 1;
  if (accelerate)
    fast = sim (name, 'StopTime', stop, 'FixedStep', step, 'SimulationMode', 'accelerator');
    assert (fast.SimulationMetadata.Accelerated, '%s: not accelerated', name);
    assert (max (abs (fast.yout(:) - expected)) < 1e-12, '%s: accelerated', name);
    count += 1;
  endif
  % Standalone C99 export, compared with the interpreted run (already
  % checked against EXPECTED) column by column.
  set_param (name, 'StopTime', stop, 'FixedStep', step);
  [model, config, options] = ob_simulink ('get_model', name);
  source = fullfile (folder, [name '.c']); binary = fullfile (folder, name);
  info = ob_codegen (model, source, config, options);
  compiler = strtrim (mkoctfile ('-p', 'CC'));
  [status, text] = system (sprintf ('"%s" -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE "%s" -lm -o "%s"', ...
                                    compiler, source, binary));
  assert (status == 0, '%s: C compilation failed:\n%s', name, text);
  csv = [binary '.csv'];
  [status, text] = system (sprintf ('"%s" > "%s"', binary, csv));
  assert (status == 0, '%s: compiled model failed:\n%s', name, text);
  table = dlmread (csv, ',', 1, 0);
  reference = flat_table (out.result, info);
  assert (isequal (size (table), size (reference)), '%s: C table shape', name);
  assert (max (abs (table(:) - reference(:))) < 1e-12, '%s: C output differs from the interpreted run', name);
  count += 1;
endfunction

function expect_id (callback, identifier, fragment)
  try
    callback ();
  catch err
    assert (strcmp (err.identifier, identifier), 'expected %s, got %s: %s', identifier, err.identifier, err.message);
    assert (! isempty (strfind (err.message, fragment)), 'message lacks "%s": %s', fragment, err.message);
    return;
  end_try_catch
  error ('test_ob_discrete_blocks: expected %s', identifier);
endfunction

function table = flat_table (result, info)
  % Time, then every compiled block's output elements, as the CSV runner writes.
  table = result.t(:);
  for block = 1:numel (result.compiled_model.blocks)
    count = prod (info.shapes{block});
    if (count == 0), continue; endif
    traces = zeros (numel (result.t), count);
    for sample = 1:numel (result.t)
      traces(sample, :) = reshape (result.flat_values{sample, block}, 1, []);
    endfor
    table = [table traces];
  endfor
endfunction
