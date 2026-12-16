function test_ob_engine (mode = 'direct')
  % accelerate = 'engine' (precompiled engine, Stage 1) against accelerate =
  % true (per-model C): options and plumbing, bit-identical results on the
  % case corpus (tests/ob_engine_cases.m), refusals and error parity,
  % op coverage, the constant-libm probe, the program validator, the engine
  % cache and compiler record, and the emitter drift gate.
  %
  %   test_ob_engine ()             recorded direct builds (default)
  %   test_ob_engine ('mkoctfile')  every build with mkoctfile
  %                                 (OB_ACCELERATOR_DIRECT=0)
  %
  % Uses a fresh temporary OB_ACCELERATOR_CACHE and removes it afterwards.
  % OB_ENGINE_FUZZ_COUNT sets the number of random models (default 25; 300
  % for release gates), OB_ENGINE_VALIDATOR_COUNT the number of random
  % program mutations (default 2000).  OB_ENGINE_TIMING_GATE=1 also asserts
  % the second session's engine lookup times (otherwise reported only).
  test_path_cleanup = ob_test_setup ();
  if (! any (strcmp (mode, {'direct', 'mkoctfile'})))
    error ('test_ob_engine: mode must be ''direct'' or ''mkoctfile''');
  endif
  root = fileparts (fileparts (mfilename ('fullpath')));
  cache = tempname ();
  variables = {'OB_ACCELERATOR_CACHE', 'OB_ACCELERATOR_DIRECT'};
  previous = cellfun (@getenv, variables, 'uniformoutput', false);
  setenv ('OB_ACCELERATOR_CACHE', cache);
  if (strcmp (mode, 'mkoctfile')), setenv ('OB_ACCELERATOR_DIRECT', '0'); endif
  fuzz = count_setting ('OB_ENGINE_FUZZ_COUNT', 25);
  mutations = count_setting ('OB_ENGINE_VALIDATOR_COUNT', 2000);
  clear ob_accelerate;
  tally = struct ('accepted', 0, 'refused', 0, 'parity', 0, 'random_refused', 0);
  unwind_protect
    check_drift ();
    check_files (root);
    check_refusals (cache);
    engine = check_cache (cache, mode, root);
    check_private_cache (cache, engine);
    check_compiler_arguments (cache, engine);
    check_options ();
    tally = check_corpus (tally, fuzz, mode);
    check_run_path ();
    check_probe (engine);
    check_validator (engine, mutations);
    report_timing ();
  unwind_protect_cleanup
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
  refused = refused(strcmp ({refused.name}, 'dde_rk4'));
  expect_error (@() ob_run (refused.model, 0:0.1:1, struct ('accelerate', 'engine')), ...
                'octave_blocks:accelerate_unsupported', 'type Transport Delay is not supported yet');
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
    'refuse_user_function', ['Function ''ob_demo_function'' (block 2) has no C mapping; user ' ...
                             'Functions are not supported yet'], ...
    'refuse_unit_delay', 'block 5 type Unit Delay is not supported yet', ...
    'refuse_external_input', 'block 1 type External Input is not supported yet', ...
    'refuse_libm_constant', ['Function ''sin'' (block 5) would call the C library on a value that ' ...
                             'is constant at compile time, or constant on some paths, in the ' ...
                             'per-model C (from block 4); GCC may evaluate that call itself, so ' ...
                             'the engine could differ from accelerate=true in the last bit ' ...
                             '(constant-libm rule)']);
  seen = {};
  for c = ob_engine_cases ('core')
    if (! any (strcmp (c.expect, {'R1', 'R2', 'R3', 'R4', 'R9'}))), continue; endif
    message = check_refusal (c);
    assert (isfield (exact, c.name), 'no exact message recorded for %s', c.name);
    assert (strcmp (message, [refusal_prefix() exact.(c.name)]), '%s: %s', c.name, message);
    seen{end+1} = c.name;
  endfor
  assert (isempty (setdiff (fieldnames (exact), seen)), 'a recorded refusal case did not run');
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
  doctored = flat; doctored.inputs = {struct('shape', [1 1])};
  expect_error (@() ob_engine_program (model, compiled_of (doctored, signal_map, paths), plan, options), ...
                'octave_blocks:accelerate_unsupported', {[refusal_prefix() reason_text('R5')]}, true);
  doctored = flat; doctored.sample_times(1, 1) = 0.5;
  expect_error (@() ob_engine_program (model, compiled_of (doctored, signal_map, paths), plan, options), ...
                'octave_blocks:accelerate_unsupported', {[refusal_prefix() reason_text('R6')]}, true);
  doctored = flat; doctored.major_holds = 1;
  expect_error (@() ob_engine_program (model, compiled_of (doctored, signal_map, paths), plan, options), ...
                'octave_blocks:accelerate_unsupported', {[refusal_prefix() reason_text('R7')]}, true);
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
    case 'R3', text = 'has no C mapping; user Functions are not supported yet';
    case 'R4', text = 'is not supported yet';
    case 'R5', text = 'root input tables (model.inputs) are not supported yet';
    case 'R6', text = 'explicit sample times are not supported yet';
    case 'R7', text = 'Rate Transition holds are not supported yet';
    case 'R8', text = 'which the engine does not implement';
    case 'R9', text = 'in the last bit (constant-libm rule)';
    case 'R10', text = 'signal values, more than the engine''s limit of 134217728';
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
                     'any (strcmpi (p, c)));'], strrep (root, '''', ''''''));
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
  shared = tempname ();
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
  cases = [ob_engine_cases('all') ob_engine_cases('probe') ob_engine_cases('random', fuzz, 1)];
  printf ('Engine corpus: %d cases (%d random, seed 1)\n', numel (cases), fuzz);
  ops = []; unary = []; binary = []; reduce = [];
  failures = {};
  for c = cases
    random = strncmp (c.name, 'random_', 7);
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
  if (! isequal (ops(:)', 1:12)), missing{end+1} = sprintf ('opcodes %s', mat2str (setdiff (1:12, ops))); endif
  if (! isequal (unary(:)', 1:19)), missing{end+1} = sprintf ('unary %s', mat2str (setdiff (1:19, unary))); endif
  if (! isequal (binary(:)', 1:9)), missing{end+1} = sprintf ('binary %s', mat2str (setdiff (1:9, binary))); endif
  if (! isequal (reduce(:)', 1:3)), missing{end+1} = sprintf ('reductions %s', mat2str (setdiff (1:3, reduce))); endif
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
    ra = ob_accelerate (c.model, c.t, options); ea = [];
  catch err
    ea = err;
  end_try_catch
  options.accelerate = 'engine';
  try
    re = ob_accelerate (c.model, c.t, options); ee = [];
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
  % A warm call (program from the session memo) repeats the bits.
  again = ob_accelerate (c.model, c.t, options);
  if (! ob_engine_compare ('same_bits', again, re))
    ok = false; detail = 'a warm engine call differs from the first';
    return;
  endif
  flat_options = ob_solver_options (c.options);
  [flat, signal_map, paths] = ob_compile_model (c.model);
  plan = struct ('exporter', 'flat', 'ids', zeros (1, 0), 'names', {{}});
  [unused, unused_generated, summary] = ob_engine_program (c.model, compiled_of (flat, signal_map, paths), ...
                                                           plan, flat_options);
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

function check_probe (engine)
  % Constant-libm probe: each pattern is run by the engine directly against
  % the per-model MEX's raw output.  A refused pattern (R9) is built with
  % the rule off (informational: evidence for the rule, and for relaxing it
  % later); an accepted one is built with the rule on and must be
  % identical.
  plan = struct ('exporter', 'flat', 'ids', zeros (1, 0), 'names', {{}});
  failures = {};
  for c = ob_engine_cases ('probe')
    if (! any (strcmp (c.expect, {'R9', 'accept'}))), continue; endif
    accepted = strcmp (c.expect, 'accept');
    options = ob_solver_options (c.options);
    [flat, signal_map, paths] = ob_compile_model (c.model);
    code = ob_engine_program (c.model, compiled_of (flat, signal_map, paths), plan, options, accepted);
    [unused, info] = ob_accelerate (c.model, c.t, setfield (options, 'accelerate', true));
    [va, unused_ticks, sa, fa, na] = feval (info.mex, c.t);
    [ve, unused_ticks, se, fe, ne] = feval (engine, code, c.t);
    if (sa != 0 || se != 0)
      verdict = sprintf ('status %d / %d', sa, se);
    elseif (isequal (typecast (va(:), 'uint64'), typecast (ve(:), 'uint64')) && na == ne)
      verdict = 'identical';
    else
      differ = va != ve;
      verdict = sprintf ('differs in %d of %d values (max %.3g relative)', nnz (differ), numel (va), ...
                         max (abs (va(differ) - ve(differ)) ./ max (abs (va(differ)), realmin)));
    endif
    printf ('  probe %-28s %s%s\n', c.name, verdict, ifelse_text (accepted, ' (accepted)', ''));
    if (accepted && ! strcmp (verdict, 'identical'))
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
    p = good; p.(name{1}) = double (p.(name{1}));
    if (strcmp (class (good.(name{1})), 'double')), p.(name{1}) = int32 (p.(name{1})); endif
    invalid (engine, p, t, bad, ['class of ' name{1}]);
    p = rmfield (good, name{1});
    invalid (engine, p, t, bad, ['missing ' name{1}]);
  endfor
  invalid (engine, [good good], t, bad, 'struct array');
  invalid (engine, 1, t, bad, 'not a struct');
  p = good; p.ops = p.ops(1:9, :); invalid (engine, p, t, bad, 'ops rows');
  p = good; p.init = p.init([1 2], :); invalid (engine, p, t, bad, 'init rows');
  p = good; p.cont = [p.cont; p.cont(1, :)]; invalid (engine, p, t, bad, 'cont rows');
  p = good; p.header(1) = 2; invalid (engine, p, t, bad, 'format');
  p = good; p.header(2) = 5; invalid (engine, p, t, bad, 'solver');
  for value = {0, 2^27 + 1, -1}
    p = good; p.header(3) = value{1}; invalid (engine, p, t, bad, 'value count');
  endfor
  p = good; p.header(4) = p.header(3) + 1; invalid (engine, p, t, bad, 'state count');
  p = good; p.header = p.header(1:3); invalid (engine, p, t, bad, 'header size');
  for value = {0, 13, 99}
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
  for name = {'functions_rk4', 'broadcast_rk4', 'arrays_rk4', 'stepped_ode45'}
    c = cases(strcmp ({cases.name}, name{1}));
    [flat, signal_map, paths] = ob_compile_model (c.model);
    programs{end+1} = ob_engine_program (c.model, compiled_of (flat, signal_map, paths), plan, ...
                                         ob_solver_options (c.options));
    [unused, unused_ticks, status] = feval (engine, programs{end}, c.t);
    assert (status == 0, '%s: status %d', name{1}, status);
  endfor
  % Op-specific corruptions of every record: {row, value} pairs (rows are
  % the record fields, 1-based: opcode, dst, count, ...).
  checked = [];
  for q = 1:numel (programs)
    g = programs{q};
    for k = 1:columns (g.ops)
      op = g.ops(1, k);
      switch (op)
        case 6                                    % MUL: ac != br (or the count)
          edits = {{7, g.ops(7, k) + 1}};
        case 7                                    % BINARY
          edits = {{5, g.ops(3, k) + 1}, {7, 7}, {9, 7}, {7, -1}, {4, 0}, {4, 10}, {2, g.ops(6, k)}};
        case 8                                    % UNARY: ids, dst onto its source
          edits = {{4, 20}, {4, 0}, {2, g.ops(5, k)}};
        case {9, 10}                              % limits past the pool
          edits = {{5, numel(g.pool) - 1}, {5, numel(g.pool)}};
        case 11                                   % SWITCH control mode
          edits = {{6, 2}, {6, -1}};
        case 12                                   % REDUCE beyond the values, kind
          edits = {{6, g.header(3)}, {4, 0}, {4, 4}};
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
  assert (isequal (checked(:)', 6:12), 'op-specific corruptions missed opcodes %s', ...
          mat2str (setdiff (6:12, checked)));
  p = good; p.pool = p.pool(1:end-1); invalid (engine, p, t, bad, 'pool too short');
  p = good; p.init(:, end+1) = p.init(:, 1); invalid (engine, p, t, bad, 'init overlap');
  p = good; p.cont = p.cont(:, 1:end-1); invalid (engine, p, t, bad, 'cont coverage');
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
      fields = {'header', 'ops', 'init', 'cont'};
      name = fields{randi (numel (fields))};
      if (isempty (p.(name))), continue; endif
      index = randi (numel (p.(name)));
      choices = [double(p.(name)(index)) + [-1 1 -2 2] 0 -1 2^31-1 -2^31 randi(64)];
      p.(name)(index) = int32 (choices(randi (numel (choices))));
      try
        [unused, unused_ticks, status] = feval (engine, p, 0:0.25:1);
        accepted += 1;
      catch err
        assert (strcmp (err.identifier, bad), 'mutation %d: %s: %s', k, err.identifier, err.message);
      end_try_catch
    endfor
  unwind_protect_cleanup
    rand ('state', state);
  end_unwind_protect
  printf ('Engine validator: ok (%d random mutations, %d still valid programs ran)\n', mutations, accepted);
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
    'ode45_kernel', '45d104f6c2781d379a54b8dfa7503336d48279bd');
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
  if (! isempty (changed))
    error ('test_ob_engine: emitter sections changed; re-port them in ob_engine_source.m:\n  %s', ...
           strjoin (changed, "\n  "));
  endif
  printf ('Engine drift gate: ok (%d sections)\n', numel (fieldnames (recorded)) + 2);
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
endfunction

function text = export_text (c)
  % The per-model export of a case, as ob_accelerate generates it.
  file = [tempname() '.c'];
  unwind_protect
    build = struct ('record_times', c.t, 'standalone', false, 'count_steps', true, ...
                    'capacity_scale', 1, 'event_inventory', true);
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
  % First call with the engine built (session memo cleared) and warm call.
  bench = ob_benchmark_models ();
  for name = {'oscillator_rk4', 'oscillator_ode45', 'linear10_rk4'}
    c = bench(strcmp ({bench.name}, name{1}));
    options = c.options; options.accelerate = 'engine';
    clear ob_accelerate;
    clock = tic (); [unused, first] = ob_accelerate (c.model, c.t, options); first_time = toc (clock);
    warm = zeros (1, 5); run = zeros (1, 5);
    for k = 1:5
      clock = tic (); [unused, info] = ob_accelerate (c.model, c.t, options); warm(k) = toc (clock);
      run(k) = info.run_time;
    endfor
    printf ('  timing %-17s first %.4f s (program %.4f), warm %.4f s, C %.5f s\n', name{1}, ...
            first_time, first.program_time, median (warm), median (run));
  endfor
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
