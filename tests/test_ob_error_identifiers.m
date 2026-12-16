function test_ob_error_identifiers ()
  % Identified rejections: every error raised by the command API
  % (ob_simulink, and the Multiport Switch and Rate Transition builders it
  % realizes blocks with), the model compiler shared by ob_run, ob_codegen
  % and ob_accelerate, the C export subset checks, the accelerator and the
  % runtime support check carries an identifier, and every identifier is
  % listed in the documentation (SIMULINK_API.md or CODEGEN.md).
  test_path_cleanup = ob_test_setup ();
  root = fileparts (fileparts (mfilename ('fullpath')));
  files = {'inst/ob_simulink.m', 'inst/ob_codegen.m', 'inst/ob_accelerate.m', ...
           'inst/ob_multiport_switch.m', 'inst/ob_rate_transition.m', ...
           'inst/private/ob_compile_model.m', ...
           'inst/private/ob_require_runtime_support.m', 'inst/private/ob_c_shapes.m', ...
           'inst/private/ob_c_function.m', 'inst/private/ob_c_conditional_unit.m', ...
           'inst/private/ob_codegen_conditional.m', 'inst/private/ob_conditional_c_gate.m', ...
           'inst/private/ob_check_port_shape.m', 'inst/private/ob_function_translate.m', ...
           'inst/private/ob_function_source.m', 'inst/private/ob_octave_codegen.m', ...
           'inst/private/ob_engine_program.m', 'inst/private/ob_engine_source.m', ...
           'inst/private/ob_accelerate_plan.m', 'inst/private/ob_accelerate_shapes.m', ...
           'inst/private/ob_engine_build.m'};
  docs = [fileread(fullfile (root, 'doc', 'SIMULINK_API.md')) fileread(fullfile (root, 'doc', 'CODEGEN.md'))];
  failures = {}; identifiers = {}; calls = 0;
  for f = 1:numel (files)
    lines = strsplit (fileread (fullfile (root, files{f})), "\n");
    for n = 1:numel (lines)
      line = lines{n};
      if (! isempty (regexp (line, '^\s*[%#]', 'once'))), continue; endif
      % Calls of error itself, not of functions whose names end in "error".
      [starts, rest] = regexp (line, '(?<![\w.])error\s*\(\s*(.*)$', 'start', 'tokens');
      for k = 1:numel (starts)
        % Skip text inside a single-quoted string (an odd count of quotes,
        % after removing doubled ones, precedes the match).
        before = strrep (line(1:starts(k)-1), "''", '');
        if (mod (sum (before == "'"), 2)), continue; endif
        calls += 1;
        id = regexp (rest{k}{1}, '^[''"]([A-Za-z]\w*(:\w+)+)[''"]\s*,', 'tokens', 'once');
        if (isempty (id))
          failures{end+1} = sprintf ('%s:%d: error without an identifier: %s', files{f}, n, strtrim (line));
        else
          identifiers{end+1} = id{1};
        endif
      endfor
    endfor
  endfor
  identifiers = unique (identifiers);
  for k = 1:numel (identifiers)
    if (isempty (strfind (docs, ['`' identifiers{k} '`'])))
      failures{end+1} = sprintf ('identifier %s is not listed in SIMULINK_API.md or CODEGEN.md', identifiers{k});
    endif
  endfor
  if (! isempty (failures))
    error ('test_ob_error_identifiers: %d problem(s):\n  %s', numel (failures), strjoin (failures, "\n  "));
  endif

  % Representative rejections raise their documented identifiers.
  addpath (fullfile (root, 'inst', 'simulink'));
  ob_simulink ('bdclose', 'all');
  unwind_protect
    new_system ('ids');
    expect_id (@() add_block ('simulink/Sinks/No Such Block', 'ids/X'), 'ob_simulink:UnsupportedBlock');
    expect_id (@() add_block ('simulink/Continuous/Integrator', 'ids/I', 'NoSuchParameter', '1'), ...
               'ob_simulink:UnknownParameter');
    add_block ('simulink/Continuous/Integrator', 'ids/I');
    expect_id (@() set_param ('ids/I', 'NoSuchParameter', '1'), 'ob_simulink:UnknownParameter');
    expect_id (@() set_param ('ids', 'Solver', 'ode3'), 'ob_simulink:UnsupportedSolver');
    expect_id (@() set_param ('ids', 'NoSuchParameter', '1'), 'ob_simulink:UnknownParameter');
    expect_id (@() sim ('ids', 'NoSuchOption', '1'), 'ob_simulink:UnknownParameter');
    expect_id (@() sim ('ids', 'SimulationMode', 'external'), 'ob_simulink:UnsupportedSimulationMode');
    expect_id (@() load_system ('model.slx'), 'ob_simulink:UnsupportedFile');
    expect_id (@() new_system ('ids'), 'ob_simulink:NameInUse');
    % Single-input MinMax must pass the same validation as other builtins.
    new_system ('mm');
    add_block ('simulink/Sources/Constant', 'mm/C', 'Value', '[3 1 2]');
    add_block ('simulink/Math Operations/MinMax', 'mm/M', 'Inputs', '1');
    add_block ('simulink/Sinks/Out1', 'mm/O');
    add_line ('mm', 'C/1', 'M/1'); add_line ('mm', 'M/1', 'O/1');
    reduction = ob_simulink ('get_model', 'mm');
  unwind_protect_cleanup
    ob_simulink ('bdclose', 'all');
  end_unwind_protect
  file = [tempname() '.c'];
  unwind_protect
    ob_codegen (reduction, file);
    expect_id (@() ob_codegen (ob_zero_crossing_example (), file, [0 1 0.1], struct ('solver', 'ode15s', 'zero_crossings', true, 'maxstep', single (.1))), ...
               'ob_codegen:InvalidOption');
    unsupported = ob_example ();
    unsupported.blocks(2).type = 'Function'; unsupported.blocks(2).name = 'ob_demo_function';
    unsupported.blocks(2).value = [];
    expect_id (@() ob_codegen (unsupported, file, [0 1 0.1]), 'ob_codegen:Unsupported');
    expect_id (@() ob_codegen (ob_oscillator (), [tempname() '.txt'], [0 1 0.1]), 'ob_codegen:InvalidOutput');
  unwind_protect_cleanup
    if (exist (file, 'file')), unlink (file); endif
  end_unwind_protect
  expect_id (@() ob_accelerate (ob_oscillator (), [1 0]), 'octave_blocks:accelerate_argument');
  % Builders the command API realizes blocks with.
  expect_id (@() ob_multiport_switch (2, 'Specify indices', 'last', {[1 2], 2}), ...
             'ob_multiport_switch:InvalidIndices');
  expect_id (@() ob_multiport_switch (1, 'Specify indices', 'last', {1}), ...
             'ob_multiport_switch:InvalidIndices');
  expect_id (@() ob_multiport_switch (3, 'One-based contiguous', 'last', {1, 2, 3}), ...
             'ob_multiport_switch:InvalidIndices');
  expect_id (@() ob_multiport_switch (3, 'yes'), 'ob_multiport_switch:InvalidOrder');
  expect_id (@() ob_multiport_switch (3, 'one-based', 'first'), 'ob_multiport_switch:InvalidDefault');
  expect_id (@() ob_rate_transition (0.3, 0.2), 'ob_rate_transition:Deterministic');
  expect_id (@() ob_rate_transition (0.5, -1), 'ob_rate_transition:InvalidRate');
  expect_id (@() ob_rate_transition (pi, 0.25, 0, false), 'ob_rate_transition:InvalidRate');
  expect_id (@() ob_rate_transition (0.5, 0.25, 0, 'yes'), 'ob_rate_transition:InvalidFlag');
  expect_id (@() ob_rate_transition (0.5, 0.25, 0, true, true, [1 2 3]), 'ob_rate_transition:InvalidSize');
  % An unprotected transfer whose builder subsystem was edited (its hold
  % made inherited) cannot feed the major-step buffer of an Integrator.
  transfer = ob_rate_transition (0, 0.25, 0, false, false);
  transfer.sample_times(2, :) = [0 0];
  edited = struct ('blocks', struct ('type', {'Time', 'Subsystem', 'Integrator', 'Scope'}, ...
                                     'value', {[], transfer, 0, []}, ...
                                     'name', {'t', 'transfer', 'x', 'y'}, ...
                                     'x', {0.1, 0.4, 0.6, 0.9}, 'y', {0.5, 0.5, 0.5, 0.5}), ...
                   'edges', [1 1 2 1; 2 1 3 1; 3 1 4 1]);
  expect_id (@() ob_run (edited, [0 1]), 'octave_blocks:UnprotectedTransfer');
  expect_id (@() ob_codegen (edited, [tempname() '.c'], [0 1 0.25]), 'octave_blocks:UnprotectedTransfer');
  printf ('Error identifiers: %d error calls in %d files identified, %d identifiers documented\n', ...
          calls, numel (files), numel (identifiers));
endfunction

function expect_id (callback, identifier)
  try
    callback ();
  catch err
    assert (strcmp (err.identifier, identifier), 'expected %s, got "%s": %s', ...
            identifier, err.identifier, err.message);
    return;
  end_try_catch
  error ('test_ob_error_identifiers: expected an error with identifier %s', identifier);
endfunction
