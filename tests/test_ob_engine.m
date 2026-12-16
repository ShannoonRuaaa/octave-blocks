function test_ob_engine (mode = 'direct')
  % accelerate = 'engine' (precompiled engine, Stages 1 and 2)
  % against accelerate = true (per-model C): options and plumbing,
  % bit-identical results on the case corpus (tests/ob_engine_cases.m),
  % refusals and error parity, op coverage, Transport Delay capacity reruns
  % and their limits, user Functions (exact failure texts, rebuilds after
  % edits, call sequences, kept inputs), translated Functions (doctored
  % translations, fold verification and R13, fallback call counts), the
  % constant-libm, translated-power and fold probes, the
  % thread probe (the C library on Octave's and on a worker thread), the
  % program validator, the engine cache and compiler record, and the
  % emitter drift gate.
  %
  %   test_ob_engine ()             recorded direct builds (default)
  %   test_ob_engine ('mkoctfile')  every build with mkoctfile
  %                                 (OB_ACCELERATOR_DIRECT=0)
  %
  % Uses a fresh temporary OB_ACCELERATOR_CACHE and a temporary folder of
  % user Functions (ob_engine_cases ('function_files')) on the path, and
  % removes both afterwards.
  % OB_ENGINE_FUZZ_COUNT sets the number of random models (default 25; 300
  % for release gates), OB_ENGINE_VALIDATOR_COUNT the number of random
  % program mutations (default 2000).  OB_ENGINE_TIMING_GATE=1 also asserts
  % the second session's engine lookup times, the first engine calls of
  % the Stage-2 benchmarks, each in a new Octave process, and their warm
  % calls against accelerate = true (otherwise reported only).
  test_path_cleanup = ob_test_setup ();
  if (! any (strcmp (mode, {'direct', 'mkoctfile'})))
    error ('test_ob_engine: mode must be ''direct'' or ''mkoctfile''');
  endif
  root = fileparts (fileparts (mfilename ('fullpath')));
  % A container checkout can belong to a different user. Create the test
  % cache under a private POSIX directory, including the unsafe-file probes.
  if (ispc ())
    cache = tempname ();
  else
    [status, base] = system ('mktemp -d /tmp/ob-engine-XXXXXXXXXX');
    base = strtrim (base);
    assert (status == 0 && ! isempty (regexp (base, '^/tmp/ob-engine-[a-zA-Z0-9]+$', 'once')), ...
            'Failed to create a private engine test directory');
    cache_cleanup = onCleanup (@() rmdir (base));
    cache = fullfile (base, 'cache');
  endif
  variables = {'OB_ACCELERATOR_CACHE', 'OB_ACCELERATOR_DIRECT'};
  previous = cellfun (@getenv, variables, 'uniformoutput', false);
  setenv ('OB_ACCELERATOR_CACHE', cache);
  if (strcmp (mode, 'mkoctfile')), setenv ('OB_ACCELERATOR_DIRECT', '0'); endif
  fuzz = count_setting ('OB_ENGINE_FUZZ_COUNT', 25);
  mutations = count_setting ('OB_ENGINE_VALIDATOR_COUNT', 2000);
  clear ob_accelerate;
  tally = struct ('accepted', 0, 'refused', 0, 'parity', 0, 'random_refused', 0);
  functions = tempname ();
  unwind_protect
    write_functions (functions);
    check_drift ();
    check_files (root);
    check_refusals (cache);
    engine = check_cache (cache, mode, root);
    check_private_cache (cache, engine);
    check_compiler_arguments (cache, engine);
    check_options ();
    tally = check_corpus (tally, fuzz, mode);
    tally = check_capacity (tally);
    check_run_path ();
    tally = check_functions (tally);
    tally = check_translated (tally, engine);
    check_probe (engine, fuzz);
    check_thread_probe (engine);
    check_validator (engine, mutations);
    report_timing ();
    % Spec 13 (first engine calls in new processes), last so that a slow
    % machine still runs every other check.
    first_calls (root);
  unwind_protect_cleanup
    entries = strrep (strsplit (path (), pathsep ()), '\', '/');
    if (any (strcmpi (entries, strrep (functions, '\', '/')))), rmpath (functions); endif
    clear -f ob_test_engine_*;
    if (exist (functions, 'dir'))
      confirm = confirm_recursive_rmdir (false);
      [unused, unused_message] = rmdir (functions, 's');
      confirm_recursive_rmdir (confirm);
    endif
    for k = 1:numel (variables)
      if (isempty (previous{k})), unsetenv (variables{k}); else setenv (variables{k}, previous{k}); endif
    endfor
    entries = strrep (strsplit (path (), pathsep ()), '\', '/');
    if (any (strcmpi (entries, strrep (cache, '\', '/')))), rmpath (cache); endif
    clear ob_accelerate;
    clear -f ob_accel_* ob_engine_*;
    % The engine names bound (autoload) to files in the cache.
    bound = autoload ();
    for k = 1:numel (bound)
      if (strncmpi (strrep (bound(k).file, '\', '/'), strrep (cache, '\', '/'), numel (cache)))
        autoload (bound(k).function, bound(k).file, 'remove');
      endif
    endfor
    if (exist (cache, 'dir'))
      confirm = confirm_recursive_rmdir (false);
      [unused, unused_message] = rmdir (cache, 's');
      confirm_recursive_rmdir (confirm);
    endif
  end_unwind_protect
  printf (['Engine (%s): %d accepted cases bit-identical, %d refusals, %d error-parity cases, ' ...
           '%d random models refused by the constant-libm rule\n'], mode, tally.accepted, ...
          tally.refused, tally.parity, tally.random_refused);
endfunction

function value = count_setting (name, default)
  value = default;
  text = getenv (name);
  if (! isempty (text)), value = str2double (text); endif
  if (! (isfinite (value) && value >= 0 && value == fix (value)))
    error ('test_ob_engine: %s must be a nonnegative integer', name);
  endif
endfunction

function check_options ()
  assert (strcmp (ob_solver_options (struct ('accelerate', 'engine')).accelerate, 'engine'));
  for value = {'Engine', 'ENGINE', 'engine ', "engine\n"}
    try
      ob_solver_options (struct ('accelerate', value{1}));
      error ('test_ob_engine: accelerate ''%s'' was accepted', value{1});
    catch err
      assert (strcmp (err.identifier, 'octave_blocks:InvalidOption'), err.message);
      assert (strcmp (err.message, ...
              "ob_solver_options: accelerate must be false, true, 'auto', 'octave', or 'engine'"), err.message);
    end_try_catch
  endfor
  % ob_run: accelerated, no fallback, info names the engine.
  [result, info] = ob_run (ob_oscillator (), 0:0.1:1, struct ('accelerate', 'engine'));
  assert (result.accelerated && isempty (result.accelerate_fallback));
  assert (strcmp (result.solver_options.accelerate, 'engine'));
  assert (strcmp (info.mode, 'engine') && strncmp (info.function, 'ob_engine_', 10), info.function);
  assert (isempty (info.reason));
  % A refused model is an error out of ob_run (no fallback) ...
  refused = ob_benchmark_models ();
  refused = refused(strcmp ({refused.name}, 'conditional_rk4'));
  expect_error (@() ob_run (refused.model, 0:0.1:1, struct ('accelerate', 'engine')), ...
                'octave_blocks:accelerate_unsupported', 'need the typed exporter');
  % ... and the documented fallback runs it with 'auto'.
  try
    result = ob_run (refused.model, 0:0.1:1, struct ('accelerate', 'engine'));
  catch err
    if (! strcmp (err.identifier, 'octave_blocks:accelerate_unsupported')), rethrow (err); endif
    result = ob_run (refused.model, 0:0.1:1, struct ('accelerate', 'auto'));
  end_try_catch
  assert (result.accelerated);
  % info fields: the per-model 16 in order, then the engine's three.
  legacy = {'mex', 'source', 'cache', 'cache_hit', 'reused_export', 'exporter', ...
            'external_functions', 'translated_functions', 'generate_time', 'compile_time', ...
            'run_time', 'assemble_time', 'delay_capacity', 'capacity_retries', 'compiler', ...
            'compiler_note'};
  [unused, info] = ob_accelerate (ob_oscillator (), 0:0.1:1, struct ('accelerate', 'engine'));
  assert (isequal (fieldnames (info)', [legacy {'mode', 'program_time', 'engine_compiler'}]));
  assert (strcmp (info.exporter, 'engine') && strcmp (info.mode, 'engine'));
  assert (isempty (info.external_functions) && isempty (info.translated_functions));
  assert (isempty (info.delay_capacity) && info.capacity_retries == 0);
  [unused, info] = ob_accelerate (ob_oscillator (), 0:0.1:1);
  assert (isequal (fieldnames (info)', legacy));
  % Saved settings: the file keeps 'engine'; the command API loads it as
  % Accelerator mode, and save_system writes Accelerator mode back
  % (accelerate 'auto', the per-model accelerator).
  file = [tempname() '.mat'];
  saved = [tempname() '.mat'];
  unwind_protect
    ob_save_model (file, ob_oscillator (), [0 1 0.1], struct ('accelerate', 'engine'));
    [unused, unused_config, options] = ob_load_model (file);
    assert (strcmp (options.accelerate, 'engine'));
    root = fileparts (fileparts (mfilename ('fullpath')));
    addpath (fullfile (root, 'inst', 'simulink'));
    ob_simulink ('bdclose', 'all');
    name = load_system (file);
    assert (strcmp (get_param (name, 'SimulationMode'), 'accelerator'));
    save_system (name, saved);
    [unused, unused_config, options] = ob_load_model (saved);
    assert (strcmp (options.accelerate, 'auto'), 'save_system wrote accelerate %s', disp (options.accelerate));
    ob_simulink ('bdclose', 'all');
    name = load_system (saved);
    assert (strcmp (get_param (name, 'SimulationMode'), 'accelerator'));
  unwind_protect_cleanup
    ob_simulink ('bdclose', 'all');
    if (exist (file, 'file')), unlink (file); endif
    if (exist (saved, 'file')), unlink (saved); endif
  end_unwind_protect
  printf ('Engine options and plumbing: ok\n');
endfunction

function check_refusals (cache)
  % In the fresh cache, before any engine exists: refusals never build it.
  % Each hand-built refusal raises exactly the documented message.
  B = @(type, value, name) struct ('type', type, 'value', value, 'name', name, 'x', 0, 'y', 0);
  exact = struct ( ...
    'refuse_typed', ['conditional subsystems, multiple-output Functions, zero_crossings = true ' ...
                     'and continuous controls need the typed exporter, which the engine does not ' ...
                     'cover yet'], ...
    'refuse_ode15s', 'solver ode15s is not supported (rk4 and ode45 only)', ...
    'refuse_libm_constant', ['Function ''sin'' (block 5) would call the C library on a value that ' ...
                             'is constant at compile time, or constant on some paths, in the ' ...
                             'per-model C (from block 4); GCC may evaluate that call itself, so ' ...
                             'the engine could differ from accelerate=true in the last bit ' ...
                             '(constant-libm rule)']);
  exact.signed_constant_libm = strrep (strrep (exact.refuse_libm_constant, ...
      "'sin' (block 5)", "'ob_simulink_atan2' (block 4)"), 'from block 4', 'from block 2');
  seen = {};
  for c = ob_engine_cases ('core')
    if (! any (strcmp (c.expect, {'R1', 'R2', 'R4', 'R9'}))), continue; endif
    message = check_refusal (c);
    assert (isfield (exact, c.name), 'no exact message recorded for %s', c.name);
    assert (strcmp (message, [refusal_prefix() exact.(c.name)]), '%s: %s', c.name, message);
    seen{end+1} = c.name;
  endfor
  assert (isempty (setdiff (fieldnames (exact), seen)), 'a recorded refusal case did not run');
  % R3 is retired (user Functions run from Stage 2 increment D): its text
  % no longer occurs in the builder or ob_accelerate.
  root = fileparts (fileparts (mfilename ('fullpath')));
  for file = {fullfile(root, 'inst', 'private', 'ob_engine_program.m'), fullfile(root, 'inst', 'ob_accelerate.m')}
    text = fileread (file{1});
    assert (isempty (strfind (text, 'has no C mapping; user Functions are not supported yet')) ...
            && isempty (strfind (text, 'user Functions are not supported yet')), 'R3 text in %s', file{1});
  endfor
  % R11: a translated C expression outside the VM's grammar (doctored
  % translations of the mackey term: an unknown call, a literal that does
  % not round-trip with %.17g, an input past the block's, a VM deeper than
  % 256 slots).
  bench = ob_engine_cases ('benchmarks');
  c = bench(strcmp ({bench.name}, 'mackey_rk4_translate'));
  options = ob_solver_options (c.options);
  [plan, compiled] = ob_accelerate_plan (c.model, options, ob_accelerate_translations (c.model, options));
  assert (strcmp (plan.translations.expression, ...
                  '((0.20000000000000001 * ob_in[0]) / (1.0 + ob_tr_pow(ob_in[0], 10.0)))'), ...
          plan.translations.expression);
  deep = 'ob_in[0]';
  for k = 1:257, deep = ['(ob_in[0] + ' deep ')']; endfor
  for text = {'erf(ob_in[0])', '(0.2 * ob_in[0])', '(0.20000000000000001 * ob_in[1])', ...
              '(ob_in[0] +  1.0)', 'sin(ob_in[0]', '1.00', '(-0.5)x', 'pow(ob_in[0], 3.0)', deep}
    doctored = plan; doctored.translations.expression = text{1};
    expect_error (@() ob_engine_build (c.model, compiled, doctored, options, c.t), ...
                  'octave_blocks:accelerate_unsupported', ...
                  {[refusal_prefix() 'Function ''ob_bench_mackey_term'' (block 3) was translated to the ' ...
                    'C expression ' text{1} ', which the engine does not implement']}, true);
  endfor
  % R12, exact (the corpus checks the fragment of every R12 case).
  probes = ob_engine_cases ('probe');
  c = probes(strcmp ({probes.name}, 'translated_power_base1'));
  message = check_refusal (c);
  assert (strcmp (message, [refusal_prefix() 'Function ''ob_test_engine_tr_base1'' (block 6) raises to a ' ...
                            'power in its translated C where the base may be 1 and the exponent is not ' ...
                            'constant at compile time in the per-model C; GCC may then replace the C ' ...
                            'library call by an expansion that the library does not match, so the ' ...
                            'engine could differ from accelerate=true in the last bit (translated-power ' ...
                            'rule; translate_functions = false avoids it)']), message);
  % R10: a Product of a 2^14 column and a 2^14 row has 2^28 values.
  big.blocks = [B('Constant', ones (16384, 1), 'col') B('Constant', ones (1, 16384), 'row') ...
                B('Product', [], 'outer') B('Scope', [], 's')];
  big.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
  message = check_refusal (struct ('name', 'refuse_values', 'model', big, 't', [0 1], ...
                                   'options', struct (), 'expect', 'R10'));
  assert (! isempty (regexp (message, ['^' regexptranslate('escape', refusal_prefix()) ...
                                       'the model has \d+ signal values, more than the ' ...
                                       'engine''s limit of 134217728$'], 'once')), message);
  % Defensive refusals, through the builder with a doctored compiled model.
  model = ob_oscillator ();
  [flat, signal_map, paths] = ob_compile_model (model);
  plan = struct ('exporter', 'flat', 'ids', zeros (1, 0), 'names', {{}});
  options = ob_solver_options ();
  % R5 is retired: a root input table builds, also on a doctored model
  % that has no External Input block (the per-model C reads every port at
  % every evaluation all the same).
  doctored = flat; doctored.inputs = {ob_input_signal([0; 1], [1; 2])};
  code = ob_engine_program (model, compiled_of (doctored, signal_map, paths), plan, options);
  pool = numel (code.pool) - 4;
  assert (isequal (code.inputs, int32 ([pool; 2; pool + 2; 1; 0; 0; 0; -1])) ...
          && isequal (code.pool(end-3:end), [0 1 1 2]) && ! any (code.ops(1, :) == 15), 'doctored input table');
  [flat_input, map_input, paths_input] = ob_compile_model (ob_input_example ());
  code = ob_engine_program (ob_input_example (), compiled_of (flat_input, map_input, paths_input), plan, options);
  assert (columns (code.inputs) == 1 && nnz (code.ops(1, :) == 15) == 1, 'ob_input_example program');
  doctored = flat; doctored.blocks(1).type = 'Mystery';
  expect_error (@() ob_engine_program (model, compiled_of (doctored, signal_map, paths), plan, options), ...
                'octave_blocks:accelerate_unsupported', ...
                {[refusal_prefix() 'block 1 type Mystery is not supported yet']}, true);
  % An explicit sample time on a block that ob_sample_times never gives one
  % (R4): the engine's clocks are Unit Delays, Discrete Integrators and Rate
  % Transitions.
  doctored = flat; doctored.sample_times(1, 1) = 0.5;
  expect_error (@() ob_engine_program (model, compiled_of (doctored, signal_map, paths), plan, options), ...
                'octave_blocks:accelerate_unsupported', ...
                {[refusal_prefix() 'block 1 type Integrator with an explicit sample time is not supported yet']}, true);
  % R6 and R7 are retired: explicit sample times and major-step holds build.
  doctored = flat; doctored.major_holds = 1;
  code = ob_engine_program (model, compiled_of (doctored, signal_map, paths), plan, options);
  assert (isempty (code.clocks) && isempty (code.holds), 'a doctored Integrator major hold built a hold');
  rate = ob_multirate_example ();
  [flat, signal_map, paths] = ob_compile_model (rate);
  held = find (strcmp ({flat.blocks.type}, 'Rate Transition'), 1);
  doctored = flat; doctored.sample_times(held, :) = [0.5 0.25];
  code = ob_engine_program (rate, compiled_of (doctored, signal_map, paths), plan, options);
  assert (isequal (code.clock_times, [0.5; 0.25]) && isequal (code.close, 0.5 / 16), 'doctored clock');
  doctored = flat; doctored.sample_times(held, :) = 0; doctored.major_holds = held;
  code = ob_engine_program (rate, compiled_of (doctored, signal_map, paths), plan, options);
  assert (isempty (code.clocks) && isequal (code.holds, int32 ([held - 1; 1])), 'doctored major hold');
  files = dir (fullfile (cache, 'ob_engine_*'));
  assert (isempty (files), 'a refused model built or recorded the engine: %s', strjoin ({files.name}, ', '));
  printf ('Engine refusals: ok (no engine built)\n');
endfunction

function compiled = compiled_of (flat, signal_map, paths)
  compiled = struct ('flat', {flat}, 'signal_map', {signal_map}, 'paths', {paths});
endfunction

function message = check_refusal (c)
  options = c.options; options.accelerate = 'engine';
  message = expect_error (@() ob_accelerate (c.model, c.t, options), 'octave_blocks:accelerate_unsupported', ...
                          {refusal_prefix(), reason_text(c.expect)});
endfunction

function text = refusal_prefix ()
  text = 'ob_accelerate: model is outside the accelerate=''engine'' subset: ';
endfunction

function text = reason_text (reason)
  % A fixed piece of each refusal's message (doc/CODEGEN.md).
  switch (reason)
    case 'R1', text = 'conditional subsystems, multiple-output Functions, zero_crossings = true and continuous controls need the typed exporter';
    case 'R2', text = 'solver ode15s is not supported (rk4 and ode45 only)';
    case 'R4', text = 'is not supported yet';
    case 'R8', text = 'maps to the C expression';
    case 'R9', text = 'in the last bit (constant-libm rule)';
    case 'R10', text = 'signal values, more than the engine''s limit of 134217728';
    case 'R11', text = 'was translated to the C expression';
    case 'R12', text = '(translated-power rule; translate_functions = false avoids it)';
    case 'R13', text = 'which GCC may evaluate exactly as';
    case 'R14', text = 'output; the engine needs signals with at least one element';
  endswitch
endfunction

function engine = check_cache (cache, mode, root)
  % (a) first call: builds the engine and records the compiler.
  [unused, info] = ob_accelerate (ob_oscillator (), 0:0.1:1, struct ('accelerate', 'engine'));
  engine = info.mex;
  assert (! info.cache_hit, 'the fresh cache already had an engine');
  if (strcmp (mode, 'mkoctfile'))
    assert (strcmp (info.compiler, 'mkoctfile') && strcmp (info.compiler_note, 'OB_ACCELERATOR_DIRECT is 0'), ...
            '%s: %s', info.compiler, info.compiler_note);
  else
    assert (any (strcmp (info.compiler, {'direct', 'mkoctfile'})), info.compiler);
  endif
  binaries = dir (fullfile (cache, ['ob_engine_*.' mexext()]));
  sources = dir (fullfile (cache, 'ob_engine_*.c'));
  records = dir (fullfile (cache, 'ob_engine_compiler_*.txt'));
  assert (numel (binaries) == 1 && strcmp (binaries(1).name, [engine '.' mexext()]));
  assert (numel (sources) == 1 && strcmp (sources(1).name, [engine '.c']));
  assert (numel (records) == 1, 'expected one compiler record');
  assert (! isempty (strfind (info.engine_compiler, '|')), info.engine_compiler);
  entries = strrep (strsplit (path (), pathsep ()), '\', '/');
  assert (! any (strcmpi (entries, strrep (cache, '\', '/'))), 'the engine run added the cache to the path');
  assert (strcmpi (strrep (which (engine), '\', '/'), strrep (fullfile (cache, [engine '.' mexext()]), '\', '/')), ...
          'the engine name resolves to %s', which (engine));
  record = fullfile (cache, records(1).name);
  stamp = stat (record).mtime;
  % (b) another model: no new build.
  [unused, info] = ob_accelerate (ob_example (), 0:0.1:1, struct ('accelerate', 'engine'));
  assert (info.cache_hit && strcmp (info.mex, engine) && isempty (info.compiler));
  assert (numel (dir (fullfile (cache, ['ob_engine_*.' mexext()]))) == 1);
  % (c) a cleared session memo: the same engine, the program built again.
  clear ob_accelerate;
  [unused, info] = ob_accelerate (ob_example (), 0:0.1:1, struct ('accelerate', 'engine'));
  assert (info.cache_hit && ! info.reused_export && strcmp (info.mex, engine));
  [unused, info] = ob_accelerate (ob_example (), 0:0.1:1, struct ('accelerate', 'engine'));
  assert (info.reused_export && info.program_time == 0);
  % (d) a new Octave process reuses the engine and the compiler record, and
  % binds the engine without adding the cache folder to the path (addpath
  % rescans the whole path, about 0.15 s).  lookup is the first call's
  % (functions not yet parsed), relookup the least of three later lookups
  % with the session memo cleared.
  program = fullfile (__octave_config_info__ ('bindir'), ['octave-cli' __octave_config_info__('EXEEXT')]);
  script = sprintf (['cd (''%s''); ob_setup (''tests''); m = ob_oscillator (); ' ...
                     'o = struct (''accelerate'', ''engine''); ' ...
                     '[r, i] = ob_accelerate (m, 0:0.1:1, o); a = Inf; ' ...
                     'for k = 1:3, clear ob_accelerate; [r, j] = ob_accelerate (m, 0:0.1:1, o); ' ...
                     'a = min (a, j.compile_time); end; ' ...
                     'p = strrep (strsplit (path (), pathsep ()), ''\\'', ''/''); ' ...
                     'c = strrep (getenv (''OB_ACCELERATOR_CACHE''), ''\\'', ''/''); ' ...
                     'printf (''ENGINE %%d %%s %%.6f %%.6f %%d\\n'', i.cache_hit, i.mex, i.compile_time, a, ' ...
                     'any (strcmpi (p, c))); b = ob_engine_cases (''benchmarks''); ' ...
                     'for n = {''dde_rk4'', ''dde_ode45'', ''mackey_rk4_translate'', ''mackey_ode45_translate''}, ' ...
                     'c = b(strcmp ({b.name}, n{1})); o = c.options; o.accelerate = ''engine''; ' ...
                     'clock = tic (); [r, j] = ob_accelerate (c.model, c.t, o); f = toc (clock); ' ...
                     'printf (''FIRST %%s %%.6f %%d %%d %%.6f\\n'', n{1}, f, j.cache_hit, j.reused_export, ' ...
                     'j.program_time); end'], strrep (root, '''', ''''''));
  [status, output] = system (sprintf ('"%s" --quiet --no-window-system --eval "%s"', program, script));
  found = regexp (output, 'ENGINE (\d) (\S+) (\S+) (\S+) (\d)', 'tokens', 'once');
  assert (status == 0 && ! isempty (found), 'the second session failed: %s', output);
  assert (strcmp (found{1}, '1') && strcmp (found{2}, engine), 'second session: %s', output);
  assert (stat (record).mtime == stamp, 'the second session probed the compiler again');
  assert (strcmp (found{5}, '0'), 'the second session added the cache folder to the path');
  lookup = str2double (found{3});
  relookup = str2double (found{4});
  % A rebuild or a new compiler probe is caught above (cache_hit, record
  % time stamp).  The times are reported; they are asserted only with
  % OB_ENGINE_TIMING_GATE=1 (a loaded machine, a virus scan of the new MEX
  % file or a network home folder can exceed any bound).  The first lookup
  % also parses the functions it calls, so its bound is loose.
  if (strcmp (getenv ('OB_ENGINE_TIMING_GATE'), '1'))
    assert (lookup < 0.5, 'engine lookup took %.3f s in a new session', lookup);
    assert (relookup < 0.05, 'engine lookup took %.3f s with the functions parsed', relookup);
  endif
  printf ('Engine cache: second session reused %s (lookup %.4f s, then %.4f s)\n', engine, ...
          lookup, relookup);
  check_first_calls (output);
  % (e) an edited record: a stale stamp is probed again; another compiler
  % version names another engine.
  lines = regexp (fileread (record), '\r?\n', 'split');
  edited = lines; edited{5} = '0 0';
  write_text (record, strjoin (edited, "\n"));
  clear ob_accelerate;
  [unused, info] = ob_accelerate (ob_example (), 0:0.1:1, struct ('accelerate', 'engine'));
  assert (strcmp (info.mex, engine) && info.cache_hit);
  assert (strcmp (regexp (fileread (record), '\r?\n', 'split'){5}, lines{5}), 'the stale record was not replaced');
  edited = lines; edited{6} = '0.0.0-test';
  write_text (record, strjoin (edited, "\n"));
  clear ob_accelerate;
  [unused, info] = ob_accelerate (ob_example (), 0:0.1:1, struct ('accelerate', 'engine'));
  assert (! strcmp (info.mex, engine) && ! info.cache_hit && ! isempty (strfind (info.engine_compiler, '0.0.0-test')));
  write_text (record, strjoin (lines, "\n"));
  clear ob_accelerate;
  [unused, info] = ob_accelerate (ob_example (), 0:0.1:1, struct ('accelerate', 'engine'));
  assert (strcmp (info.mex, engine) && info.cache_hit);
  % (f) per-model builds keep their names.
  [unused, before] = ob_accelerate (ob_example (), 0:0.1:1);
  [unused, unused_info] = ob_accelerate (ob_example (), 0:0.1:1, struct ('accelerate', 'engine'));
  [unused, after] = ob_accelerate (ob_example (), 0:0.1:1);
  assert (strcmp (before.mex, after.mex) && strncmp (before.mex, 'ob_accel_', 9));
  printf ('Engine cache: ok (%s, compiler %s)\n', engine, info.engine_compiler);
endfunction

function check_private_cache (cache, engine)
  % Outside Windows the engine is used only in a cache private to the user:
  % a folder other users can write to, or an engine file they could have
  % planted (here: writable by others), raises accelerate_unavailable before
  % anything is loaded or built.
  if (ispc ())
    printf ('Engine private cache: skipped on Windows (no POSIX ownership)\n');
    return;
  endif
  text = 'needs an accelerator cache private to this user';
  shared = tempname (fileparts (cache));
  unwind_protect
    % (a) a cache folder writable by other users (as under /tmp).
    assert (mkdir (shared));
    assert (system (sprintf ('chmod 777 "%s"', shared)) == 0);
    setenv ('OB_ACCELERATOR_CACHE', shared);
    clear ob_accelerate;
    expect_error (@() ob_accelerate (ob_oscillator (), 0:0.1:1, struct ('accelerate', 'engine')), ...
                  'octave_blocks:accelerate_unavailable', {'ob_accelerate: accelerate = ''engine''', text});
    assert (isempty (dir (fullfile (shared, 'ob_engine_*'))), 'an engine was built in a shared cache');
    % (b) a private folder holding a planted engine file writable by others.
    assert (system (sprintf ('chmod 755 "%s"', shared)) == 0);
    planted = fullfile (shared, [engine '.' mexext()]);
    write_text (planted, 'not a MEX file');
    assert (system (sprintf ('chmod 666 "%s"', planted)) == 0);
    clear ob_accelerate;
    expect_error (@() ob_accelerate (ob_oscillator (), 0:0.1:1, struct ('accelerate', 'engine')), ...
                  'octave_blocks:accelerate_unavailable', {'ob_accelerate: accelerate = ''engine''', text, planted});
  unwind_protect_cleanup
    setenv ('OB_ACCELERATOR_CACHE', cache);
    clear ob_accelerate;
    if (exist (shared, 'dir'))
      confirm = confirm_recursive_rmdir (false);
      [unused, unused_message] = rmdir (shared, 's');
      confirm_recursive_rmdir (confirm);
    endif
  end_unwind_protect
  printf ('Engine private cache: ok (shared folder and planted file refused)\n');
endfunction

function check_compiler_arguments (cache, engine)
  % A CC with arguments ('<CC> -pipe') is identified by its program and
  % arguments, without a warning: a later session (here: a cleared memo)
  % reuses its engine, and no compiler record is written for it.
  previous = getenv ('CC');
  cc = strtrim (mkoctfile ('-p', 'CC'));
  records = numel (dir (fullfile (cache, 'ob_engine_compiler_*.txt')));
  unwind_protect
    setenv ('CC', [cc ' -pipe']);
    clear ob_accelerate;
    lastwarn ('');
    [unused, first] = ob_accelerate (ob_oscillator (), 0:0.1:1, struct ('accelerate', 'engine'));
    [message, id] = lastwarn ();
    assert (! strcmp (id, 'octave_blocks:accelerate_engine_compiler'), message);
    assert (isempty (strfind (first.engine_compiler, 'unknown-compiler')), first.engine_compiler);
    assert (! isempty (strfind (first.engine_compiler, [cc ' -pipe|'])), first.engine_compiler);
    assert (! strcmp (first.mex, engine), 'CC with arguments gave the plain CC''s engine');
    clear ob_accelerate;
    [unused, second] = ob_accelerate (ob_oscillator (), 0:0.1:1, struct ('accelerate', 'engine'));
    assert (second.cache_hit && strcmp (second.mex, first.mex), '%s then %s', first.mex, second.mex);
    assert (numel (dir (fullfile (cache, 'ob_engine_compiler_*.txt'))) == records, ...
            'a compiler record was written for a CC with arguments');
  unwind_protect_cleanup
    if (isempty (previous)), unsetenv ('CC'); else setenv ('CC', previous); endif
    clear ob_accelerate;
  end_unwind_protect
  printf ('Engine compiler with arguments: ok (%s)\n', first.engine_compiler);
endfunction

function write_text (file, text)
  fid = fopen (file, 'wb');
  fwrite (fid, text, 'char');
  fclose (fid);
endfunction

function tally = check_corpus (tally, fuzz, mode)
  cases = [ob_engine_cases('all') ob_engine_cases('probe') ob_engine_cases('random', fuzz, 1) ...
           ob_engine_cases('random3', fuzz, 1)];
  printf ('Engine corpus: %d cases (%d random in three streams, seed 1)\n', numel (cases), 3 * fuzz);
  ops = []; unary = []; binary = []; reduce = []; vm = []; calls = [];
  failures = {};
  for c = cases
    random = strncmp (c.name, 'random', 6);
    try
      switch (c.expect)
        case 'accept'
          [ok, detail, summary] = differential (c);
          if (ok == 2)
            % A random model may meet the constant-libm rule or fail the
            % same way in both modes.
            if (! random), error ('%s', detail); endif
            if (! isempty (strfind (detail, 'constant-libm'))), tally.random_refused += 1;
            else tally.parity += 1; endif
            continue;
          endif
          if (! ok), error ('%s', detail); endif
          tally.accepted += 1;
          ops = union (ops, summary.ops); unary = union (unary, summary.unary);
          binary = union (binary, summary.binary); reduce = union (reduce, summary.reduce);
          vm = union (vm, summary.vm); calls = union (calls, summary.vm_calls);
        case {'true', 'runtime'}
          parity (c);
          tally.parity += 1;
        case 'unrecorded'
          error ('test_ob_engine: no recorded verdict for this fixture (ob_engine_cases)');
        otherwise
          check_refusal (c);
          tally.refused += 1;
      endswitch
    catch err
      failures{end+1} = sprintf ('%s [%s]: %s', c.name, c.expect, err.message);
    end_try_catch
  endfor
  % Coverage over the accepted programs.
  missing = {};
  if (! isequal (ops(:)', 1:18)), missing{end+1} = sprintf ('opcodes %s', mat2str (setdiff (1:18, ops))); endif
  if (! isequal (unary(:)', 1:20)), missing{end+1} = sprintf ('unary %s', mat2str (setdiff (1:20, unary))); endif
  if (! isequal (binary(:)', 1:10)), missing{end+1} = sprintf ('binary %s', mat2str (setdiff (1:10, binary))); endif
  if (! isequal (reduce(:)', 1:3)), missing{end+1} = sprintf ('reductions %s', mat2str (setdiff (1:3, reduce))); endif
  if (! isequal (vm(:)', 1:13)), missing{end+1} = sprintf ('VM ops %s', mat2str (setdiff (1:13, vm))); endif
  if (! isequal (calls(:)', 1:18)), missing{end+1} = sprintf ('VM calls %s', mat2str (setdiff (1:18, calls))); endif
  if (! isempty (missing)), failures{end+1} = ['coverage: missing ' strjoin(missing, ', ')]; endif
  if (! isempty (failures))
    error ('test_ob_engine (%s): %d corpus failure(s):\n  %s', mode, numel (failures), strjoin (failures, "\n  "));
  endif
  printf ('Engine corpus: ok, every opcode and function id covered\n');
endfunction

function [ok, detail, summary] = differential (c)
  % ok: true (bit-identical), false (differs) or 2 (both modes refuse or
  % fail with the same error; detail is the engine's message).
  summary = [];
  options = c.options; options.accelerate = true;
  try
    [ra, ia] = ob_accelerate (c.model, c.t, options); ea = [];
  catch err
    ea = err;
  end_try_catch
  options.accelerate = 'engine';
  try
    [re, ie] = ob_accelerate (c.model, c.t, options); ee = [];
  catch err
    ee = err;
  end_try_catch
  if (! isempty (ee))
    ok = 2; detail = ee.message;
    if (! isempty (strfind (ee.message, 'constant-libm'))), return; endif
    if (isempty (ea) || ! strcmp (ea.identifier, ee.identifier) || ! strcmp (ea.message, ee.message))
      ok = false;
      detail = sprintf ('engine: %s: %s; true: %s', ee.identifier, ee.message, ...
                        ifelse_text (isempty (ea), 'ran', ea.message));
    endif
    return;
  endif
  if (! isempty (ea))
    ok = false; detail = ['accelerate=true failed but the engine ran: ' ea.message];
    return;
  endif
  [ok, detail] = ob_engine_compare (ra, re);
  if (! ok), return; endif
  % The info fields both modes report alike (contents: an empty list may
  % be 0x0 in one mode and 1x0 in the other).
  for name = {'external_functions', 'translated_functions', 'delay_capacity', 'capacity_retries'}
    if (! isequal (ia.(name{1})(:), ie.(name{1})(:)))
      ok = false; detail = sprintf ('info.%s differs', name{1});
      return;
    endif
  endfor
  % A warm call (program from the session memo) repeats the bits.
  again = ob_accelerate (c.model, c.t, options);
  if (! ob_engine_compare ('same_bits', again, re))
    ok = false; detail = 'a warm engine call differs from the first';
    return;
  endif
  % The summary of the program as run_engine builds it (user Functions
  % included).
  flat_options = ob_solver_options (c.options);
  [plan, compiled] = ob_accelerate_plan (c.model, flat_options, ob_accelerate_translations (c.model, flat_options));
  [unused, unused_generated, summary] = ob_engine_build (c.model, compiled, plan, flat_options, c.t);
endfunction

function text = ifelse_text (condition, yes, no)
  if (condition), text = yes; else text = no; endif
endfunction

function parity (c)
  % Both modes fail with the same identifier and message.
  options = c.options; options.accelerate = true;
  ea = []; ee = [];
  try, ob_accelerate (c.model, c.t, options); catch err, ea = err; end_try_catch
  options.accelerate = 'engine';
  try, ob_accelerate (c.model, c.t, options); catch err, ee = err; end_try_catch
  assert (! isempty (ea) && ! isempty (ee), 'expected both modes to fail');
  assert (strcmp (ea.identifier, ee.identifier) && strcmp (ea.message, ee.message), ...
          'true: %s: %s; engine: %s: %s', ea.identifier, ea.message, ee.identifier, ee.message);
  if (strcmp (c.expect, 'runtime'))
    assert (strcmp (ee.identifier, 'octave_blocks:accelerate_runtime'), ee.identifier);
  endif
endfunction

function check_run_path ()
  % ob_run with 'engine' equals ob_run with true but for the mode.
  bench = ob_benchmark_models ();
  for name = {'oscillator_rk4', 'linear10_rk4'}
    c = bench(strcmp ({bench.name}, name{1}));
    options = c.options; options.accelerate = true;
    ra = ob_run (c.model, c.t, options);
    options.accelerate = 'engine';
    re = ob_run (c.model, c.t, options);
    [ok, detail] = ob_engine_compare (ra, re);
    assert (ok, '%s through ob_run: %s', name{1}, detail);
  endfor
  printf ('Engine through ob_run: ok\n');
endfunction

function write_functions (folder)
  % The user Functions of the corpus and of check_functions, on the path.
  mkdir (folder);
  files = ob_engine_cases ('function_files');
  for name = fieldnames (files)'
    write_text (fullfile (folder, [name{1} '.m']), files.(name{1}));
  endfor
  addpath (folder);
  rehash ();
endfunction

function tally = check_functions (tally)
  % User Functions (Stage 2 increment D) beyond the corpus's parity: the
  % exact texts of each failure status, the rebuild of a remembered
  % program after an edit, a shadowed C-mapped builtin, the sequence of
  % calls (inputs bit for bit, rejected ode45 steps included), inputs kept
  % by a function, and the info lists.
  B = @(type, value, name) struct ('type', type, 'value', value, 'name', name, 'x', 0, 'y', 0);
  t = 0:0.25:1;
  rk4 = struct ('solver', 'rk4');
  engine = struct ('accelerate', 'engine');
  late = ob_example ();
  subset = 'ob_accelerate: model is outside the accelerated C subset: ';
  % Status 8 (OB_EXTERNAL_ERROR), 9 (OB_EXTERNAL_SHAPE), 10
  % (OB_EXTERNAL_NONFINITE) and the class check at t(1).
  texts = { ...
    'ob_test_engine_fail', 'octave_blocks:accelerate_runtime', ...
    ['ob_accelerate: compiled model failed at t = 0.75 (sample 4): Function ''ob_test_engine_fail'' ' ...
     'failed (OB_EXTERNAL_ERROR): ob_test_engine_fail: input 0.75 is too large']; ...
    'ob_test_engine_grow', 'octave_blocks:accelerate_unsupported', ...
    [subset 'Function ''ob_test_engine_grow'' returned a double 1x2 value; the compiled model needs ' ...
     'a real double 1x1 matrix (at t = 0.75, sample 4)']; ...
    'ob_test_engine_complex', 'octave_blocks:accelerate_unsupported', ...
    [subset 'Function ''ob_test_engine_complex'' returned a complex double 1x1 value; the compiled ' ...
     'model needs a real double 1x1 matrix (at t = 0.75, sample 4)']; ...
    'ob_test_engine_nan', 'octave_blocks:accelerate_unsupported', ...
    [subset 'Function ''ob_test_engine_nan'' returned a nonfinite value; the compiled model needs ' ...
     'finite signals (at t = 0.75, sample 4)']; ...
    'ob_test_engine_single', 'octave_blocks:accelerate_unsupported', ...
    [subset 'Function ''ob_test_engine_single'' returned a single value at t = 0; accelerated ' ...
     'builds need real double matrices']};
  for k = 1:rows (texts)
    late.blocks(2) = B ('Function', [], texts{k, 1});
    [unused, ee] = both_errors (late, t, rk4, 8);
    assert (strcmp (ee.identifier, texts{k, 2}) && strcmp (ee.message, texts{k, 3}), ...
            '%s: %s: %s', texts{k, 1}, ee.identifier, ee.message);
    tally.parity += 1;
  endfor
  % A remembered program follows an edit of the function: a new output
  % shape rebuilds it once (status 9 with a memo entry), and a shadowing
  % user file of a C-mapped builtin changes the export key.
  edited = tempname (); mkdir (edited); addpath (edited);
  unwind_protect
    file = fullfile (edited, 'ob_test_engine_edited.m');
    write_text (file, "function y = ob_test_engine_edited (u)\n  y = 2 * u;\nendfunction\n");
    rehash ();
    late.blocks(2) = B ('Function', [], 'ob_test_engine_edited');
    [first, info] = ob_accelerate (late, t, engine);
    assert (isequal (size (first.flat_values{end, 2}), [1 1]) && ! info.reused_export);
    [unused, info] = ob_accelerate (late, t, engine);
    assert (info.reused_export);
    pause (1.1);   % a new modification time, so that Octave reloads the file
    write_text (file, "function y = ob_test_engine_edited (u)\n  y = [u, 2 * u];\nendfunction\n");
    rehash (); clear ob_test_engine_edited;
    [second, info] = ob_accelerate (late, t, engine);
    assert (! info.reused_export && isequal (size (second.flat_values{end, 2}), [1 2]));
    [ok, detail] = ob_engine_compare (ob_accelerate (late, t, struct ('accelerate', true)), second);
    assert (ok, 'edited Function: %s', detail);
    [unused, info] = ob_accelerate (late, t, engine);
    assert (info.reused_export);
    shadowed = ob_example ();
    shadowed.blocks(2) = B ('Function', [], 'tanh');
    [builtin, info] = ob_accelerate (shadowed, t, engine);
    assert (isempty (info.external_functions));
    quiet = warning ('off', 'Octave:shadowed-function');
    unwind_protect
      write_text (fullfile (edited, 'tanh.m'), "function y = tanh (u)\n  y = 2 * u;\nendfunction\n");
      rehash ();
      [user, info] = ob_accelerate (shadowed, t, engine);
      assert (! info.reused_export && isequal (info.external_functions, {'tanh'}));
      assert (isequal (user.flat_values{end, 2}, 2));
      [ok, detail] = ob_engine_compare (ob_accelerate (shadowed, t, struct ('accelerate', true)), user);
      assert (ok, 'shadowed tanh: %s', detail);
    unwind_protect_cleanup
      delete (fullfile (edited, 'tanh.m'));
      rehash (); clear tanh;
      warning (quiet);
    end_unwind_protect
    [again, info] = ob_accelerate (shadowed, t, engine);
    assert (info.reused_export && isempty (info.external_functions));
    assert (ob_engine_compare ('same_bits', again, builtin));
  unwind_protect_cleanup
    rmpath (edited);
    clear ob_test_engine_edited;
    confirm = confirm_recursive_rmdir (false);
    rmdir (edited, 's');
    confirm_recursive_rmdir (confirm);
  end_unwind_protect
  % The same calls in the same order with the same inputs (bit for bit):
  % the interpreted initialization, then every evaluation of the run
  % (Integrator feedback; Transport Delay feedback, whose intervals and
  % segments evaluate the model; Limited Integrator resets, whose probe
  % evaluations call the Functions before each committed evaluation).
  ode45 = struct ('solver', 'ode45');
  logged.blocks = [B('Integrator', 1.5, 'x') B('Function', [], 'ob_test_engine_log') ...
                   B('Gain', -0.5, 'Decay') B('Sum', [], 'Sum') B('Scope', [], 'Scope')];
  logged.edges = [1 1 2 1; 1 1 3 1; 2 1 4 1; 3 1 4 2; 4 1 1 1; 1 1 5 1];
  delayed.blocks = [B('Integrator', 1.5, 'x') B('Transport Delay', [0.7 1.5], 'z') ...
                    B('Function', [], 'ob_test_engine_log') B('Gain', -0.5, 'Decay') B('Sum', [], 'Sum') ...
                    B('Scope', [], 'Scope')];
  delayed.edges = [1 1 2 1; 2 1 3 1; 1 1 4 1; 3 1 5 1; 4 1 5 2; 5 1 1 1; 1 1 6 1];
  runs = {{logged, rk4}, {logged, ode45}, ...
          {logged, struct('solver', 'ode45', 'reltol', 1e-9, 'abstol', 1e-12)}, ...
          {delayed, rk4}, {delayed, ode45}};
  for mode = {{'either', rk4}, {'either', ode45}, {'level', rk4}, {'level', ode45}, {'rising', rk4}, ...
              {'level hold', ode45}}
    % x' = log (x), reset by log (sin (3 t)), both logged.
    reset.blocks = [B('Limited Integrator', struct ('initial', 0.25, 'lower', -0.5, 'upper', 0.9, ...
                                                    'reset', mode{1}{1}), 'x') ...
                    B('Function', [], 'ob_test_engine_log') B('Time', [], 't') B('Gain', 3, '3t') ...
                    B('Function', [], 'sin') B('Function', [], 'ob_test_engine_log') B('Scope', [], 'Scope')];
    reset.edges = [1 1 2 1; 2 1 1 1; 3 1 4 1; 4 1 5 1; 5 1 6 1; 6 1 1 2; 1 1 7 1];
    runs{end+1} = {reset, mode{1}{2}, mode{1}{1}};
  endfor
  for run = runs
    calls = cell (1, 2);
    modes = {true, 'engine'};
    results = cell (1, 2);
    for m = 1:2
      clear ob_accelerate ob_test_engine_log;   % no remembered program, no calls logged
      results{m} = ob_accelerate (run{1}{1}, 0:0.5:6, setfield (run{1}{2}, 'accelerate', modes{m}));
      calls{m} = ob_test_engine_log ();
    endfor
    label = sprintf ('%s, %d blocks', run{1}{2}.solver, numel (run{1}{1}.blocks));
    if (numel (run{1}) > 2), label = [label ', reset ' run{1}{3}]; endif
    assert (numel (calls{1}) > 20 && isequal (typecast (calls{1}, 'uint64'), typecast (calls{2}, 'uint64')), ...
            'call sequences differ (%s): %d and %d calls', label, numel (calls{1}), numel (calls{2}));
    [ok, detail] = ob_engine_compare (results{:});
    assert (ok, 'logged run (%s): %s', label, detail);
  endfor
  % A Function that keeps its matrix inputs (in a persistent) keeps their
  % values: the host passes it copies Octave owns.  The kept matrix changes
  % every call, so a buffer freed and reused could not pass for it.
  kept.blocks = [B('Time', [], 'T') B('Gain', [1 -2; 3 pi], 'G') ...
                 B('Function', [], 'ob_test_engine_keep') B('Scope', [], 'S')];
  kept.edges = [1 1 2 1; 1 1 3 1; 2 1 3 2; 3 1 4 1];
  ob_test_engine_keep ();
  ob_accelerate (kept, t, engine);
  ob_test_engine_keep ();
  [unused, info] = ob_accelerate (kept, t, engine);
  for k = 1:16, scrap = ones (2, 3) * k; endfor
  held = ob_test_engine_keep ();
  assert (info.reused_export && isequal (info.external_functions, {'ob_test_engine_keep'}) ...
          && isempty (info.translated_functions));
  assert (numel (held) >= 5);
  assert (all (cellfun (@(v) isequal (typecast (v{2}(:), 'uint64'), typecast (v{1} * [1; 3; -2; pi], 'uint64')), held)));
  printf ('Engine user Functions: ok (failure texts, edits, shadowing, call sequences, kept inputs)\n');
endfunction

function check_thread_probe (engine)
  % The C library on Octave's thread (programs with user Functions) and on
  % a worker thread created as the gateway's (per-model builds): the same
  % bits for every function and input, the same rounding mode and MXCSR
  % control bits; and the symmetry relations that the engine relies on
  % (odd and even functions exactly so).
  state = rand ('state');
  rand ('state', 11);
  x = [linspace(-20, 20, 40001), 10 .^ linspace(-300, 300, 20001), -(10 .^ linspace(-8, 8, 20001)), ...
       2 * rand(1, 20000) - 1, 1400 * (rand (1, 10000) - 0.5), 0, -0, Inf, -Inf, NaN, realmin, -realmin, ...
       realmin / 4, pi, -pi, 0.5, 1, -1, 2];
  rand ('state', state);
  s = feval (engine, 'probe', x);
  assert (isequal (fieldnames (s)', {'main', 'worker', 'round_main', 'round_worker', 'control_main', ...
                                     'control_worker'}));
  assert (isequal (size (s.main), [17 numel(x)]) && isequal (size (s.worker), size (s.main)), 'no worker thread');
  differ = any (typecast (s.main(:), 'uint64') != typecast (s.worker(:), 'uint64'));
  assert (! differ, 'thread probe: the threads differ');
  assert (s.round_main == s.round_worker, 'rounding modes %d and %d', s.round_main, s.round_worker);
  assert (s.control_main == s.control_worker, 'MXCSR control bits %d and %d', s.control_main, s.control_worker);
  % sin tan asin atan sinh tanh atan2(x, 0.7) odd; cos cosh pow(x, 10)
  % hypot(x, 0.7) even (both NaN counts as equal).
  negative = feval (engine, 'probe', -x).main;
  same = @(a, b) (isnan (a) & isnan (b)) | reshape (typecast (a(:), 'uint64') == typecast (b(:), 'uint64'), size (a));
  odd = [1 3 4 6 7 9 16]; even = [2 8 15 17];
  assert (all (all (same (s.main(odd, :), -negative(odd, :)))), 'thread probe: an odd function is not');
  assert (all (all (same (s.main(even, :), negative(even, :)))), 'thread probe: an even function is not');
  for bad = {[1; 2], single([1 2]), [1 2] + 1i}
    expect_error (@() feval (engine, 'probe', bad{1}), 'octave_blocks:accelerate', 'the probe needs a real double row');
  endfor
  expect_error (@() feval (engine, 'probes', 1), 'octave_blocks:accelerate', 'unknown engine entry');
  printf ('Engine thread probe: ok (%d inputs, 17 functions, rounding %d, MXCSR control %d)\n', ...
          numel (x), s.round_main, s.control_main);
endfunction

function check_probe (engine, fuzz)
  % Constant-libm probe: each pattern is run by the engine directly against
  % the per-model MEX's raw output.  A refused pattern (R9, and R12 of the
  % translated-power rule) is built with the rules off (informational:
  % evidence for the rules, and for relaxing them later); an accepted one
  % is built with the rules on and must be identical.  Translated patterns
  % (translate_functions) take the front end of run_engine (plan, the
  % interpreted initialization) and the call helper.
  % Some random3 models (a Step at an output time beside C library calls
  % on time) are run with the rule off as well (evidence, reported only).
  failures = {};
  for c = [ob_engine_cases('probe') ob_engine_cases('random3', min (fuzz, 10), 1)]
    if (! any (strcmp (c.expect, {'R9', 'R12', 'accept'}))), continue; endif
    accepted = strcmp (c.expect, 'accept');
    options = ob_solver_options (c.options);
    [plan, compiled] = ob_accelerate_plan (c.model, options, ob_accelerate_translations (c.model, options));
    code = ob_engine_build (c.model, compiled, plan, options, c.t, 1, [], struct ('libm_rule', accepted));
    [unused, info] = ob_accelerate (c.model, c.t, setfield (options, 'accelerate', true));
    helper = {};
    if (! isempty (plan.names)), helper = {@ob_accelerate_call}; endif
    [va, unused_ticks, sa, fa, na] = feval (info.mex, c.t, helper{:});
    [ve, unused_ticks, se, fe, ne] = feval (engine, code, c.t, helper{:});
    if (sa != 0 || se != 0)
      verdict = sprintf ('status %d / %d', sa, se);
    elseif (isequal (typecast (va(:), 'uint64'), typecast (ve(:), 'uint64')) && na == ne)
      verdict = 'identical';
    else
      differ = va != ve;
      verdict = sprintf ('differs in %d of %d values (max %.3g relative)', nnz (differ), numel (va), ...
                         max (abs (va(differ) - ve(differ)) ./ max (abs (va(differ)), realmin)));
    endif
    if (! isempty (code.folds)), verdict = sprintf ('%s, %d fold rows', verdict, columns (code.folds)); endif
    printf ('  probe %-32s %s%s\n', c.name, verdict, ifelse_text (accepted, ' (accepted)', ''));
    if (accepted && isempty (regexp (verdict, '^identical', 'once')))
      failures{end+1} = sprintf ('%s: %s', c.name, verdict);
    endif
  endfor
  assert (isempty (failures), 'accepted constant-libm probes differ:\n  %s', strjoin (failures, "\n  "));
endfunction

function check_validator (engine, mutations)
  % Corrupted programs raise octave_blocks:accelerate_engine_program (and
  % bad times octave_blocks:accelerate); Octave survives every one.
  cases = ob_engine_cases ('core');
  c = cases(strcmp ({cases.name}, 'limits_rk4'));
  options = ob_solver_options (c.options);
  [flat, signal_map, paths] = ob_compile_model (c.model);
  plan = struct ('exporter', 'flat', 'ids', zeros (1, 0), 'names', {{}});
  good = ob_engine_program (c.model, compiled_of (flat, signal_map, paths), plan, options);
  t = c.t;
  [unused, unused_ticks, status] = feval (engine, good, t);
  assert (status == 0);
  bad = 'octave_blocks:accelerate_engine_program';
  for name = fieldnames (good)'
    if (iscell (good.(name{1})))
      p = good; p.(name{1}) = zeros (1, 0);
    else
      p = good; p.(name{1}) = double (p.(name{1}));
      if (strcmp (class (good.(name{1})), 'double')), p.(name{1}) = int32 (p.(name{1})); endif
    endif
    invalid (engine, p, t, bad, ['class of ' name{1}]);
    p = rmfield (good, name{1});
    invalid (engine, p, t, bad, ['missing ' name{1}]);
  endfor
  invalid (engine, [good good], t, bad, 'struct array');
  invalid (engine, 1, t, bad, 'not a struct');
  p = good; p.ops = p.ops(1:9, :); invalid (engine, p, t, bad, 'ops rows');
  p = good; p.init = p.init([1 2], :); invalid (engine, p, t, bad, 'init rows');
  p = good; p.cont = [p.cont; p.cont(1, :)]; invalid (engine, p, t, bad, 'cont rows');
  for value = {1, 3}
    p = good; p.header(1) = value{1}; invalid (engine, p, t, bad, 'format');
  endfor
  p = good; p.header(2) = 5; invalid (engine, p, t, bad, 'solver');
  for value = {0, 2^27 + 1, -1}
    p = good; p.header(3) = value{1}; invalid (engine, p, t, bad, 'value count');
  endfor
  p = good; p.header(4) = p.header(3) + 1; invalid (engine, p, t, bad, 'state count');
  p = good; p.header = p.header(1:3); invalid (engine, p, t, bad, 'header size');
  for value = {0, 19, 99}
    p = good; p.ops(1, 1) = value{1}; invalid (engine, p, t, bad, 'opcode');
  endfor
  last = columns (good.ops);
  for field = 2:10
    for value = {-1, intmax('int32'), intmin('int32')}
      p = good; p.ops(field, last) = value{1};
      invalid (engine, p, t, bad, sprintf ('field %d = %d', field, value{1}));
    endfor
  endfor
  % A value written twice, read before it is computed, never computed.
  p = good; p.ops = [p.ops p.ops(:, 1)]; invalid (engine, p, t, bad, 'written twice');
  p = good; p.ops = p.ops(:, end:-1:1); invalid (engine, p, t, bad, 'read before write');
  p = good; p.ops = p.ops(:, 1:end-1); invalid (engine, p, t, bad, 'never computed');
  % Programs of other corpus cases (every opcode between them).
  programs = {good};
  stage2 = ob_engine_cases ('stage2');
  for name = {'functions_rk4', 'broadcast_rk4', 'arrays_rk4', 'stepped_ode45', 'stepped_endpoint', ...
              'signed_origin', 'mixed_rk4', ...
              'limited_matrix_ode45', 'major_hold_ode45', 'input_ports_rk4', 'delay_mixed_rk4', ...
              'delay_mixed_ode45'}
    if (any (strcmp ({cases.name}, name{1}))), c = cases(strcmp ({cases.name}, name{1}));
    else c = stage2(strcmp ({stage2.name}, name{1})); endif
    [flat, signal_map, paths] = ob_compile_model (c.model);
    programs{end+1} = ob_engine_program (c.model, compiled_of (flat, signal_map, paths), plan, ...
                                         ob_solver_options (c.options), struct ('t', c.t));
    [unused, unused_ticks, status] = feval (engine, programs{end}, c.t);
    assert (status == 0, '%s: status %d', name{1}, status);
  endfor
  % A program with user Functions (E_EXTERNAL).
  programs{end+1} = function_program ('external_matrix_pair');
  [unused, unused_ticks, status] = feval (engine, programs{end}, 0:0.1:1, @ob_accelerate_call);
  assert (status == 0, 'external_matrix_pair: status %d', status);
  % Translated Functions (E_TRANSLATED records with every binary VM op).
  programs{end+1} = function_program ('translated_pair');
  [unused, unused_ticks, status] = feval (engine, programs{end}, 0:0.1:1, @ob_accelerate_call);
  assert (status == 0, 'translated_pair: status %d', status);
  % Op-specific corruptions of every record: {row, value} pairs (rows are
  % the record fields, 1-based: opcode, dst, count, ...).
  checked = [];
  for q = 1:numel (programs)
    g = programs{q};
    for k = 1:columns (g.ops)
      op = g.ops(1, k);
      switch (op)
        case 3                                    % STEP endpoint mode
          edits = {{5, -1}, {5, 2}};
        case 6                                    % MUL: ac != br (or the count)
          edits = {{7, g.ops(7, k) + 1}};
        case 7                                    % BINARY
          edits = {{5, g.ops(3, k) + 1}, {7, 7}, {9, 7}, {7, -1}, {4, 0}, {4, 11}, {2, g.ops(6, k)}};
        case 8                                    % UNARY: ids, dst onto its source
          edits = {{4, 21}, {4, 0}, {2, g.ops(5, k)}};
        case {9, 10}                              % limits past the pool
          edits = {{5, numel(g.pool) - 1}, {5, numel(g.pool)}};
        case 11                                   % SWITCH control mode
          edits = {{6, 2}, {6, -1}};
        case 13                                   % RATE: block, held state, source
          edits = {{4, g.header(5)}, {5, g.header(4)}, {6, g.ops(2, k)}};
        case 14                                   % LIMITED: state, bounds
          edits = {{4, g.header(4)}, {5, numel(g.pool) - 1}};
        case 12                                   % REDUCE beyond the values, kind
          edits = {{6, g.header(3)}, {4, 0}, {4, 4}};
        case 15                                   % INPUT: outside the input buffer
          edits = {{4, -1}, {4, sum(g.inputs(4, :)) - g.ops(3, k) + 1}, {5, 1}};
        case 16                                   % DELAY: outside the delays, width
          edits = {{4, -1}, {4, columns(g.delays)}, {3, g.ops(3, k) + 1}, {5, 1}};
        case 17                                   % EXTERNAL: outside the table, size
          edits = {{4, -1}, {4, columns(g.ext)}, {3, g.ops(3, k) + 1}, {5, 1}};
        case 18                                   % TRANSLATED: count, host, VM range
          edits = {{3, 2}, {4, columns(g.ext)}, {5, -1}, {5, columns(g.vm)}, {6, 0}, {6, columns(g.vm) + 1}, {7, 1}};
        otherwise
          continue;
      endswitch
      checked = union (checked, op);
      for e = edits
        p = g; p.ops(e{1}{1}, k) = e{1}{2};
        invalid (engine, p, t, bad, sprintf ('program %d op %d record %d row %d = %d', ...
                                             q, op, k, e{1}{1}, e{1}{2}));
      endfor
    endfor
  endfor
  assert (isequal (checked(:)', [3 6:18]), 'op-specific corruptions missed opcodes %s', ...
          mat2str (setdiff ([3 6:18], checked)));
  p = good; p.pool = p.pool(1:end-1); invalid (engine, p, t, bad, 'pool too short');
  p = good; p.init(:, end+1) = p.init(:, 1); invalid (engine, p, t, bad, 'init overlap');
  p = good; p.cont(:, end+1) = p.cont(:, 1); invalid (engine, p, t, bad, 'cont overlap');
  p = good; p.steps = [p.steps NaN]; invalid (engine, p, t, bad, 'nonfinite step');
  p = good; p.steps = [1; 2]; invalid (engine, p, t, bad, 'steps column');
  p = good; p.ode(1) = 0; invalid (engine, p, t, bad, 'reltol');
  p = good; p.ode(2) = Inf; invalid (engine, p, t, bad, 'abstol');
  p = good; p.ode(3) = NaN; invalid (engine, p, t, bad, 'maxstep');
  p = good; p.pool = complex (p.pool); invalid (engine, p, t, bad, 'complex pool');
  p = good; p.pool = sparse (p.pool); invalid (engine, p, t, bad, 'sparse pool');
  for value = {[], [0 1] + 1i, single([0 1]), sparse([0 1])}
    invalid (engine, good, value{1}, 'octave_blocks:accelerate', 'times');
  endfor
  invalid (engine, good, [], 'octave_blocks:accelerate', 'no times', true);
  % Random mutations of int32 entries in valid corpus programs.
  state = rand ('state');
  rand ('state', 7);
  accepted = 0;
  unwind_protect
    for k = 1:mutations
      p = programs{randi (numel (programs))};
      fields = {'header', 'ops', 'init', 'cont', 'clocks', 'inherited', 'holds', 'resets', 'inputs', ...
                'delays', 'ext', 'ext_args', 'vm'};
      name = fields{randi (numel (fields))};
      if (isempty (p.(name))), continue; endif
      index = randi (numel (p.(name)));
      choices = [double(p.(name)(index)) + [-1 1 -2 2] 0 -1 2^31-1 -2^31 randi(64)];
      p.(name)(index) = int32 (choices(randi (numel (choices))));
      try
        arguments = {p, 0:0.25:1};
        if (! isempty (p.ext)), arguments{3} = @ob_accelerate_call; endif
        [unused, unused_ticks, status] = feval (engine, arguments{:});
        accepted += 1;
      catch err
        assert (strcmp (err.identifier, bad), 'mutation %d: %s: %s', k, err.identifier, err.message);
      end_try_catch
    endfor
  unwind_protect_cleanup
    rand ('state', state);
  end_unwind_protect
  printf ('Engine validator: ok (%d random mutations, %d still valid programs ran)\n', mutations, accepted);
  check_validator_stage2 (engine, plan);
  check_validator_ext (engine);
  check_validator_translated (engine);
endfunction

function code = function_program (name)
  % The program of a 'functions' case, as run_engine builds it.
  cases = ob_engine_cases ('functions');
  c = cases(strcmp ({cases.name}, name));
  options = ob_solver_options (c.options);
  [plan, compiled] = ob_accelerate_plan (c.model, options, ob_accelerate_translations (c.model, options));
  code = ob_engine_build (c.model, compiled, plan, options, c.t);
endfunction

function check_validator_ext (engine)
  % Stage 2 D: the ext, ext_args and names tables, the E_EXTERNAL record
  % and the call helper argument.  external_matrix_pair has one Function
  % (block 3) of the time and a 2x2 constant, with a 2x2 output.
  m = function_program ('external_matrix_pair');
  t = 0:0.1:1;
  helper = @ob_accelerate_call;
  [unused, unused_ticks, status] = feval (engine, m, t, helper);
  assert (status == 0);
  assert (isequal (m.ext, int32 ([2; 2; 2; 2])) && isequal (m.ext_args(2:3, :), int32 ([1 2; 1 2])) ...
          && isequal (m.names, {'ob_test_engine_affine'}), 'external_matrix_pair tables');
  V = double (m.header(3)); N = double (m.header(5));
  k = find (m.ops(1, :) == 17);
  assert (numel (k) == 1);
  checks = {};
  p = m; p.ext = p.ext(1:3, :); checks(end+1, :) = {p, 'field ext must have 4 rows'};
  p = m; p.ext = double (p.ext); checks(end+1, :) = {p, 'field ext must be a real full int32 matrix'};
  p = m; p.ext_args = p.ext_args(1:2, :); checks(end+1, :) = {p, 'field ext_args must have 3 rows'};
  checks(end+1, :) = {rmfield(m, 'names'), 'field names is missing'};
  p = m; p.names = 'ob_test_engine_affine'; checks(end+1, :) = {p, 'field names must be a cell array of function names'};
  p = m; p.names = {}; checks(end+1, :) = {p, 'names needs one function name per ext entry'};
  p = m; p.names = {'a', 'b'}; checks(end+1, :) = {p, 'names needs one function name per ext entry'};
  for value = {'1abc', 'a-b', '', 'a b', repmat('a', 1, 64), 1, ['ab'; 'cd'], "ok\n", '_a'}
    p = m; p.names = value(1); checks(end+1, :) = {p, 'names entry 1: not a valid function name'};
  endfor
  for value = {-1, N}
    p = m; p.ext(1) = value{1}; checks(end+1, :) = {p, 'ext entry 1: block outside the blocks'};
  endfor
  for value = {0, -1, -65}
    p = m; p.ext(2) = value{1}; checks(end+1, :) = {p, 'ext entry 1: arity must be positive'};
  endfor
  for row = [3 4]
    p = m; p.ext(row) = -1; checks(end+1, :) = {p, 'ext entry 1: output shape must be nonnegative'};
  endfor
  % Both too few and too many arguments for this table are invalid.
  % A complete 65-input table is exercised separately by the corpus.
  for arity = [1 65]
    p = m; p.ext(2) = arity; checks(end+1, :) = {p, 'ext_args needs one column per argument'};
  endfor
  p = m; p.ext_args(:, end+1) = p.ext_args(:, 1); checks(end+1, :) = {p, 'ext_args needs one column per argument'};
  p = m; p.ext_args(2, 1) = -1; checks(end+1, :) = {p, 'ext_args entry 1: argument shape must be nonnegative'};
  for value = {V, -1, V - 3}
    p = m; p.ext_args(1, 2) = value{1}; checks(end+1, :) = {p, 'ext_args entry 2: argument outside the values'};
  endfor
  at = @(text) sprintf ('op entry %d: %s', k, text);
  for value = {1, -1}
    p = m; p.ops(4, k) = value{1}; checks(end+1, :) = {p, at('user Function outside the ext table')};
  endfor
  p = m; p.ext(3) = 1; checks(end+1, :) = {p, at('count must be the Function''s output size')};
  p = m; p.ops(5, k) = 1; checks(end+1, :) = {p, at('unused field is not 0')};
  % An argument that is the record's own output (written after it).
  p = m; p.ext_args(1, 2) = p.ops(2, k); checks(end+1, :) = {p, at('reads a value before it is computed')};
  for q = 1:rows (checks)
    invalid_text (engine, checks{q, 1}, t, checks{q, 2});
  endfor
  % The helper comes exactly with user Functions, as a function handle.
  [flat, signal_map, paths] = ob_compile_model (ob_oscillator ());
  plain = ob_engine_program (ob_oscillator (), compiled_of (flat, signal_map, paths), ...
                             struct ('exporter', 'flat', 'ids', zeros (1, 0), 'names', {{}}), ob_solver_options ());
  expect_error (@() feval (engine, m, t), 'octave_blocks:accelerate', ...
                'a program with user Functions needs the call helper');
  expect_error (@() feval (engine, plain, t, helper), 'octave_blocks:accelerate', ...
                'a program without user Functions takes no call helper');
  expect_error (@() feval (engine, m, t, 'ob_accelerate_call'), 'octave_blocks:accelerate', ...
                'the call helper must be a function handle');
  expect_error (@() feval (engine, m, t, helper, 1), 'octave_blocks:accelerate', 'expected a program');
  printf ('Engine validator (user Functions): ok (%d checks)\n', rows (checks) + 4);
endfunction

function check_validator_translated (engine)
  % Stage 2 E: the vm and folds tables and the E_TRANSLATED record, each
  % rule with its message.  translated_pair has one translated Function
  % (block 6) of u and cos (t) whose VM uses every binary op.
  m = function_program ('translated_pair');
  t = 0:0.1:1;
  [unused, unused_ticks, status] = feval (engine, m, t, @ob_accelerate_call);
  assert (status == 0);
  k = find (m.ops(1, :) == 18);
  assert (numel (k) == 1 && isempty (m.folds) && columns (m.vm) == m.ops(6, k), 'translated_pair program');
  L = columns (m.vm); np = numel (m.pool);
  at = @(text) sprintf ('op entry %d: %s', k, text);
  lit = find (m.vm(1, :) == 1, 1); in = find (m.vm(1, :) == 2, 1); add = find (m.vm(1, :) == 3, 1);
  checks = {};
  p = m; p.vm = p.vm(1, :); checks(end+1, :) = {p, 'field vm must have 2 rows'};
  p = m; p.vm = double (p.vm); checks(end+1, :) = {p, 'field vm must be a real full int32 matrix'};
  checks(end+1, :) = {rmfield(m, 'vm'), 'field vm is missing'};
  checks(end+1, :) = {rmfield(m, 'folds'), 'field folds is missing'};
  p = m; p.folds = int32 ([1; 2; 3; 8]); checks(end+1, :) = {p, 'field folds must be a real full double matrix'};
  p = m; p.folds = [1; 2; 3]; checks(end+1, :) = {p, 'field folds must have 4 rows'};
  for value = {0, 2, NaN}
    p = m; p.folds = [value{1}; 2; 3; 8]; checks(end+1, :) = {p, 'folds entry 1: unknown function (1 is the translated power)'};
  endfor
  for row = 2:4
    p = m; p.folds = [1; 2; 3; 8]; p.folds(row) = NaN; checks(end+1, :) = {p, 'folds entry 1: NaN operand or value'};
  endfor
  p = m; p.ops(3, k) = 2; checks(end+1, :) = {p, at('a translated Function has one value')};
  for value = {-1, 1}
    p = m; p.ops(4, k) = value{1}; checks(end+1, :) = {p, at('user Function outside the ext table')};
  endfor
  p = m; p.ext(3) = 2; checks(end+1, :) = {p, at('a translated Function''s output must be 1x1')};
  p = m; p.ext_args(3, 1) = 2; checks(end+1, :) = {p, at('a translated Function''s arguments must be 1x1')};
  p = m; p.ext_args(1, 2) = p.ops(2, k); checks(end+1, :) = {p, at('reads a value before it is computed')};
  for edit = {{5, -1}, {5, L}, {6, 0}, {6, L + 1}}
    p = m; p.ops(edit{1}{1}, k) = edit{1}{2}; checks(end+1, :) = {p, at('VM code outside the vm table')};
  endfor
  p = m; p.ops(7, k) = 1; checks(end+1, :) = {p, at('unused field is not 0')};
  for value = {0, 14, -1}
    p = m; p.vm(1, 1) = value{1}; checks(end+1, :) = {p, at('unknown VM op')};
  endfor
  for value = {-1, np}
    p = m; p.vm(2, lit) = value{1}; checks(end+1, :) = {p, at('VM literal outside the pool')};
  endfor
  for value = {-1, 2}
    p = m; p.vm(2, in) = value{1}; checks(end+1, :) = {p, at('VM input outside the arguments')};
  endfor
  for value = {0, 19}
    p = m; p.vm(:, 1) = [8; value{1}]; checks(end+1, :) = {p, at('VM function outside 1..18')};
  endfor
  p = m; p.vm(2, add) = 1; checks(end+1, :) = {p, at('unused VM argument is not 0')};
  p = m; p.vm(:, 1) = [3; 0]; checks(end+1, :) = {p, at('VM stack underflow')};
  p = m; p.vm(:, end) = [1; 0]; checks(end+1, :) = {p, at('VM code must leave one value')};
  deep = [repmat([2; 0], 1, 257) repmat([3; 0], 1, 256)];
  p = m; p.vm = int32 (deep); p.ops(6, k) = columns (deep); checks(end+1, :) = {p, at('VM stack deeper than 256')};
  for q = 1:rows (checks)
    invalid_text (engine, checks{q, 1}, t, checks{q, 2});
  endfor
  % 256 slots are allowed.
  p = m; p.vm = int32 ([repmat([2; 0], 1, 256) repmat([3; 0], 1, 255)]); p.ops(6, k) = columns (p.vm);
  [unused, unused_ticks, status] = feval (engine, p, t, @ob_accelerate_call);
  assert (status == 0, '256 VM slots: status %d', status);
  printf ('Engine validator (translated Functions): ok (%d checks)\n', rows (checks) + 1);
endfunction

function tally = check_translated (tally, engine)
  % Stage 2 E beyond the corpus: fold verification (a fold row the C
  % library does not match stops the engine before it runs: status 11, the
  % row and the library's value; ob_accelerate words it as R13), the
  % mackey term's fold row, and the calls of translated Functions whose C
  % value is NaN or Inf (the host calls the Octave function: the same
  % number of calls as accelerate = true).
  bench = ob_engine_cases ('benchmarks');
  c = bench(strcmp ({bench.name}, 'mackey_rk4_translate'));
  options = ob_solver_options (c.options);
  [plan, compiled] = ob_accelerate_plan (c.model, options, ob_accelerate_translations (c.model, options));
  [code, unused_generated, unused_summary, meta] = ob_engine_build (c.model, compiled, plan, options, c.t);
  assert (isequal (code.folds, [1; 0.5; 10; 0.0009765625]) && isequal (meta.fold_blocks, 3) ...
          && isequal (meta.translated, 3), 'mackey fold row');
  t = 0:1:5;
  [values, ticks, status, failed, steps, message, call] = feval (engine, code, t, @ob_accelerate_call);
  assert (status == 0 && failed == 0 && call == 0 && isempty (message));
  wrong = code;
  wrong.folds(:, 2) = [1; 2; 3; 8];
  wrong.folds(4, 1) = 0.0009765625 * (1 + eps);
  [values, ticks, status, failed, steps, message, call] = feval (engine, wrong, t, @ob_accelerate_call);
  assert (status == 11 && failed == 0 && call == 1 && steps == 0 && ! any (values(:)), ...
          'fold mismatch: status %d, failed %d, call %d', status, failed, call);
  assert (str2double (message) == 0.0009765625, 'fold message %s', message);
  % The second row (exact) passes, so the first wrong row is named.
  wrong.folds(4, 1) = 0.0009765625;
  wrong.folds(4, 2) = -8;
  [unused, unused_ticks, status, unused_failed, unused_steps, message, call] = feval (engine, wrong, t, @ob_accelerate_call);
  assert (status == 11 && call == 2 && str2double (message) == 8, 'second fold row: %d %d %s', status, call, message);
  meta.fold_names{2} = meta.fold_names{1}; meta.fold_locations{2} = meta.fold_locations{1};
  text = ob_engine_fold_reason (meta, wrong.folds, 2, message);
  assert (strcmp (text, ['Function ''ob_bench_mackey_term'' (block 3) raises 2 to the power 3 in its ' ...
                         'translated C, which GCC may evaluate exactly as -8 in the per-model C, but this ' ...
                         'C library returns 8; the engine could differ from accelerate=true in the last ' ...
                         'bit (constant-libm rule)']), text);
  assert (! isempty (strfind (text, reason_text ('R13'))));
  % Translated Functions with NaN fallbacks call Octave as often in both
  % modes (counted by the profiler: the functions cannot log, or they would
  % not be translated).
  cases = ob_engine_cases ('functions');
  for name = {'translated_sqrt', 'translated_nanmax', 'translated_not_scalar'}
    c = cases(strcmp ({cases.name}, name{1}));
    counts = zeros (1, 2);
    modes = {true, 'engine'};
    for m = 1:2
      clear ob_accelerate;
      profile clear; profile on;
      ob_accelerate (c.model, c.t, setfield (c.options, 'accelerate', modes{m}));
      profile off;
      table = profile ('info').FunctionTable;
      counts(m) = sum ([table(strncmp ({table.FunctionName}, 'ob_test_engine_', 15)).NumCalls]);
    endfor
    assert (counts(1) > 1 && counts(1) == counts(2), '%s: %d and %d calls', name{1}, counts(1), counts(2));
  endfor
  profile clear;
  printf ('Engine translated Functions: ok (fold verification, R13 text, fallback calls)\n');
endfunction

function check_validator_stage2 (engine, plan)
  % Every Stage-2 validator rule, with its message: clocks, inherited
  % discrete states, holds, resets, the Limited Integrator cont entries and
  % the E_RATE and E_LIMITED records.
  cases = ob_engine_cases ('stage2');
  build = @(name) stage2_program (cases(strcmp ({cases.name}, name)), plan);
  [m, t] = build ('mixed_rk4');
  [unused, unused_ticks, status] = feval (engine, m, t);
  assert (status == 0);
  assert (columns (m.clocks) >= 1 && columns (m.inherited) >= 1 && columns (m.holds) >= 1 ...
          && columns (m.resets) >= 2, 'mixed_rk4 lost a table');
  V = double (m.header(3)); S = double (m.header(4)); N = double (m.header(5));
  P = numel (m.pool);
  checks = {};
  % Header and table shapes.
  checks(end+1, :) = {setfield(m, 'header', m.header(1:4)), 'header needs 5 elements'};
  p = m; p.header(1) = 1; checks(end+1, :) = {p, 'unknown format'};
  p = m; p.header(1) = 3; checks(end+1, :) = {p, 'unknown format'};
  for value = {0, 2^27 + 1}
    p = m; p.header(5) = value{1}; checks(end+1, :) = {p, 'block count outside 1..2^27'};
  endfor
  for name = {'clocks', 'inherited', 'holds', 'resets', 'clock_times'}
    p = m; p.(name{1}) = p.(name{1})(1:end-1, :);
    checks(end+1, :) = {p, sprintf('field %s must have', name{1})};
  endfor
  for name = {'clocks', 'inherited', 'holds', 'resets'}
    p = m; p.(name{1}) = double (p.(name{1})); checks(end+1, :) = {p, sprintf('field %s must be', name{1})};
  endfor
  for name = {'clock_times', 'close'}
    p = m; p.(name{1}) = int32 (p.(name{1})); checks(end+1, :) = {p, sprintf('field %s must be', name{1})};
  endfor
  % E_RATE and E_LIMITED records.
  rate = find (m.ops(1, :) == 13, 1); limited = find (m.ops(1, :) == 14, 1);
  p = m; p.ops(4, rate) = N; checks(end+1, :) = {p, 'Rate Transition block outside the blocks'};
  p = m; p.ops(4, rate) = -1; checks(end+1, :) = {p, 'Rate Transition block outside the blocks'};
  p = m; p.ops(5, rate) = S; checks(end+1, :) = {p, 'held state outside the states'};
  p = m; p.ops(6, rate) = V; checks(end+1, :) = {p, 'source outside the values'};
  p = m; p.ops(6, rate) = p.ops(2, rate); checks(end+1, :) = {p, 'reads a value before it is computed'};
  p = m; p.ops(7, rate) = 1; checks(end+1, :) = {p, 'unused field is not 0'};
  p = m; p.ops(4, limited) = S; checks(end+1, :) = {p, 'limited state outside the states'};
  p = m; p.ops(5, limited) = P - 1; checks(end+1, :) = {p, 'bounds outside the pool'};
  p = m; p.ops(6, limited) = 1; checks(end+1, :) = {p, 'unused field is not 0'};
  % Initial states.
  p = m; p.init = p.init(:, 1:end-1); checks(end+1, :) = {p, 'init does not cover every state'};
  % Resets.
  p = m; p.resets(1, 1) = V; checks(end+1, :) = {p, 'resets entry 1: signal outside the values'};
  for value = {0, 6}
    p = m; p.resets(2, 1) = value{1}; checks(end+1, :) = {p, 'resets entry 1: unknown reset mode'};
  endfor
  p = m; p.resets(4, 1) = 0; checks(end+1, :) = {p, 'resets entry 1: count must be positive'};
  p = m; p.resets(3, 1) = S; checks(end+1, :) = {p, 'resets entry 1: state outside the states'};
  p = m; p.resets(5, 1) = P; checks(end+1, :) = {p, 'resets entry 1: initial value outside the pool'};
  % Continuous entries: an Integrator (limited 0) and Limited Integrators.
  plain = find (m.cont(5, :) == 0, 1); li = find (m.cont(5, :) == 1 & m.cont(6, :) == 1, 1);
  assert (! isempty (plain) && ! isempty (li), 'mixed_rk4 lost a cont entry');
  at = @(k, text) sprintf ('cont entry %d: %s', k, text);
  p = m; p.cont(:, end+1) = p.cont(:, li); checks(end+1, :) = {p, at(columns (p.cont), 'states overlap')};
  p = m; p.cont(3, li) = V; checks(end+1, :) = {p, at(li, 'input outside the values')};
  p = m; p.cont(4, li) = V; checks(end+1, :) = {p, at(li, 'output outside the values')};
  p = m; p.cont(5, li) = 2; checks(end+1, :) = {p, at(li, 'limited must be 0 or 1')};
  p = m; p.cont(6, li) = 2; checks(end+1, :) = {p, at(li, 'level must be 0 or 1')};
  p = m; p.cont(7, li) = columns (m.resets); checks(end+1, :) = {p, at(li, 'reset index outside the resets')};
  p = m; p.cont(7, li) = -2; checks(end+1, :) = {p, at(li, 'reset index outside the resets')};
  p = m; p.cont(8, li) = P - 1; checks(end+1, :) = {p, at(li, 'bounds outside the pool')};
  p = m; p.cont(7, li) = -1; checks(end+1, :) = {p, at(li, 'a level reset needs a reset entry')};
  for e = {{6, 1}, {7, 0}, {8, 0}}
    p = m; p.cont(e{1}{1}, plain) = e{1}{2};
    checks(end+1, :) = {p, at(plain, 'an Integrator entry has no bounds or reset')};
  endfor
  % Clocks and inherited discrete states.
  for name = {'clocks', 'inherited'}
    table = name{1};
    entry = @(text) sprintf ('%s entry 1: %s', table, text);
    p = m; p.(table)(1, 1) = N; checks(end+1, :) = {p, entry('block outside the blocks')};
    p = m; p.(table)(1, 1) = -1; checks(end+1, :) = {p, entry('block outside the blocks')};
    p = m; p.(table)(2, 1) = 3 - strcmp (table, 'inherited'); checks(end+1, :) = {p, entry('unknown kind')};
    p = m; p.(table)(2, 1) = -1; checks(end+1, :) = {p, entry('unknown kind')};
    p = m; p.(table)(4, 1) = 0; checks(end+1, :) = {p, entry('count must be positive')};
    p = m; p.(table)(3, 1) = S; checks(end+1, :) = {p, entry('state outside the states')};
    p = m; p.(table)(5, 1) = V; checks(end+1, :) = {p, entry('source outside the values')};
    p = m; p.(table) = [p.(table) p.(table)(:, 1)];
    if (strcmp (table, 'clocks')), p.clock_times = [p.clock_times p.clock_times(:, 1)]; endif
    checks(end+1, :) = {p, sprintf('%s entry %d: blocks must increase', table, columns (p.(table)))};
  endfor
  p = m; p.clock_times(:, end+1) = 1; checks(end+1, :) = {p, 'clock_times needs one column per clock'};
  for value = {0, -1, Inf, NaN}
    p = m; p.clock_times(1, 1) = value{1};
    checks(end+1, :) = {p, 'clock_times entry 1: period must be finite and positive'};
  endfor
  for value = {-1, m.clock_times(1, 1), Inf, NaN}
    p = m; p.clock_times(2, 1) = value{1}; checks(end+1, :) = {p, 'clock_times entry 1: offset outside [0, period)'};
  endfor
  for value = {zeros(1, 0), [1 2]}
    p = m; p.close = value{1}; checks(end+1, :) = {p, 'close must have one element exactly when there are clocks'};
  endfor
  for value = {-1, -realmin, -Inf, Inf, NaN}
    p = m; p.close = value{1}; checks(end+1, :) = {p, 'close must be finite and nonnegative'};
  endfor
  % Holds.
  p = m; p.holds(1, 1) = N; checks(end+1, :) = {p, 'holds entry 1: block outside the blocks'};
  p = m; p.holds(1, 1) = -1; checks(end+1, :) = {p, 'holds entry 1: block outside the blocks'};
  p = m; p.holds(2, 1) = 2; checks(end+1, :) = {p, 'holds entry 1: major must be 0 or 1'};
  % A major-step hold (ode45, finite maxstep) without a clock.
  [major, major_t] = build ('major_hold_ode45');
  [unused, unused_ticks, status] = feval (engine, major, major_t);
  assert (status == 0 && any (major.holds(2, :)), 'major_hold_ode45 lost its major hold');
  p = major; p.clocks = zeros (5, 0, 'int32'); p.clock_times = zeros (2, 0); p.close = zeros (1, 0);
  checks(end+1, :) = {p, 'a major-step hold needs a clock'};
  for k = 1:rows (checks)
    invalid_text (engine, checks{k, 1}, t, checks{k, 2});
  endfor
  % The same major flag without a finite maxstep (or with rk4) runs: no
  % major bound then.
  p = major; p.clocks = zeros (5, 0, 'int32'); p.clock_times = zeros (2, 0); p.close = zeros (1, 0);
  p.ode(3) = Inf;
  [unused, unused_ticks, status] = feval (engine, p, major_t);
  assert (status == 0);
  printf ('Engine validator (stage 2): ok (%d rules)\n', rows (checks));
  check_validator_inputs (engine, plan, build);
endfunction

function check_validator_inputs (engine, plan, build)
  % Stage 2 B: the input tables and the E_INPUT record.  input_ports_rk4
  % has a 2x2 linear zero_after port, a repeating 1x3 port and a scalar
  % zoh port.
  [m, t] = build ('input_ports_rk4');
  [unused, unused_ticks, status] = feval (engine, m, t);
  assert (status == 0);
  assert (isequal (m.inputs([5 6 7], :), int32 ([1 0 0; 1 0 0; 0 1 0])), 'input_ports_rk4 lost a table');
  P = numel (m.pool);
  total = sum (m.inputs(4, :));
  checks = {};
  p = m; p.inputs = p.inputs(1:7, :); checks(end+1, :) = {p, 'field inputs must have 8 rows'};
  p = m; p.inputs = double (p.inputs); checks(end+1, :) = {p, 'field inputs must be a real full int32 matrix'};
  at = @(k, text) sprintf ('inputs entry %d: %s', k, text);
  p = m; p.inputs(2, 1) = 0; checks(end+1, :) = {p, at(1, 'rows must be positive')};
  p = m; p.inputs(4, 3) = 0; checks(end+1, :) = {p, at(3, 'components must be positive')};
  p = m; p.inputs(1, 1) = P - 1; checks(end+1, :) = {p, at(1, 'times outside the pool')};
  p = m; p.inputs(1, 1) = -1; checks(end+1, :) = {p, at(1, 'times outside the pool')};
  p = m; p.inputs(3, 2) = P - 2; checks(end+1, :) = {p, at(2, 'values outside the pool')};
  p = m; p.inputs(2, 1) = intmax ('int32'); checks(end+1, :) = {p, at(1, 'times outside the pool')};
  t1 = double (m.inputs(1, 1)) + 1; v3 = double (m.inputs(3, 3)) + 1;
  p = m; p.pool(t1 + 1) = p.pool(t1) - 1; checks(end+1, :) = {p, at(1, 'times must be nondecreasing')};
  p = m; p.pool(t1) = NaN; checks(end+1, :) = {p, at(1, 'times must be finite')};
  p = m; p.pool(t1 + 3) = Inf; checks(end+1, :) = {p, at(1, 'times must be finite')};
  p = m; p.pool(v3 + 1) = -Inf; checks(end+1, :) = {p, at(3, 'values must be finite')};
  p = m; p.pool(v3) = NaN; checks(end+1, :) = {p, at(3, 'values must be finite')};
  for row = 5:7
    for value = {2, -1}
      p = m; p.inputs(row, 3) = value{1};
      checks(end+1, :) = {p, at(3, 'linear, zero_after and repeat must be 0 or 1')};
    endfor
  endfor
  for row = [5 6]
    p = m; p.inputs(row, 2) = 1; checks(end+1, :) = {p, at(2, 'a repeating table must be zoh without zero_after')};
  endfor
  p = m; p.inputs(8, 2) = P; checks(end+1, :) = {p, at(2, 'repeat step outside the pool')};
  p = m; p.inputs(8, 2) = -1; checks(end+1, :) = {p, at(2, 'repeat step outside the pool')};
  step = double (m.inputs(8, 2)) + 1;
  for value = {0, -0.25, Inf, NaN}
    p = m; p.pool(step) = value{1}; checks(end+1, :) = {p, at(2, 'repeat step must be finite and positive')};
  endfor
  p = m; p.inputs(8, 1) = 0; checks(end+1, :) = {p, at(1, 'step pool offset must be -1 without repeat')};
  p = m; p.inputs(7, 1) = 1; p.inputs(5:6, 1) = 0;
  checks(end+1, :) = {p, at(1, 'repeat step outside the pool')};
  % E_INPUT records: outside the input buffer (also with no tables at all).
  input = find (m.ops(1, :) == 15, 1);
  p = m; p.ops(4, input) = total; checks(end+1, :) = {p, 'input outside the input values'};
  p = m; p.inputs = zeros (8, 0, 'int32'); checks(end+1, :) = {p, 'input outside the input values'};
  p = m; p.ops(5, input) = 1; checks(end+1, :) = {p, 'unused field is not 0'};
  for k = 1:rows (checks)
    invalid_text (engine, checks{k, 1}, t, checks{k, 2});
  endfor
  % A valid variation runs: zero_after on the scalar port.
  p = m; p.inputs(6, 3) = 1;
  [unused, unused_ticks, status] = feval (engine, p, t);
  assert (status == 0);
  printf ('Engine validator (inputs): ok (%d rules)\n', rows (checks));
  check_validator_delays (engine, build);
endfunction

function check_validator_delays (engine, build)
  % Stage 2 C: the delays table, delay_time, delay_shortest and the E_DELAY
  % record.  delay_mixed_rk4 has a scalar delay (0.3) and a 2-wide delay
  % (0.45) of a scalar input.
  [m, t] = build ('delay_mixed_rk4');
  [unused, unused_ticks, status] = feval (engine, m, t);
  assert (status == 0);
  assert (isequal (m.delays([1 2], :), int32 ([1 2; 1 1])) && isequal (m.delay_time, [0.3 0.45]) ...
          && m.delay_shortest == 0.3, 'delay_mixed_rk4 lost a delay');
  V = double (m.header(3)); P = numel (m.pool);
  capacity = double (m.delays(4, :));
  checks = {};
  p = m; p.delays = p.delays(1:6, :); checks(end+1, :) = {p, 'field delays must have 7 rows'};
  p = m; p.delays = double (p.delays); checks(end+1, :) = {p, 'field delays must be a real full int32 matrix'};
  for name = {'delay_time', 'delay_shortest'}
    p = m; p.(name{1}) = int32 (p.(name{1})); checks(end+1, :) = {p, sprintf('field %s must be', name{1})};
  endfor
  p = m; p.delay_time = p.delay_time(1); checks(end+1, :) = {p, 'delay_time needs one element per delay'};
  p = m; p.delay_time = p.delay_time(:); checks(end+1, :) = {p, 'delay_time must be a row'};
  for value = {zeros(1, 0), [0.3 0.3]}
    p = m; p.delay_shortest = value{1};
    checks(end+1, :) = {p, 'delay_shortest must have one element exactly when there are delays'};
  endfor
  p = m; p.delays = zeros (7, 0, 'int32'); p.delay_time = zeros (1, 0);
  checks(end+1, :) = {p, 'delay_shortest must have one element exactly when there are delays'};
  for value = {0.45, 0.2, -0}
    p = m; p.delay_shortest = value{1}; checks(end+1, :) = {p, 'delay_shortest must be the shortest delay'};
  endfor
  at = @(k, text) sprintf ('delays entry %d: %s', k, text);
  for value = {0, -1, 2^27 + 1}
    p = m; p.delays(1, 1) = value{1}; checks(end+1, :) = {p, at(1, 'width outside 1..2^27')};
  endfor
  p = m; p.delays(2, 2) = 3; checks(end+1, :) = {p, at(2, 'input width must be 1 or the width')};
  p = m; p.delays(2, 2) = 0; checks(end+1, :) = {p, at(2, 'input width must be 1 or the width')};
  for value = {V, -1}
    p = m; p.delays(3, 1) = value{1}; checks(end+1, :) = {p, at(1, 'source outside the values')};
  endfor
  p = m; p.delays(2, 2) = 2; p.delays(3, 2) = V - 1; checks(end+1, :) = {p, at(2, 'source outside the values')};
  for value = {1, 0, -5}
    p = m; p.delays(4, 1) = value{1}; checks(end+1, :) = {p, at(1, 'capacity must be at least 2')};
  endfor
  for value = {P - 1, -1}
    p = m; p.delays(5, 2) = value{1}; checks(end+1, :) = {p, at(2, 'initial value outside the pool')};
  endfor
  p = m; p.delays(6, 1) = 1; checks(end+1, :) = {p, at(1, 'sample offset does not follow the capacities')};
  p = m; p.delays(4, 1) += 1; checks(end+1, :) = {p, at(2, 'sample offset does not follow the capacities')};
  p = m; p.delays(7, 2) += 1; checks(end+1, :) = {p, at(2, 'value offset does not follow the capacities')};
  p = m; p.delays(7, 1) = -1; checks(end+1, :) = {p, at(1, 'value offset does not follow the capacities')};
  p = m; p.delays(4, 2) = 2^24; checks(end+1, :) = {p, at(2, 'histories exceed 2^28 bytes')};
  p = m; p.delays(4, 2) = intmax ('int32'); checks(end+1, :) = {p, at(2, 'histories exceed 2^28 bytes')};
  for value = {0, -0.3, Inf, NaN}
    p = m; p.delay_time(2) = value{1};
    checks(end+1, :) = {p, 'delay_time entry 2: delay must be finite and positive'};
  endfor
  % E_DELAY records.
  delay = find (m.ops(1, :) == 16);
  wide = delay(m.ops(4, delay) == 1);
  p = m; p.ops(4, wide) = 2; checks(end+1, :) = {p, 'delay outside the delays'};
  p = m; p.ops(4, wide) = -1; checks(end+1, :) = {p, 'delay outside the delays'};
  p = m; p.ops(4, wide) = 0; checks(end+1, :) = {p, 'count must be the delay width'};
  p = m; p.ops(5, wide) = 1; checks(end+1, :) = {p, 'unused field is not 0'};
  for k = 1:rows (checks)
    invalid_text (engine, checks{k, 1}, t, checks{k, 2});
  endfor
  % Valid variations run: any capacity of at least 2 (small ones overflow:
  % status 5, OB_DELAY_OVERFLOW, never a crash), the scalar delay's
  % initial output from another pool value, and the ode45 program's
  % accepted-point scratch with tiny capacities.
  [m45, t45] = build ('delay_mixed_ode45');
  programs = {m, m45};
  times = {t, t45};
  for q = 1:2
    for small = [2 3 5 64]
      p = programs{q};
      p.delays(4, :) = small;
      p.delays(6, :) = (0:columns (p.delays) - 1) * small;
      p.delays(7, :) = [0 cumsum(small * double (p.delays(1, 1:end-1)))];
      [unused, unused_ticks, status] = feval (engine, p, times{q});
      assert (any (status == [0 5]), 'capacity %d: status %d', small, status);
    endfor
  endfor
  p = m; p.delays(5, 1) = 0;
  [unused, unused_ticks, status] = feval (engine, p, t);
  assert (status == 0);
  printf ('Engine validator (delays): ok (%d rules, capacities from 2 run)\n', rows (checks));
endfunction

function tally = check_capacity (tally)
  % Transport Delay capacity reruns (the per-model loop: double every
  % history after OB_DELAY_OVERFLOW, up to retries times and the export
  % size limit), against accelerate = true.  Delayed jumps through two
  % incommensurate delays outgrow the first capacities.
  cases = ob_engine_cases ('stage2');
  pick = @(name) cases(strcmp ({cases.name}, name));
  jumps = pick ('delay_jump_feedback');
  % retries 0: the same capacity error, without enlargement (the session
  % memo, which holds the enlarged corpus program, cleared first).
  clear ob_accelerate;
  [ea, ee] = both_errors (jumps.model, jumps.t, jumps.options, 0);
  assert (strcmp (ee.identifier, 'octave_blocks:accelerate_capacity'), ee.message);
  assert (! isempty (strfind (ee.message, 'after 0 enlargements;')), ee.message);
  tally.parity += 1;
  % Default retries: identical results, enlargements and capacities; a
  % warm call reuses the enlarged program (no enlargement then).
  options = jumps.options; options.accelerate = true;
  [ra, ia] = ob_accelerate (jumps.model, jumps.t, options);
  options.accelerate = 'engine';
  [re, ie] = ob_accelerate (jumps.model, jumps.t, options);
  [ok, detail] = ob_engine_compare (ra, re);
  assert (ok, 'delay_jump_feedback: %s', detail);
  assert (ie.capacity_retries == ia.capacity_retries && ie.capacity_retries > 0 ...
          && isequal (ie.delay_capacity, ia.delay_capacity), 'retries %d / %d, capacity %s / %s', ...
          ia.capacity_retries, ie.capacity_retries, mat2str (ia.delay_capacity), mat2str (ie.delay_capacity));
  [again, warm] = ob_accelerate (jumps.model, jumps.t, options);
  assert (warm.reused_export && warm.capacity_retries == 0 && warm.program_time == 0 ...
          && isequal (warm.delay_capacity, ie.delay_capacity), 'warm call: retries %d, capacity %s', ...
          warm.capacity_retries, mat2str (warm.delay_capacity));
  assert (ob_engine_compare ('same_bits', again, re), 'the warm call differs');
  options.accelerate = true;
  [unused, warm_true] = ob_accelerate (jumps.model, jumps.t, options);
  assert (warm_true.capacity_retries == warm.capacity_retries ...
          && isequal (warm_true.delay_capacity, warm.delay_capacity), 'warm calls report differently');
  tally.accepted += 1;
  % ode45 accepted points beyond the capacity: retries 0 fails alike.
  points = pick ('delay_points_ode45');
  [ea, ee] = both_errors (points.model, points.t, points.options, 0);
  assert (strcmp (ee.identifier, 'octave_blocks:accelerate_capacity'), ee.message);
  tally.parity += 1;
  % The export size limit while enlarging: a third, 40000-wide delay of
  % the jump signal (its 512 samples fit, 1024 do not; the scalar delays
  % overflow on 0:1:40 at the first capacities).
  wide = jump_wide_model (40000);
  [ea, ee] = both_errors (wide, 0:1:40, struct ('solver', 'rk4'), 8);
  assert (strcmp (ee.identifier, 'octave_blocks:accelerate_capacity') ...
          && ! isempty (strfind (ee.message, 'after 0 enlargements and cannot be enlarged further (export size limit)')), ...
          ee.message);
  tally.parity += 1;
  clear ob_accelerate;
  printf ('Engine capacity reruns: ok (retries %d, capacities %s; limits as accelerate=true)\n', ...
          ie.capacity_retries, mat2str (ie.delay_capacity));
endfunction

function model = jump_wide_model (width)
  % delay_jump_feedback plus a width-element delay (T = 20) of the jump
  % signal widened by a zero column.
  B = @(type, value, name) struct ('type', type, 'value', value, 'name', name, 'x', 0, 'y', 0);
  model.blocks = [B('Step', [0 0 1], 'Step') B('Sum', [], 'Sum1') B('Sum', [], 'Sum2') ...
                  B('Transport Delay', [1 0], 'D1') B('Transport Delay', [sqrt(2) 0], 'D2') ...
                  B('Gain', 0.6, 'G1') B('Gain', 0.4, 'G2') B('Scope', [], 'Scope') ...
                  B('Constant', zeros (width, 1), 'Zeros') B('Sum', [], 'Widen') ...
                  B('Transport Delay', [20 0], 'D3')];
  model.edges = [1 1 2 1; 3 1 2 2; 6 1 3 1; 7 1 3 2; 2 1 4 1; 2 1 5 1; 4 1 6 1; 5 1 7 1; 2 1 8 1; ...
                 2 1 10 1; 9 1 10 2; 10 1 11 1];
endfunction

function [ea, ee] = both_errors (model, t, options, retries)
  % Both modes fail with the same identifier and message.
  ea = []; ee = [];
  options.accelerate = true;
  try, ob_accelerate (model, t, options, retries); catch err, ea = err; end_try_catch
  options.accelerate = 'engine';
  try, ob_accelerate (model, t, options, retries); catch err, ee = err; end_try_catch
  assert (! isempty (ea) && ! isempty (ee), 'expected both modes to fail');
  assert (strcmp (ea.identifier, ee.identifier) && strcmp (ea.message, ee.message), ...
          'true: %s: %s; engine: %s: %s', ea.identifier, ea.message, ee.identifier, ee.message);
endfunction

function [code, t] = stage2_program (c, plan)
  [flat, signal_map, paths] = ob_compile_model (c.model);
  code = ob_engine_program (c.model, compiled_of (flat, signal_map, paths), plan, ob_solver_options (c.options), ...
                            struct ('t', c.t));
  t = c.t;
endfunction

function invalid_text (engine, program, t, text)
  % The program is refused with octave_blocks:accelerate_engine_program
  % and a message containing text.
  try
    feval (engine, program, t);
  catch err
    assert (strcmp (err.identifier, 'octave_blocks:accelerate_engine_program'), '%s: got %s: %s', ...
            text, err.identifier, err.message);
    assert (! isempty (strfind (err.message, text)), 'expected "%s", got "%s"', text, err.message);
    return;
  end_try_catch
  error ('test_ob_engine: the engine accepted an invalid program (%s)', text);
endfunction

function invalid (engine, program, t, identifier, what, no_times = false)
  try
    if (no_times), feval (engine, program); else feval (engine, program, t); endif
  catch err
    assert (strcmp (err.identifier, identifier), '%s: expected %s, got %s: %s', what, ...
            identifier, err.identifier, err.message);
    return;
  end_try_catch
  error ('test_ob_engine: the engine accepted an invalid program (%s)', what);
endfunction

function check_drift ()
  % The engine is a hand port of these emitter sections: when one of them
  % changes, its digest changes, and the engine's copy must be ported
  % again (then record the new digest here).  The ob_eval digests also
  % change with their reference models in ob_engine_cases (functions_model
  % was rerouted through time for the constant-libm rule): record the new
  % digest only when the emitters themselves are unchanged.
  sections = drift_sections ();
  recorded = struct ( ...
    'ob_multiply', '435f000bbf113da19d1f62aee65881aa6199a995', ...
    'eval_functions', 'fc74301591b579b1599979f53d2d931a5c0c98cb', ...
    'eval_limits', 'f7f23481a2f69a3ca0a1dda871cd1348568725ae', ...
    'eval_stepped', '08238637c1f79506f348eb77a5c0bc0d4a81f4c0', ...
    'ob_process_hits', 'a432b6ec181e0e5f7ce0b0f4a0d313f55405d983', ...
    'ob_model_outputs', 'e216900a4466a9238572443cc3eaa18b2002605f', ...
    'ob_model_init_inputs', '67ab9588d6e72f72006500f70063027321240c4c', ...
    'ob_rhs', 'c477679c6ab166adc3d96491de247b1d61c93f26', ...
    'ob_integrate', 'fecd57ed94880ec3be6d0d655649898712db3396', ...
    'ob_model_step_rk4', 'f7d13d559c3c3d1e3c6ce49828c69689f6a167cf', ...
    'ob_model_step_ode45', '4e1a6b05a82ec64f96a703cf526f0b4c95fa3c71', ...
    'ode45_kernel', '45d104f6c2781d379a54b8dfa7503336d48279bd', ...
    'eval_stage2', '26fa6d427aa0b544c68b4cb21b1ea3f70813cefb', ...
    'ob_time_close', 'ba8ca980d45c96b1f18b95eb9efa03833eb6db34', ...
    'ob_tick_time', '06797621890ddaf54a34bf69a9cc5167184842b2', ...
    'ob_process_hits_stage2', 'eb3a141266f2dda1c057ad2b0399840350327f98', ...
    'ob_model_init_inputs_stage2', '6383f03316ecf017ab7be94d9a00455e6070a221', ...
    'ob_derivatives_limited', '3cbc761236270aadf1323b8e4aaca44359d5b53c', ...
    'ob_rhs_limited', '3d7a2b1fa22e4168ad32f2f341a67af9e0e7ec48', ...
    'ob_integrate_limited', 'f216704211299135d6096c94739075e318ec8027', ...
    'ob_model_step_rk4_stage2', 'a7991ea31fa53d66734f1e7787ca3537fedc21da', ...
    'ob_ode_clamp', '4a85bdefe84705225d39eb58a50a87ffc5715346', ...
    'ob_ode_rhs_limited', '96971a1156d10af7b0eeb2e12027924b56babae5', ...
    'ob_adaptive_step_limited', 'cb03b85eb891542454fc841b0163527112823f26', ...
    'ob_model_step_ode45_stage2', 'c7a38a3ab68683136f1545d839ab3fb9fb245e3b', ...
    'ob_model_step_major', '628d0a5f355c28422dd2f62deb07a490955be919', ...
    'ode45_kernel_limited', 'f17525138457848b4e3d08da0f7006a6e45d3579', ...
    'ob_input_lines', '869e22645786728f52b72686484148196315767b', ...
    'eval_inputs', '0851743e5ad028f56403499057cf11158d2e555e', ...
    'ob_model_step_inputs_rk4', '559804bf50b7bbc0b55ed7ebcf0c59a8239178a5', ...
    'ob_model_step_inputs_ode45', 'a39117d92f179493bd7c802fb9199b98c60af348', ...
    'ob_model_step_inputs_discrete', '27b028cc39f62b28e1be9d741eda6fa8fb4f3e40', ...
    'ob_delay_support', 'f4b8d91c1b46298f1c01a22422978e346e86307b', ...
    'ob_delay_interval', 'c2ce2da052c1b9fc3c00f28afd4cdcbaa23dfe75', ...
    'ob_delay_interval_discrete', '0275a0fe23c506b28b5229d017ee220dfa11b12c', ...
    'eval_delays', '9b517ddd2e91066eacd40be634e442b641d3e424', ...
    'ob_process_hits_delays', '7587e98defd79a12d49216774ec0a5678c011439', ...
    'ob_model_init_inputs_delays', '483d925a17bc038c578c36d67575f407310bbac3', ...
    'ob_delay_init', '8c9981433706c2acf89a9c056d1fc856e7e16131', ...
    'ob_integrate_delays', '52edac8a63ba2ec7151c83bf130410d48188331e', ...
    'ob_model_step_delays', '27f86ea388e5c7f577dbdf504b0898396d7dfd94', ...
    'ob_delay_step_rk4', '34464013bb15472c76ae6a58a7719a0800dd167b', ...
    'ob_delay_step_ode45', '34464013bb15472c76ae6a58a7719a0800dd167b', ...
    'ob_delay_step_major', '10fc6f3703eabd3e41d997cd6a40f6880fe2c78b', ...
    'ob_delay_step_discrete', 'dd73f290256b655b50352f07b3994022138c89b2', ...
    'ode45_kernel_delays', '25601ca0d69bd6e5346546d566f545f80a713ca4', ...
    'eval_translated', 'a1bc3c0ffe00db7f77b88627faf794ea1aa902e6', ...
    'translation_helpers', '7f5234c9d8226c6600adfc93c5a065b3108fd580');
  changed = {};
  for name = fieldnames (recorded)'
    digest = hash ('sha1', sections.(name{1}));
    if (! strcmp (digest, recorded.(name{1})))
      changed{end+1} = sprintf ('%s (now %s)', name{1}, digest);
    endif
  endfor
  % The gateway's Win32 declarations and launch code, copied verbatim.
  gateway = ob_accelerate_gateway (false, false);
  source = ob_engine_source ();
  win32 = regexp (gateway, '(?s)#if defined\(_WIN32\)\n/\* The Win32 declarations.*?#include <pthread.h>\n#endif\n', 'match', 'once');
  launch = regexp (gateway, '(?s)static int ob_accel_launch\(ob_accel_job \*job\) \{\n.*?\n\}\n', 'match', 'once');
  if (isempty (win32) || isempty (strfind (source, win32))), changed{end+1} = 'gateway Win32 declarations'; endif
  if (isempty (launch) || isempty (strfind (source, launch))), changed{end+1} = 'gateway launch code'; endif
  % The gateway's host side of ob_external_call (ob_accel_host,
  % ob_accel_serve, ob_external_call, ob_accel_launch with calls), which
  % the engine's user Function host ports with only its table
  % substitutions.
  external = regexp (ob_accelerate_gateway (true, false), ...
                     '(?s)typedef struct \{\n  const mxArray \*helper;.*?(?=void mexFunction\()', 'match', 'once');
  digest = hash ('sha1', external);
  if (isempty (external) || ! strcmp (digest, 'f38bdfc93918bd33bf24d1c612053429725caf64'))
    changed{end+1} = sprintf ('gateway external_lines (now %s)', digest);
  endif
  if (! isempty (changed))
    error ('test_ob_engine: emitter sections changed; re-port them in ob_engine_source.m:\n  %s', ...
           strjoin (changed, "\n  "));
  endif
  printf ('Engine drift gate: ok (%d sections)\n', numel (fieldnames (recorded)) + 3);
endfunction

function sections = drift_sections ()
  % Emitted C that the engine mirrors, for fixed reference models.
  cases = ob_engine_cases ('core');
  pick = @(name) cases(strcmp ({cases.name}, name));
  rk4 = export_text (pick ('functions_rk4'));
  sections.ob_multiply = c_function (export_text (pick ('limits_rk4')), 'static void ob_multiply');
  sections.eval_functions = c_function (rk4, 'static int ob_eval');
  sections.eval_limits = c_function (export_text (pick ('limits_rk4')), 'static int ob_eval');
  stepped = export_text (pick ('stepped_rk4'));
  sections.eval_stepped = c_function (stepped, 'static int ob_eval');
  sections.ob_process_hits = c_function (stepped, 'static int ob_process_hits');
  sections.ob_model_outputs = c_function (stepped, 'int ob_model_outputs');
  sections.ob_model_init_inputs = c_function (stepped, 'int ob_model_init_inputs');
  sections.ob_rhs = c_function (stepped, 'static int ob_rhs');
  sections.ob_integrate = c_function (stepped, 'static int ob_integrate');
  sections.ob_model_step_rk4 = c_function (stepped, 'int ob_model_step');
  sections.ob_model_step_ode45 = c_function (export_text (pick ('stepped_ode45')), 'int ob_model_step');
  entry = struct ('id', 1, 'state', 0, 'size', 1, 'source', 0, 'output', 0, ...
                  'limited', false, 'level', false, 'reset', 0);
  o = struct ('solver', 'ode45', 'count', 1, 'entries', entry, 'reltol', 1e-6, ...
              'abstol', 1e-9, 'maxstep', Inf, 'delays', false, 'count_steps', true, 'points', 0);
  sections.ode45_kernel = strjoin (ob_c_ode45_lines (o), "\n");
  % Stage 2: clocks, discrete states, holds, resets, Limited Integrators
  % (mixed_*: E_RATE and E_LIMITED records, explicit and inherited clocks,
  % level hold and rising resets) and major-step holds.
  stage2 = ob_engine_cases ('stage2');
  pick = @(name) stage2(strcmp ({stage2.name}, name));
  mixed = export_text (pick ('mixed_rk4'));
  sections.eval_stage2 = c_function (mixed, 'static int ob_eval');
  sections.ob_time_close = c_function (mixed, 'static int ob_time_close');
  sections.ob_tick_time = c_function (mixed, 'static double ob_tick_time');
  sections.ob_process_hits_stage2 = c_function (mixed, 'static int ob_process_hits');
  sections.ob_model_init_inputs_stage2 = c_function (mixed, 'int ob_model_init_inputs');
  sections.ob_derivatives_limited = c_function (mixed, 'static void ob_derivatives');
  sections.ob_rhs_limited = c_function (mixed, 'static int ob_rhs');
  sections.ob_integrate_limited = c_function (mixed, 'static int ob_integrate');
  sections.ob_model_step_rk4_stage2 = c_function (mixed, 'int ob_model_step');
  mixed45 = export_text (pick ('mixed_ode45'));
  sections.ob_ode_clamp = c_function (mixed45, 'static void ob_ode_clamp');
  sections.ob_ode_rhs_limited = c_function (mixed45, 'static int ob_ode_rhs');
  sections.ob_adaptive_step_limited = c_function (mixed45, 'static int ob_adaptive_step');
  sections.ob_model_step_ode45_stage2 = c_function (mixed45, 'int ob_model_step');
  sections.ob_model_step_major = c_function (export_text (pick ('major_hold_ode45')), 'int ob_model_step');
  entries = [entry, struct('id', 2, 'state', 1, 'size', 2, 'source', 1, 'output', 3, ...
                           'limited', true, 'level', true, 'reset', 5)];
  o.count = 3; o.entries = entries;
  sections.ode45_kernel_limited = strjoin (ob_c_ode45_lines (o), "\n");
  % Stage 2 B: the input support code of the input_ports tables (linear
  % with zero_after, repeat_step, zoh), the eval that reads them, and the
  % steps with input-knot splits (rk4, ode45) and without continuous
  % states (no splits).
  ports = pick ('input_ports_rk4');
  flat = ob_compile_model (ports.model);
  sections.ob_input_lines = strjoin (ob_c_input_lines (flat.inputs, true), "\n");
  inputs = export_text (ports);
  sections.eval_inputs = c_function (inputs, 'static int ob_eval');
  sections.ob_model_step_inputs_rk4 = c_function (inputs, 'int ob_model_step');
  sections.ob_model_step_inputs_ode45 = c_function (export_text (pick ('input_ports_ode45')), 'int ob_model_step');
  sections.ob_model_step_inputs_discrete = c_function (export_text (pick ('input_discrete')), 'int ob_model_step');
  % Stage 2 C: the Transport Delay support and interval code of a
  % reference description (a scalar delay of a 2-element source, a 2-wide
  % delay of a scalar input with a scalar initial output, a Step time, a
  % linear input table, continuous states, counted steps), the eval, hits,
  % initialization, rk4 integrator (k1 from the segment's initial values)
  % and steps of delay_mixed, and the ode45 kernel and adapter with
  % delays (accepted interior points recorded).
  d = struct ('ids', [3 6], 'delay', [0.3 0.45], 'width', [1 2], 'input_width', [1 1], ...
              'source_offset', [4 9], 'capacity', [64 128], 'initial', {{0.25, [1; -1]}}, ...
              'steps', 0.65, 'inputs', {{ob_input_signal([0.2; 0.55; 0.9], [1; -0.5; 2], [1 1], 'linear')}}, ...
              'continuous', true, 'count_steps', true);
  sections.ob_delay_support = strjoin (ob_c_delay_lines ('support', d), "\n");
  sections.ob_delay_interval = strjoin (ob_c_delay_lines ('interval', d), "\n");
  d.continuous = false;
  sections.ob_delay_interval_discrete = strjoin (ob_c_delay_lines ('interval', d), "\n");
  delayed = export_text (pick ('delay_mixed_rk4'));
  sections.eval_delays = c_function (delayed, 'static int ob_eval');
  sections.ob_process_hits_delays = c_function (delayed, 'static int ob_process_hits');
  sections.ob_model_init_inputs_delays = c_function (delayed, 'int ob_model_init_inputs');
  sections.ob_delay_init = c_function (delayed, 'static int ob_delay_init');
  sections.ob_integrate_delays = c_function (delayed, 'static int ob_integrate');
  sections.ob_model_step_delays = c_function (delayed, 'int ob_model_step');
  sections.ob_delay_step_rk4 = c_function (delayed, 'static int ob_delay_step');
  sections.ob_delay_step_ode45 = c_function (export_text (pick ('delay_mixed_ode45')), 'static int ob_delay_step');
  sections.ob_delay_step_major = c_function (export_text (pick ('delay_major_hold_ode45')), 'static int ob_delay_step');
  sections.ob_delay_step_discrete = c_function (export_text (pick ('delay_discrete_rk4')), 'static int ob_delay_step');
  o.delays = true; o.points = 512;
  sections.ode45_kernel_delays = strjoin (ob_c_ode45_lines (o), "\n");
  % Stage 2 E: the translated block in ob_eval (every helper and binary
  % op: translated_pair) and the translation helpers it defines.
  functions = ob_engine_cases ('functions');
  translated = export_text (functions(strcmp ({functions.name}, 'translated_pair')));
  sections.eval_translated = c_function (translated, 'static int ob_eval');
  sections.translation_helpers = regexp (translated, ['(?s)/\* Helpers of the user Functions translated ' ...
                                                      'to C.*?static double ob_tr_hypot[^\n]*\n'], 'match', 'once');
  assert (! isempty (sections.translation_helpers), 'drift gate: translation helpers not found');
endfunction

function text = export_text (c)
  % The per-model export of a case, as ob_accelerate generates it (with
  % translate_functions, its translations and the output shapes of its user
  % Functions; the note of each translation is fixed, since the generated
  % one holds the file's path).
  file = [tempname() '.c'];
  unwind_protect
    build = struct ('record_times', c.t, 'standalone', false, 'count_steps', true, ...
                    'capacity_scale', 1, 'event_inventory', true);
    if (isfield (c.options, 'translate_functions') && c.options.translate_functions)
      options = ob_solver_options (c.options);
      plan = ob_accelerate_plan (c.model, options, ob_accelerate_translations (c.model, options));
      statics = ob_accelerate_statics (c.model, c.t, options);
      build.external_shapes = ob_accelerate_shapes (statics, plan.ids, c.t);
      build.function_translations = struct ('id', {plan.translations.id}, ...
                                            'expression', {plan.translations.expression}, ...
                                            'inputs', {plan.translations.inputs}, 'note', 'drift gate');
    endif
    ob_codegen (c.model, file, [0 1 1], c.options, build);
    text = strrep (fileread (file), "\r\n", "\n");
  unwind_protect_cleanup
    if (exist (file, 'file')), unlink (file); endif
  end_unwind_protect
endfunction

function text = c_function (source, head)
  % A function definition from its head to its closing brace at column 0.
  start = strfind (source, [head '(']);
  assert (numel (start) == 1, 'drift gate: %s not found once', head);
  finish = strfind (source(start:end), "\n}\n");
  text = source(start:start + finish(1) + 1);
endfunction

function check_files (root)
  % The engine source has no C identifier named like Octave's error call
  % (the identifier scan reads the block comment) and assembles exactly.
  source = ob_engine_source ();
  assert (isempty (regexp (source, '(?<![\w.])error\s*\(', 'once')));
  assert (numel (strfind (source, 'static const double ob_ode_a[6][5] = {')) == 1);
  assert (isempty (strfind (source, 'OB_ENGINE_ODE45_TABLES')));
  assert (isempty (strfind (source, "\r")));
  assert (exist (fullfile (root, 'inst', 'private', 'ob_engine_source.m'), 'file') == 2);
endfunction

function report_timing ()
  % First call with the engine built (session memo cleared) and warm call
  % (median of 5) of the benchmarks, the dde and mackey models also with
  % translate_functions, against accelerate = true's warm call.  With
  % OB_ENGINE_TIMING_GATE=1 every warm engine call of the eight Stage-2
  % targets must stay within 1.25 times accelerate = true's (doc/CODEGEN.md;
  % the first calls in new processes are gated by first_calls).
  bench = ob_engine_cases ('benchmarks');
  gate = strcmp (getenv ('OB_ENGINE_TIMING_GATE'), '1');
  slow = {};
  for name = {'oscillator_rk4', 'oscillator_ode45', 'linear10_rk4', 'dde_rk4', 'dde_rk4_translate', ...
              'dde_ode45', 'dde_ode45_translate', 'mackey_rk4', 'mackey_rk4_translate', 'mackey_ode45', ...
              'mackey_ode45_translate'}
    c = bench(strcmp ({bench.name}, name{1}));
    options = c.options; options.accelerate = 'engine';
    clear ob_accelerate;
    clock = tic (); [unused, first] = ob_accelerate (c.model, c.t, options); first_time = toc (clock);
    options.accelerate = true;
    ob_accelerate (c.model, c.t, options);
    warm = zeros (1, 5); run = zeros (1, 5); warm_true = zeros (1, 5);
    for k = 1:5
      options.accelerate = 'engine';
      clock = tic (); [unused, info] = ob_accelerate (c.model, c.t, options); warm(k) = toc (clock);
      run(k) = info.run_time;
      options.accelerate = true;
      clock = tic (); ob_accelerate (c.model, c.t, options); warm_true(k) = toc (clock);
    endfor
    ratio = median (warm) / median (warm_true);
    printf ('  timing %-22s first %.4f s (program %.4f), warm %.4f s (C %.5f s), accelerate=true warm %.4f s (%.2fx)\n', ...
            name{1}, first_time, first.program_time, median (warm), median (run), median (warm_true), ratio);
    if (gate && (strncmp (name{1}, 'dde_', 4) || strncmp (name{1}, 'mackey_', 7)) && ratio > 1.25)
      slow{end+1} = sprintf ('%s warm %.4f s > 1.25 x %.4f s', name{1}, median (warm), median (warm_true));
    endif
  endfor
  assert (isempty (slow), 'engine warm calls too slow:\n  %s', strjoin (slow, "\n  "));
endfunction

function check_first_calls (output)
  % The first engine call of each Stage-2 target in check_cache's second
  % Octave process (after its oscillator calls: the engine bound and the
  % common functions parsed; the model's program built, its user Functions
  % initialized and translated, the run and the result).  With
  % OB_ENGINE_TIMING_GATE=1 it must stay within twice Simulink R2026b's
  % Normal-mode sim() median of the same model on the desktop gate machine
  % (doc/VALIDATION.md: 0.0456854, 0.0432958, 0.052268 and 0.0432081 s).
  names = {'dde_rk4', 'dde_ode45', 'mackey_rk4_translate', 'mackey_ode45_translate'};
  limits = 2 * [0.0456854 0.0432958 0.052268 0.0432081];
  slow = {};
  for k = 1:numel (names)
    found = regexp (output, ['FIRST ' names{k} ' (\S+) (\d) (\d) (\S+)'], 'tokens', 'once');
    assert (! isempty (found) && strcmp (found{2}, '1') && strcmp (found{3}, '0'), ...
            'first call of %s: %s', names{k}, output);
    first = str2double (found{1});
    printf ('  first call %-22s %.4f s in the second session (program %.4f s; limit %.4f s)\n', names{k}, ...
            first, str2double (found{4}), limits(k));
    if (first > limits(k))
      slow{end+1} = sprintf ('%s %.4f s > %.4f s', names{k}, first, limits(k));
    endif
  endfor
  if (strcmp (getenv ('OB_ENGINE_TIMING_GATE'), '1'))
    assert (isempty (slow), 'engine first calls too slow:\n  %s', strjoin (slow, "\n  "));
  endif
endfunction

function first_calls (root)
  % The first engine call of each Stage-2 target in a new Octave process
  % of its own, with the engine already in the cache (process start,
  % ob_setup and building the model excluded; the program build, the
  % engine lookup and bind, the user Functions' initialization and
  % translation, the run and the result included).  With
  % OB_ENGINE_TIMING_GATE=1 it must stay within twice Simulink R2026b's
  % Normal-mode sim() median of the same model on the desktop gate machine
  % (doc/VALIDATION.md: 0.0456854, 0.0432958, 0.052268 and 0.0432081 s);
  % otherwise the times are reported only.
  names = {'dde_rk4', 'dde_ode45', 'mackey_rk4_translate', 'mackey_ode45_translate'};
  limits = 2 * [0.0456854 0.0432958 0.052268 0.0432081];
  program = fullfile (__octave_config_info__ ('bindir'), ['octave-cli' __octave_config_info__('EXEEXT')]);
  slow = {};
  for k = 1:numel (names)
    script = sprintf (['cd (''%s''); ob_setup (''tests''); b = ob_engine_cases (''benchmarks''); ' ...
                       'c = b(strcmp ({b.name}, ''%s'')); o = c.options; o.accelerate = ''engine''; ' ...
                       'clock = tic (); [r, j] = ob_accelerate (c.model, c.t, o); f = toc (clock); ' ...
                       'printf (''FIRST %%.6f %%d %%d %%.6f\\n'', f, j.cache_hit, j.reused_export, ' ...
                       'j.program_time);'], strrep (root, '''', ''''''), names{k});
    [status, output] = system (sprintf ('"%s" --quiet --no-window-system --eval "%s"', program, script));
    found = regexp (output, 'FIRST (\S+) (\d) (\d) (\S+)', 'tokens', 'once');
    assert (status == 0 && ! isempty (found) && strcmp (found{2}, '1') && strcmp (found{3}, '0'), ...
            'first call of %s in a new process: %s', names{k}, output);
    first = str2double (found{1});
    printf ('  first call %-22s %.4f s in a new process (program %.4f s; limit %.4f s)\n', names{k}, ...
            first, str2double (found{4}), limits(k));
    if (first > limits(k))
      slow{end+1} = sprintf ('%s %.4f s > %.4f s', names{k}, first, limits(k));
    endif
  endfor
  if (strcmp (getenv ('OB_ENGINE_TIMING_GATE'), '1'))
    assert (isempty (slow), 'engine first calls in new processes too slow:\n  %s', strjoin (slow, "\n  "));
  endif
endfunction

function message = expect_error (callback, identifier, text, whole = false)
  % The error's identifier, and its message: containing every piece of
  % text (starting with the first when there are several), or equal to the
  % one piece when whole is true.
  try
    callback ();
  catch err
    message = err.message;
    assert (strcmp (err.identifier, identifier), 'expected %s, got %s: %s', identifier, ...
            err.identifier, err.message);
    if (ischar (text)), text = {text}; endif
    if (whole)
      assert (strcmp (err.message, text{1}), 'message "%s" is not "%s"', err.message, text{1});
      return;
    endif
    for k = 1:numel (text)
      assert (! isempty (strfind (err.message, text{k})), 'message "%s" lacks "%s"', err.message, text{k});
    endfor
    assert (numel (text) < 2 || strncmp (err.message, text{1}, numel (text{1})), 'message "%s" does not start with "%s"', err.message, text{1});
    return;
  end_try_catch
  error ('test_ob_engine: expected an error with identifier %s', identifier);
endfunction
