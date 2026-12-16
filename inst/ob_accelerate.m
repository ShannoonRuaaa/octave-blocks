function [result, info] = ob_accelerate (model, t, options = struct (), retries = 8)
  % Run a model as compiled C, like Simulink's Accelerator mode.
  %
  %   result = ob_accelerate (model, t, options)
  %   [result, info] = ob_accelerate (...)
  %
  % The model is exported with ob_codegen, a MEX gateway is appended, and
  % the source is compiled as mkoctfile --mex compiles it into a per-user
  % cache directory, keyed by a hash of the generated source, the gateway,
  % the compiler flags and the Octave version.  Later runs of the same model
  % and settings reuse the compiled file.  The first build with a toolchain
  % runs mkoctfile --mex --verbose and records the compile and link commands
  % it runs (ob_toolchain_<key>.txt, with mkoctfile's MEX version object
  % ob_toolchain_<key>.o, in the cache); later builds run those commands
  % directly in one shell call (same compiler, flags and libraries, so the
  % same compiled code), and fall back to mkoctfile whenever they are not
  % available or fail.  Set the environment variable OB_ACCELERATOR_DIRECT
  % to 0 to always build with mkoctfile.  The C code advances through the
  % output times t exactly as ob_run does, and result has the same fields
  % and value shapes as an interpreted ob_run result.
  %
  % Inputs:
  %   model    Octave Blocks model struct.
  %   t        Output times: a nonempty, strictly increasing, finite numeric
  %            vector.
  %   options  Optional solver settings struct, the same fields as for
  %            ob_run (solver, reltol, abstol, maxstep, zero_crossings,
  %            accelerate, translate_functions); this function always
  %            compiles, unless options.accelerate is 'engine' (below).
  %            translate_functions = true (default false) compiles simple
  %            user Functions to C (see below).
  %   retries  Internal: capacity regenerations allowed (default 8, below).
  %
  % Outputs:
  %   result  The ob_run result struct (same fields, order and shapes),
  %           with accelerated = true and accelerate_fallback = [].
  %   info    Build details struct (fields described below).
  %
  % Example:
  %   [result, info] = ob_accelerate (ob_oscillator (), 0:0.01:10);
  %   plot (result.t, ob_scope_data (result, 4));
  %   info.cache_hit      % true when an earlier build was reused
  %
  % Covered: flat models with rk4, ode45 or ode15s (ob_codegen's flat path,
  % including Transport Delay and Limited Integrator), and models that
  % need the typed recursive exporter (conditional subsystems, multiple-
  % output Functions, zero_crossings=true) with all three solvers.
  % Function blocks whose function
  % has no C mapping (user .m functions) are evaluated by Octave through an
  % ob_external_call hook in flat models. Continuous ode15s uses SUNDIALS IDA.
  % Everything else (adaptive integration with non-double tolerances, user
  % Functions in typed models, algebraic loops, ...) fails before
  % anything is compiled, with error identifier
  % octave_blocks:accelerate_unsupported; a missing compiler gives
  % octave_blocks:accelerate_unavailable.
  %
  % Transport Delay histories have a fixed compiled capacity
  % (ob_c_delay_capacity).  When a run fills one (OB_DELAY_OVERFLOW, e.g.
  % delayed discontinuities that keep multiplying through feedback), the
  % model is regenerated with doubled capacities and run again, up to
  % 'retries' times (internal argument, default 8) and the export size limit;
  % the enlarged build is remembered for later calls in the session.  If the
  % history still overflows, octave_blocks:accelerate_capacity is raised.
  % A user Function whose result changes class or shape during the run, or
  % has a NaN or Inf element (ob_run keeps those; the compiled model needs
  % finite signals), also raises octave_blocks:accelerate_unsupported.  ob_run
  % with accelerate='auto' falls back to interpretation on these three errors
  % (unsupported, unavailable, capacity).  An export remembered from an
  % earlier call is regenerated once when a user Function's output shape no
  % longer matches it (the function was edited), and the remembered exports
  % are keyed also by how each Function name resolves (a builtin shadowed by
  % a user file is then called in Octave).
  %
  % Translated user Functions (opt-in, options.translate_functions = true,
  % flat models only): a Function block whose name resolves to a user .m
  % file outside the package (not a builtin, private, class or package
  % function, and with no @double method of that name) whose only code is
  % one assignment 'OUT = EXPR;' is compiled to C instead of calling
  % Octave, when EXPR uses only decimal numbers, the inputs, + - * / .* ./
  % ^ .^, unary - and +, parentheses and the builtins that Function blocks
  % map to C (unshadowed, with matching arity), and every input and the
  % output are 1x1 in the compiled model.  Octave's precedence is kept
  % (-2^2 is -4, 2^3^2 is 64) and powers become C pow, so results may
  % differ from Octave in the last bits, as for builtin Functions mapped to
  % C.  An evaluation whose C value is NaN or Inf (which includes every C
  % domain error, such as sqrt of a negative number, where Octave's value
  % is complex) calls the Octave function instead, so it ends exactly as
  % without the option: Octave's finite value is used, and a NaN, Inf or
  % complex value raises octave_blocks:accelerate_unsupported, after which
  % accelerate='auto' falls back to interpretation.  Anything else silently
  % keeps the Octave call.  The remembered exports and the compiled file are
  % keyed by the path and text of each translated file and by how the
  % builtins it calls resolve, so an edited or newly shadowed function is
  % never served stale.  The default (false) builds and runs exactly as
  % without the option.
  %
  % info reports mex (function name), source, cache, cache_hit, reused_export
  % (the export was reused from this session, skipping regeneration),
  % exporter ('flat' or 'typed'), external_functions (names of the Function
  % blocks evaluated by Octave at every evaluation, one per block),
  % translated_functions (names of the Function blocks compiled to C by
  % translate_functions, one per block, which call Octave only for a NaN or
  % Inf C value; empty by default), generate_time (export and hashing),
  % compile_time (the build, 0 when cached), run_time (the compiled
  % simulation), assemble_time (result struct), delay_capacity (history
  % samples per Transport Delay), capacity_retries (regenerations after
  % OB_DELAY_OVERFLOW in this call), compiler ('direct' when the recorded
  % commands built the file, 'mkoctfile' when mkoctfile did, '' when cached)
  % and compiler_note (why a build was not direct, otherwise empty).
  %
  % The cache directory is $OB_ACCELERATOR_CACHE when set, otherwise
  % %LOCALAPPDATA%\octave-blocks\accelerator\<version>-<platform> on Windows
  % and $XDG_CACHE_HOME (or ~/.cache)/octave-blocks/accelerator/... elsewhere.
  % It is appended to the Octave path (after every other directory); the
  % precompiled engine below is bound to its name with autoload instead,
  % leaving the path unchanged.
  %
  % Precompiled engine (1.2.0, opt-in): with options.accelerate = 'engine'
  % nothing model-specific is compiled.  The model becomes a program of
  % op records (private/ob_engine_program) that one model-independent
  % engine MEX file runs (private/ob_engine_source).  The engine is
  % compiled once per Octave version, platform, compiler (mkoctfile's CC,
  % the compiler file it resolves to, its version and target, recorded in
  % ob_engine_compiler_<key>.txt in the cache) and engine source, with the
  % same flags and build machinery as above, and is reused by every later
  % model and session.  Outside Windows the cache folder, and every folder
  % above it that root does not own, must be private to the user, or the
  % run raises octave_blocks:accelerate_unavailable (the engine's name is
  % the same for every model).  On the same toolchain every result field
  % is bit-identical to accelerate = true's, except
  % result.solver_options.accelerate ('engine').  The engine covers flat
  % rk4 and ode45 models of Constant, Time, Step, Gain, Product, Sum,
  % Saturation, Dead Zone, Switch, builtin Functions with a C mapping,
  % Integrator, Limited Integrator, Unit Delay, Discrete Integrator, Rate
  % Transition, Transport Delay, Scope, Inport and Outport blocks (virtual
  % subsystems are flattened), with explicit or inherited sample times and
  % root input tables (model.inputs).  Transport Delay histories are sized
  % and enlarged after OB_DELAY_OVERFLOW exactly as above (retries is
  % honoured; only the program is rebuilt, never the engine), and
  % info.delay_capacity and info.capacity_retries are those of accelerate =
  % true.  Every model accelerate = true
  % refuses is refused too, with the same identifier; the engine also
  % refuses other block types, ode15s, user Functions, models that need
  % the typed exporter, and models where a C library function (sin, exp,
  % power, ...) reads a value that is constant on some path of the
  % per-model C, a state-like output or a root input alone included
  % (GCC may evaluate such a call itself, which the engine cannot
  % reproduce: the constant-libm rule), all with
  % octave_blocks:accelerate_unsupported and a reason after "model is
  % outside the accelerate='engine' subset".  There is no automatic
  % fallback (ob_run rethrows it); to fall back, catch that identifier and
  % run again with accelerate = 'auto'.  info then has the fields above
  % (mex: the engine name, source: its C file, cache_hit: the engine was
  % already built, reused_export: the program came from this session,
  % exporter 'engine', compile_time: the engine lookup or build), followed
  % by mode ('engine'), program_time (the program builds, 0 when reused)
  % and engine_compiler (the compiler identity in the engine key).
  if (nargin < 2)
    print_usage ();
  endif
  if (! isnumeric (retries) || ! isscalar (retries) || ! isreal (retries) ...
      || retries < 0 || retries != fix (retries))
    error ('octave_blocks:accelerate_argument', 'ob_accelerate: retries must be a nonnegative integer');
  endif
  options = ob_solver_options (options);
  if (! isvector (t) || ! isnumeric (t) || ! isreal (t) || isempty (t) ...
      || any (! isfinite (t(:))) || any (diff (t(:)) <= 0))
    error ('octave_blocks:accelerate_argument', 'ob_accelerate: t must be a nonempty, strictly increasing numeric vector');
  endif
  t = double (t(:)');
  if (ischar (options.accelerate) && strcmp (options.accelerate, 'engine'))
    [result, info] = run_engine (model, t, options, retries);
    return;
  endif
  % Exports already made in this session, keyed by everything the export
  % depends on (model data, solver options, output times, cache folder).
  % A hit skips regeneration and interpreted initialization; the compiled
  % file is still looked up in the cache.
  % recent lists the remembered fingerprints from least to most recently
  % used, so that a full memo forgets the build used longest ago.
  persistent memo recent
  if (isempty (memo)), memo = containers.Map (); recent = {}; endif
  cache = cache_directory ();
  info = struct ('mex', '', 'source', '', 'cache', cache, 'cache_hit', false, ...
                 'reused_export', false, 'exporter', '', 'external_functions', {{}}, ...
                 'translated_functions', {{}}, 'generate_time', 0, 'compile_time', 0, ...
                 'run_time', 0, 'assemble_time', 0, 'delay_capacity', [], 'capacity_retries', 0, ...
                 'compiler', '', 'compiler_note', '');
  clock = tic ();
  % User Function files that translate_functions may compile to C (none
  % when the option is off), read again on every call: their paths, texts
  % and translations are part of the export key.
  translations = function_translations (model, options);
  fingerprint = export_fingerprint (model, options, t, cache, translations);
  entry = [];
  % known: the memo entry's binary was just found, so the first pass of the
  % loop below need not look it up again.
  known = false;
  if (isKey (memo, fingerprint))
    entry = memo(fingerprint);
    if (! exist (entry.binary, 'file')), entry = []; else known = true; endif
    recent = [recent(! strcmp (recent, fingerprint)) {fingerprint}];
  endif
  if (isempty (entry))
    plan = require_subset (model, options, translations);
    entry = generate (model, options, t, cache, 1, plan, []);
  else
    info.reused_export = true;
  endif
  info.generate_time = toc (clock);

  while (true)
    info.mex = entry.name; info.source = entry.source; info.delay_capacity = entry.delay_capacity;
    info.exporter = entry.plan.exporter; info.external_functions = entry.external;
    info.translated_functions = entry.translated;
    clock = tic ();
    cache_hit = known || exist (entry.binary, 'file') != 0;
    known = false;
    info.compiler = ''; info.compiler_note = '';
    if (! cache_hit)
      [info.compiler, info.compiler_note] = build (entry, cache);
    endif
    on_path = ostrsplit (path (), pathsep ());
    if (! any (same_folder (on_path, cache)))
      addpath (cache, '-end');
    endif
    info.cache_hit = cache_hit;
    info.compile_time += toc (clock);

    clock = tic ();
    inputs = {t};
    % The private helper is reachable from here; the MEX file calls it
    % through this handle.
    if (! isempty (entry.calls.names)), inputs{2} = @ob_accelerate_call; endif
    try
      try
        [values, ticks, status, failed, steps, message, call, event_log] = feval (entry.name, inputs{:});
      catch err
        % A new build needs no rehash: a name that is not found makes Octave
        % rescan the load-path folders whose time stamps changed, which
        % finds the new file.  Where that misses it, rehash and try once
        % more (the full rescan that every new build used to pay).
        if (cache_hit || ! strcmp (err.identifier, 'Octave:undefined-function') ...
            || isempty (strfind (err.message, entry.name)))
          rethrow (err);
        endif
        rehash ();
        [values, ticks, status, failed, steps, message, call, event_log] = feval (entry.name, inputs{:});
      end_try_catch
    catch err
      if (!isempty(regexpi(err.message,'failed to load|invalid mex|access is denied|permission denied','once')))
        unavailable ('cannot load accelerator from %s: %s. Set OB_ACCELERATOR_CACHE to a writable local directory.', cache, err.message);
      endif
      rethrow (err);
    end_try_catch
    info.run_time = toc (clock);
    if (status == 9 && info.reused_export)
      % OB_EXTERNAL_SHAPE with a build from this session: it fixed the user
      % Functions' output shapes when it was generated, and a function may
      % have been edited since.  Regenerate once from a fresh interpreted
      % initialization (a function whose shape changes during the run fails
      % the same way again and is then unsupported).
      remove (memo, fingerprint);
      recent(strcmp (recent, fingerprint)) = [];
      clock = tic ();
      entry = generate (model, options, t, cache, entry.capacity_scale, ...
                        require_subset (model, options, translations), []);
      info.reused_export = false;
      info.generate_time += toc (clock);
      continue;
    endif
    if (status != 5 || info.capacity_retries >= retries)
      break;
    endif
    % OB_DELAY_OVERFLOW: the capacity heuristic does not bound delayed jumps
    % that multiply through feedback.  Double every history and try again.
    clock = tic ();
    statics = entry.statics;
    try
      entry = generate (model, options, t, cache, 2 * entry.capacity_scale, entry.plan, statics);
    catch err
      if (! strcmp (err.identifier, 'octave_blocks:accelerate_unsupported')), rethrow (err); endif
      capacity_error (t, failed, entry.delay_capacity, info.capacity_retries, ...
                      'cannot be enlarged further (export size limit)');
    end_try_catch
    info.capacity_retries += 1;
    info.generate_time += toc (clock);
  endwhile
  if (status == 5)
    capacity_error (t, failed, entry.delay_capacity, info.capacity_retries, '');
  elseif (status == 9 || status == 10)
    % OB_EXTERNAL_SHAPE, OB_EXTERNAL_NONFINITE: the compiled model cannot
    % hold the new value, but ob_run can; 'auto' falls back to it.
    unsupported ('Function ''%s'' %s (at t = %.17g, sample %d)', entry.calls.names{call}, ...
                 message, t(max (1, failed)), failed);
  elseif (status != 0)
    error ('octave_blocks:accelerate_runtime', ...
           'ob_accelerate: compiled model failed at t = %.17g (sample %d): %s', ...
           t(max (1, failed)), failed, status_text (status, entry, options, message, call));
  endif

  clock = tic ();
  if (isempty (entry.statics))
    entry.statics = statics_of (model, t, options);
  endif
  if (info.capacity_retries > 0 || ! isKey (memo, fingerprint))
    % Remember this (possibly enlarged) build for repeated calls.
    entry.text = '';
    if (memo.Count >= 64 && ! isKey (memo, fingerprint))
      if (isempty (recent)), recent = keys (memo); endif
      remove (memo, recent{1});
      recent(1) = [];
    endif
    memo(fingerprint) = entry;
    recent = [recent(! strcmp (recent, fingerprint)) {fingerprint}];
  endif
  records = [];
  if (entry.events), records = ob_accelerate_events (event_log, entry.guards); endif
  result = assemble (model, t, options, entry.statics, entry.generated, values, ticks, steps, records);
  info.assemble_time = toc (clock);
endfunction

function [result, info] = run_engine (model, t, options, retries)
  % accelerate = 'engine': build (or reuse from this session) the model's
  % program, look up (or build once) the engine, run, and assemble the
  % result exactly as the per-model path does.  Programs are remembered by
  % the per-model export fingerprint (same inputs, accelerate = true), in a
  % memo of their own with the same 64-entry least-recently-used limit.
  % OB_DELAY_OVERFLOW rebuilds only the program, with doubled Transport
  % Delay capacities, up to retries times and the export size limit, as
  % accelerate = true regenerates its source (the engine is never rebuilt);
  % the enlarged program is remembered.
  persistent memo recent
  if (isempty (memo)), memo = containers.Map (); recent = {}; endif
  cache = cache_directory ();
  info = struct ('mex', '', 'source', '', 'cache', cache, 'cache_hit', false, ...
                 'reused_export', false, 'exporter', 'engine', 'external_functions', {{}}, ...
                 'translated_functions', {{}}, 'generate_time', 0, 'compile_time', 0, ...
                 'run_time', 0, 'assemble_time', 0, 'delay_capacity', [], 'capacity_retries', 0, ...
                 'compiler', '', 'compiler_note', '', 'mode', 'engine', 'program_time', 0, ...
                 'engine_compiler', '');
  clock = tic ();
  translations = function_translations (model, options);
  fingerprint = export_fingerprint (model, options, t, cache, translations);
  if (isKey (memo, fingerprint))
    entry = memo(fingerprint);
    info.reused_export = true;
    recent = [recent(! strcmp (recent, fingerprint)) {fingerprint}];
  else
    [plan, compiled] = require_subset (model, options, translations);
    program_clock = tic ();
    entry = engine_entry (model, compiled, plan, options, t, 1);
    info.program_time = toc (program_clock);
  endif
  info.generate_time = toc (clock);

  % The engine is looked up only now: a refused model never builds it.  It
  % is bound by name with autoload rather than by adding the cache to the
  % path (addpath rescans every path folder, about 0.15 s).
  clock = tic ();
  [engine, info] = engine_binary (cache, info);
  bind_engine (engine);
  info.compile_time = toc (clock);

  while (true)
    info.delay_capacity = entry.meta.delay_capacity;
    clock = tic ();
    try
      try
        [values, ticks, status, failed, steps, message, call] = feval (engine.name, entry.code, t);
      catch err
        if (! strcmp (err.identifier, 'Octave:undefined-function') ...
            || isempty (strfind (err.message, engine.name)))
          rethrow (err);
        endif
        rehash ();
        [values, ticks, status, failed, steps, message, call] = feval (engine.name, entry.code, t);
      end_try_catch
    catch err
      if (!isempty(regexpi(err.message,'failed to load|invalid mex|access is denied|permission denied','once')))
        unavailable ('cannot load accelerator from %s: %s. Set OB_ACCELERATOR_CACHE to a writable local directory.', cache, err.message);
      endif
      rethrow (err);
    end_try_catch
    info.run_time = toc (clock);
    if (status != 5 || info.capacity_retries >= retries)
      break;
    endif
    % OB_DELAY_OVERFLOW: double every history and run again (the per-model
    % path's loop, with the program in place of the source).
    clock = tic ();
    try
      entry = engine_entry (model, entry.compiled, entry.plan, options, t, 2 * entry.capacity_scale);
    catch err
      if (! strcmp (err.identifier, 'octave_blocks:accelerate_unsupported')), rethrow (err); endif
      capacity_error (t, failed, entry.meta.delay_capacity, info.capacity_retries, ...
                      'cannot be enlarged further (export size limit)');
    end_try_catch
    info.capacity_retries += 1;
    info.program_time += toc (clock);
    info.generate_time += toc (clock);
  endwhile
  if (status == 5)
    capacity_error (t, failed, entry.meta.delay_capacity, info.capacity_retries, '');
  elseif (status != 0)
    % status_text reads the shortest delay (OB_DELAY_SEGMENTS) and the
    % Function names (OB_EXTERNAL_ERROR) as the per-model entry holds them.
    error ('octave_blocks:accelerate_runtime', ...
           'ob_accelerate: compiled model failed at t = %.17g (sample %d): %s', ...
           t(max (1, failed)), failed, ...
           status_text (status, struct ('delay_shortest', entry.meta.delay_shortest, ...
                                        'calls', entry.meta.calls), options, message, call));
  endif

  clock = tic ();
  if (isempty (entry.statics))
    % The interpreted context of the per-model path (accelerate = true).
    entry.statics = statics_of (model, t, setfield (options, 'accelerate', true));
  endif
  if (info.capacity_retries > 0 || ! isKey (memo, fingerprint))
    % Remember this (possibly enlarged) program for repeated calls.
    if (memo.Count >= 64 && ! isKey (memo, fingerprint))
      if (isempty (recent)), recent = keys (memo); endif
      remove (memo, recent{1});
      recent(1) = [];
    endif
    memo(fingerprint) = entry;
    recent = [recent(! strcmp (recent, fingerprint)) {fingerprint}];
  endif
  result = assemble (model, t, options, entry.statics, entry.generated, values, ticks, steps, []);
  info.assemble_time = toc (clock);
endfunction

function entry = engine_entry (model, compiled, plan, options, t, scale)
  % The engine program of a model for Transport Delay capacity scale
  % scale.  Errors other than the engine's own refusals (the shared front
  % end, the history size limit) are worded as generate words ob_codegen's.
  try
    [code, generated, unused_summary, meta] = ob_engine_program (model, compiled, plan, options, ...
                                                                 struct ('t', t, 'scale', scale));
  catch err
    if (strcmp (err.identifier, 'octave_blocks:accelerate_unsupported')), rethrow (err); endif
    unsupported ('%s', strrep (err.message, 'ob_codegen: ', ''));
  end_try_catch
  entry = struct ('code', code, 'generated', generated, 'statics', [], 'meta', meta, ...
                  'capacity_scale', scale, 'plan', plan, 'compiled', compiled);
endfunction

function [engine, info] = engine_binary (cache, info)
  % The engine MEX file for this cache folder: its name hashes the engine
  % source (with the spliced ode45 tables), the compile flags, the Octave
  % version, the platform, the MEX extension and the compiler identity
  % (engine_compiler), so it is built once per toolchain and source and
  % reused across sessions and models.  It is built like a per-model file
  % (build: recorded direct commands or mkoctfile, published by hard
  % link), only when it does not exist.  Old engines are never deleted.
  %
  % Outside Windows the engine's name is the same for every model, and
  % anyone with the same toolchain can compute it, so a file planted under
  % that name in a shared folder (say /tmp/octave-blocks/..., the fallback
  % when ~/.cache is not writable) would be loaded.  The engine is
  % therefore looked up, built and loaded only in a cache folder that is
  % private to this user along its whole path (require_private), and only
  % from a file this user owns.
  persistent memo
  if (isempty (memo)), memo = containers.Map (); endif
  require_private (cache, cache, 'folder');
  if (isKey (memo, cache))
    engine = memo(cache);
  else
    text = ob_engine_source ();
    identity = engine_compiler (cache);
    key = hash ('sha1', [text compile_flags() OCTAVE_VERSION computer() mexext() identity 'ob-engine-v1']);
    name = ['ob_engine_' key(1:32)];
    engine = struct ('name', name, 'source', fullfile (cache, [name '.c']), ...
                     'binary', fullfile (cache, [name '.' mexext()]), 'identity', identity);
    memo(cache) = engine;
  endif
  info.mex = engine.name;
  info.source = engine.source;
  info.engine_compiler = engine.identity;
  info.compiler = ''; info.compiler_note = '';
  info.cache_hit = exist (engine.binary, 'file') != 0;
  if (info.cache_hit)
    require_private (cache, engine.binary, 'file');
  else
    if (! exist (cache, 'dir'))
      [ok, message] = mkdir (cache);
      if (! ok), unavailable ('cannot create the cache directory %s: %s', cache, message); endif
    endif
    build_entry = struct ('source', engine.source, 'binary', engine.binary, ...
                          'text', ob_engine_source (), 'link_flags', {{}});
    [info.compiler, info.compiler_note] = build (build_entry, cache);
    require_private (cache, engine.binary, 'file');
  endif
endfunction

function require_private (cache, item, kind)
  % Outside Windows: raise octave_blocks:accelerate_unavailable unless item
  % (the cache folder, kind 'folder', or a file in it) is private to this
  % user.  For the folder, every directory on its path, before and after
  % resolving symbolic links, must be private to this user (private_to_user)
  % or owned by this user or root and not writable by others unless sticky
  % (/, /home, /tmp); a symbolic link on the path must belong to this user
  % or root.
  if (ispc ()), return; endif
  if (strcmp (kind, 'file'))
    [details, err] = stat (item);
    if (err != 0 || ! private_to_user (details))
      refuse_cache (cache, item);
    endif
    return;
  endif
  absolute = make_absolute_filename (cache);
  resolved = canonicalize_file_name (absolute);
  if (isempty (resolved)), refuse_cache (cache, absolute); endif
  for folder = {absolute, resolved}
    current = folder{1};
    while (true)
      [details, err] = lstat (current);
      if (err != 0)
        refuse_cache (cache, current);
      elseif (S_ISLNK (details.mode))
        if (details.uid != geteuid () && details.uid != 0), refuse_cache (cache, current); endif
      elseif (strcmp (current, absolute) || strcmp (current, resolved))
        if (! private_to_user (details)), refuse_cache (cache, current); endif
      elseif (! private_to_user (details) && ! (any (details.uid == [0 geteuid()]) ...
              && (bitand (details.mode, 18) == 0 || bitand (details.mode, 512) != 0)))
        refuse_cache (cache, current);
      endif
      parent = fileparts (current);
      if (isempty (parent) || strcmp (parent, current)), break; endif
      current = parent;
    endwhile
  endfor
endfunction

function refuse_cache (cache, item)
  unavailable (['accelerate = ''engine'' needs an accelerator cache private to this user, and ' ...
                '%s is owned by another user or writable by other users (cache %s); set ' ...
                'OB_ACCELERATOR_CACHE to a folder only you can write to'], item, cache);
endfunction

function bind_engine (engine)
  % Bind the engine's name to its MEX file with autoload (cheap, unlike
  % addpath).  A copy loaded earlier (perhaps from another cache folder) is
  % cleared first so the bound file is the one that runs.
  persistent bound
  file = make_absolute_filename (engine.binary);
  if (ischar (bound) && strcmp (bound, file)), return; endif
  clear (engine.name);
  autoload (engine.name, file);
  bound = file;
endfunction

function identity = engine_compiler (cache)
  % Identity of the C compiler that builds the engine: '<CC>|<file>|
  % <version>|<target>' from mkoctfile -p CC, the file its program resolves
  % to (on PATH), CC -dumpfullversion (or -dumpversion) and CC
  % -dumpmachine, run as mkoctfile runs CC (its arguments included, such as
  % 'gcc -m64' or 'ccache gcc').  Bit identity holds per compiler, and the
  % per-model key does not include it.  The probe (a few process starts)
  % runs once per toolchain when CC is a single program: its result is
  % recorded in ob_engine_compiler_<key>.txt in the cache, keyed by
  % mkoctfile's toolchain key, and reused while the compiler file's time
  % stamp and size are unchanged.  A CC with arguments is probed in every
  % session (its program may be a wrapper whose stamp says nothing about
  % the compiler behind it), with the same identity, so its engine is
  % still reused.  When the compiler cannot be identified, the identity is
  % unique to this session (kept in OB_ENGINE_SESSION), so an engine built
  % now is never reused by another session; a warning says so once.
  persistent warned
  chain_key = toolchain_key (compile_flags (), {});
  record = fullfile (cache, ['ob_engine_compiler_' chain_key(1:16) '.txt']);
  lines = {};
  try
    if (exist (record, 'file') && (ispc () || private_to_user (stat (record))))
      lines = regexp (fileread (record), '\r?\n', 'split');
    endif
  catch
    lines = {};
  end_try_catch
  if (numel (lines) >= 7 && strcmp (lines{1}, 'ob-engine-compiler-v1') ...
      && strcmp (lines{2}, chain_key) && ! isempty (lines{4}) && ! isempty (lines{6}) ...
      && strcmp (file_stamp (lines{4}), lines{5}))
    identity = strjoin (lines([3 4 6 7]), '|');
    return;
  endif
  [cc, resolved, version, machine, arguments] = probe_compiler ();
  if (isempty (version))
    session = getenv ('OB_ENGINE_SESSION');
    if (isempty (session))
      session = sprintf ('%d-%d', getpid (), floor (rand () * 1e9));
      setenv ('OB_ENGINE_SESSION', session);
    endif
    identity = ['unknown-compiler ' session];
    if (isempty (warned))
      warned = true;
      warning ('octave_blocks:accelerate_engine_compiler', ...
               ['ob_accelerate: cannot identify the C compiler (mkoctfile -p CC); the engine ' ...
                'is built for this session only and not reused by later sessions']);
    endif
    return;
  endif
  identity = strjoin ({cc, resolved, version, machine}, '|');
  stamp = file_stamp (resolved);
  if (! isempty (stamp) && isempty (arguments))
    % Best effort: without a record the next session probes again.  A stale
    % record (another compiler stamp) is replaced.
    if (exist (record, 'file')), [unused, unused_message] = unlink (record); endif
    store_source (record, [strjoin({'ob-engine-compiler-v1', chain_key, cc, resolved, stamp, ...
                                    version, machine}, char (10)) char(10)]);
  endif
endfunction

function [cc, resolved, version, machine, arguments] = probe_compiler ()
  % mkoctfile's C compiler, the file its program resolves to, its version
  % and target triple, and the arguments CC passes to its program ('' when
  % CC is a single program); version is '' when they cannot be read.  A CC
  % that is not one program (an existing absolute file, or a name on PATH)
  % is split at blanks into a program and its arguments, which every probe
  % passes on, as mkoctfile does when it runs CC.
  cc = ''; resolved = ''; version = ''; machine = ''; arguments = '';
  try
    cc = strtrim (mkoctfile ('-p', 'CC'));
  catch
    return;
  end_try_catch
  if (isempty (cc) || any (cc == char (10))), return; endif
  resolved = resolve_program (cc);
  if (isempty (resolved))
    words = regexp (cc, '\S+', 'match');
    if (numel (words) < 2), return; endif
    resolved = resolve_program (words{1});
    if (isempty (resolved)), return; endif
    arguments = strjoin (words(2:end), ' ');
  endif
  command = ['"' resolved '"'];
  if (! isempty (arguments)), command = [command ' ' arguments]; endif
  [status, output] = system ([command ' -dumpfullversion']);
  output = strtrim (output);
  if (status != 0 || isempty (output) || any (output == char (10)))
    [status, output] = system ([command ' -dumpversion']);
    output = strtrim (output);
  endif
  if (status != 0 || isempty (output) || any (output == char (10))), return; endif
  [status, target] = system ([command ' -dumpmachine']);
  target = strtrim (target);
  if (status != 0 || isempty (target) || any (target == char (10))), return; endif
  version = output;
  machine = target;
endfunction

function resolved = resolve_program (name)
  % An absolute path to an existing file, or name (with .exe on Windows)
  % found on PATH; '' otherwise.
  resolved = '';
  if (exist (name, 'file') == 2 && ! isempty (regexp (name, '^([A-Za-z]:)?[\\/]', 'once')))
    resolved = name;
    return;
  endif
  names = {name};
  if (ispc () && isempty (regexpi (name, '\.exe$', 'once'))), names{end+1} = [name '.exe']; endif
  for k = 1:numel (names)
    found = file_in_path (getenv ('PATH'), names{k});
    if (! isempty (found)), resolved = found; return; endif
  endfor
endfunction

function stamp = file_stamp (file)
  % 'mtime size' of a file, '' when it cannot be read.
  [details, err] = stat (file);
  if (err != 0)
    stamp = '';
  else
    stamp = sprintf ('%.17g %.17g', details.mtime, details.size);
  endif
endfunction

function statics = statics_of (model, t, options)
  % The static result fields (order, signal map, compiled model, ...) come
  % from an interpreted context that is only initialized, never stepped.
  % Its current values also give the output shapes of user Functions, and
  % its nested clocks (rates and paths only) the inner-clock schedule.
  runtime = ob_runtime_init (model, t(1), options);
  statics = struct ('order', runtime.order, 'signal_map', {runtime.signal_map}, ...
                    'block_paths', {runtime.block_paths}, 'model', {runtime.model}, ...
                    'rates', runtime.rates, 'events', {runtime.events}, ...
                    'inherited', runtime.inherited, 'explicit', runtime.explicit, ...
                    'current', {runtime.current}, 'nested_clocks', {runtime.nested_clocks});
endfunction

function entry = generate (model, options, t, cache, scale, plan, statics)
  % Generate the C source.  The CSV runner is omitted and the delay
  % histories are sized from t (times scale), so the source depends only on
  % the model, its settings and the (power-of-two) history capacity.
  if (! exist (cache, 'dir'))
    [ok, message] = mkdir (cache);
    if (! ok), unavailable ('cannot create the cache directory %s: %s', cache, message); endif
  endif
  build = struct ('record_times', t, 'standalone', false, 'count_steps', true, ...
                  'capacity_scale', scale, 'event_inventory', true);
  if (! isempty (plan.ids))
    % Output shapes of user Functions: their values at t(1) in an
    % initialized interpreted context (the C hook checks every later call).
    if (isempty (statics)), statics = statics_of (model, t, options); endif
    build.external_shapes = struct ('id', {}, 'shape', {});
    for id = plan.ids
      value = statics.current{id};
      if (! isa (value, 'double') || ! isreal (value) || issparse (value) || ndims (value) != 2)
        unsupported (['Function ''%s'' returned a %s value at t = %.17g; accelerated builds ' ...
                      'need real double matrices'], statics.model.blocks(id).name, ...
                     value_class (value), t(1));
      endif
      build.external_shapes(end+1) = struct ('id', id, 'shape', size (value));
    endfor
  endif
  if (! isempty (plan.translations))
    % Candidates for C translation (translate_functions).  They stay in
    % external_shapes: ob_codegen translates a block only when its inputs and
    % output are 1x1 in the compiled model, and otherwise keeps the Octave
    % call.  The note puts the digest of the file's path and text into the
    % source, and so into the compiled file's key.
    notes = arrayfun (@(item) sprintf ('%s: translated from its Octave file, sha1 %s', ...
                                       item.name, item.digest), ...
                      plan.translations, 'uniformoutput', false);
    build.function_translations = struct ('id', {plan.translations.id}, ...
                                          'expression', {plan.translations.expression}, ...
                                          'inputs', {plan.translations.inputs}, 'note', notes);
  endif
  scratch = [tempname(cache, 'ob_gen_') '.c'];
  unwind_protect
    try
      % The config only feeds the omitted CSV runner; any valid grid will do.
      span = max (1, abs (t(1)));
      generated = ob_codegen (model, scratch, [t(1) t(1)+span span], options, build);
    catch err
      unsupported ('%s', strrep (err.message, 'ob_codegen: ', ''));
    end_try_catch
    source = fileread (scratch);
  unwind_protect_cleanup
    if (exist (scratch, 'file')), unlink (scratch); endif
  end_unwind_protect
  events = false; guards = [];
  % Adaptive typed exports already count accepted steps in the solver.
  if (strcmp (plan.exporter, 'typed'))
    if (! (! strcmp (options.solver, 'rk4') && generated.continuous_state_count > 0))
      source = instrument_steps (source);
    endif
    [source, events] = instrument_events (source);
    if (events)
      % ob_codegen_conditional built this inventory for the source itself.
      if (isfield (generated, 'event_inventory'))
        guards = generated.event_inventory;
      else
        guards = event_guards (model);
      endif
    endif
  endif
  % The export's ob_external_call table (call index k is plan.ids(k)) keeps
  % every Function without a C mapping: a block compiled to C
  % (translate_functions) still calls Octave for a NaN or Inf C value.
  % external lists the blocks that call Octave at every evaluation.
  translated = zeros (1, 0);
  if (isfield (generated, 'translated_functions')), translated = generated.translated_functions; endif
  compiled = ismember (plan.ids, translated);
  calls = struct ('ids', plan.ids, 'names', {plan.names});
  gateway = ob_accelerate_gateway (! isempty (calls.ids), events);
  source = hide_export_symbols (source, generated.link_flags);
  key = hash ('sha1', [source gateway compile_flags() strjoin(generated.link_flags) OCTAVE_VERSION computer() 'ob-accelerate-v3']);
  name = ['ob_accel_' key(1:32)];
  entry = struct ('name', name, 'source', fullfile (cache, [name '.c']), ...
                  'binary', fullfile (cache, [name '.' mexext()]), 'text', [source gateway], ...
                  'link_flags', {generated.link_flags}, 'delay_capacity', delay_capacity (source), ...
                  'delay_shortest', delay_shortest (source), 'capacity_scale', scale, ...
                  'generated', struct ('shapes', {generated.shapes}, 'offsets', generated.offsets, ...
                                       'sample_times', generated.sample_times), ...
                  'plan', plan, 'calls', calls, 'translated', {plan.names(compiled)}, ...
                  'external', {plan.names(! compiled)}, ...
                  'statics', statics, 'events', events, 'guards', guards);
endfunction

function source = hide_export_symbols (source, link_flags)
  % Give the export's external symbols (ob_sample_period, ob_model_step, ...)
  % hidden visibility outside Windows.  Octave loads MEX files with
  % RTLD_GLOBAL, so on ELF systems a default-visible symbol of a later
  % accelerator binds to the same-named symbol of the first one loaded,
  % unless the link binds it locally; Ubuntu's Octave links with
  % -Wl,-Bsymbolic-functions after -Wl,-Bsymbolic, which binds functions
  % only, so the gateway read another model's ob_sample_period (an empty
  % ticks array).  Windows DLLs never interpose.  The headers the export
  % includes are included first, outside the hidden region, so that the C
  % library keeps default visibility (their include guards make the
  % export's own #include lines no-ops); the gateway, with mexFunction,
  % follows the pop.  -fvisibility=hidden cannot be used: it would also hide
  % the __octave_mex_soversion__ that mkoctfile adds, and Octave then
  % refuses the file.
  guard = '#if defined(__GNUC__) && !defined(_WIN32) && !defined(__CYGWIN__)';
  prefix = {guard, '#include <math.h>', '#include <float.h>', '#include <stddef.h>', ...
          '#include <string.h>', '#include <stdio.h>', '#include <stdlib.h>', ...
          '#pragma GCC visibility push(hidden)', '#endif', ''};
  if (! isempty (link_flags))
    % Library imports need default visibility just like the system headers.
    headers = regexp (source, '(?m)^#include <(?:ida|nvector|sunmatrix|sunlinsol)/[^>]+>', 'match');
    prefix = [prefix(1:end-3) headers(:)' prefix(end-2:end)];
  endif
  suffix = {'', guard, '#pragma GCC visibility pop', '#endif', ''};
  source = [strjoin(prefix, char (10)) source strjoin(suffix, char (10))];
endfunction

function source = instrument_steps (source)
  % Add the step counter for exports without an adaptive integrator.
  % Adaptive models count distinct accepted times directly. Every place that must be
  % instrumented is matched exactly; a source of any other shape is
  % rejected (unsupported) rather than miscounted.
  %
  % Steps: ob_run counts one step per RK4 segment that has continuous
  % states to integrate (none while every enabled body with states is
  % disabled and the root has none) and, with zero crossings, one per
  % accepted event flow (each '*m=candidate;' commit in
  % ob_integrate_events).
  %
  if (! isempty (strfind (source, 'integration_steps')) || ! isempty (strfind (source, 'ob_accel_')))
    unsupported ('the typed export already declares accelerator fields');
  endif
  marker = '} ob_model;';
  if (numel (strfind (source, marker)) != 1)
    unsupported ('the typed export has no unique root context');
  endif
  source = strrep (source, marker, ['  double integration_steps;' char(10) marker]);
  % Activity of the shared continuous states (ob_shared_rhs guards).
  active = '1';
  body = regexp (source, 'static int ob_shared_rhs\(.*?\n  return OB_OK;\}', 'match', 'once');
  if (! isempty (body))
    guards = regexp (body, '\n  if\(([^\n]*?)\)memcpy\(dy\+', 'tokens');
    if (isempty (guards)), active = '0';
    else active = strjoin (cellfun (@(g) ['(' strrep(g{1}, 'm->', 'work.') ')'], guards, 'uniformoutput', false), '||');
    endif
  endif
  call = 'status=ob_integrate_shared(&work,start,end);';
  source = strrep (source, call, ['work.integration_steps+=(' active ')?1.0:0.0;' call]);
  call = 'status=ob_integrate(&work,start,end,work.state);';
  source = strrep (source, call, ['work.integration_steps+=1.0;' call]);
  source = strrep (source, '*m=candidate;', '*m=candidate;m->integration_steps+=1.0;');
  uses = numel (regexp (source, 'ob_integrate(_shared)?\(&work', 'match')) ...
         + numel (strfind (source, '*m=candidate;'));
  if (uses != numel (strfind (source, 'integration_steps+=')))
    unsupported ('the typed export integrates in a way the step counter does not recognize');
  endif
endfunction

function [source, events] = instrument_events (source)
  % Events: the C context counts each guard record once per guard and
  % instant (event_count).  Every counting site is instrumented with
  % ob_run's direction and passed to the gateway's ob_accel_event with a kind
  % (1 continuous-control change, 2 plateau departure, 3 located crossing):
  % the ob_event_record calls of the first two (through ob_accel_record,
  % which logs only records that count) and the inline counter of the
  % crossing loop, which already applies ob_run's origin_departures rule
  % (time of the search origin, no second record after an arrival from the
  % other side).  Directions: sign (after - before) of a continuous control,
  % the outgoing regime of a departure, sign (after - before) of a crossing.
  % Each search step (one pass of ob_integrate_events' loop) starts with
  % ob_accel_search, so every record carries its step and
  % ob_accelerate_events can order the records of one step as ob_run does.
  % The C counters themselves are never changed.
  events = ! isempty (strfind (source, 'static void ob_event_record('));
  if (! events), return; endif
  unknown = 'the typed export records events in a way the accelerator does not recognize';
  record_end = '  if(!m->event_reported[index]){m->event_count++;m->last_event_time=time;m->event_reported[index]=1;}}';
  if (numel (strfind (source, record_end)) != 1), unsupported (unknown); endif
  calls = numel (strfind (source, 'ob_event_record(m,'));
  counters = numel (strfind (source, 'event_count++'));
  search = 'const double begin=m->time;double finish=endpoint;';
  if (numel (strfind (source, search)) != 1), unsupported (unknown); endif
  source = strrep (source, search, [search 'ob_accel_search();']);
  source = strrep (source, record_end, [record_end char(10) ...
    'static void ob_accel_search(void);' char(10) ...
    'static void ob_accel_event(size_t index, double time, int direction, int kind);' char(10) ...
    'static void ob_accel_record(ob_model *m, size_t index, double time, int direction, int kind) {' char(10) ...
    '  const size_t before = m->event_count;' char(10) ...
    '  ob_event_record(m, index, time);' char(10) ...
    '  if (m->event_count != before) ob_accel_event(index, time, direction, kind);' char(10) '}']);
  source = regexprep (source, ['ob_event_sign\(at\.value\[(\d+)\]\)!=m->([A-Za-z0-9_.]+)\)' ...
                               '\{ob_event_record\(m,(\d+),begin\);changed=1;\}'], ...
                      ['ob_event_sign(at.value[$1])!=m->$2){ob_accel_record(m,$3,begin,' ...
                       'ob_event_sign((double)(ob_event_sign(at.value[$1])-m->$2)),1);changed=1;}']);
  source = strrep (source, '!=ob_event_side(i,mode)){ob_event_record(m,i,begin);}', ...
                   '!=ob_event_side(i,mode)){ob_accel_record(m,i,begin,ob_event_side(i,mode),2);}');
  % The crossing loop's counting statement, exactly as ob_emit_c_event_root
  % emits it (last_event_time keeps the latest counted time).
  latest = 'if(m->event_count==1||when>m->last_event_time)m->last_event_time=when;';
  crossing = ['if(!m->event_reported[i]){m->event_count++;' latest 'm->event_reported[i]=1;}'];
  source = strrep (source, crossing, ...
                   [crossing(1:end-1) 'ob_accel_event(i,when,ob_event_sign(sampled.value[i]-at.value[i]),3);}']);
  % Every ob_event_record call site now goes through ob_accel_record (one
  % call remains, inside it), and every inline counter other than the one in
  % ob_event_record logs its record.
  if (numel (strfind (source, 'ob_accel_record(m,')) != calls ...
      || numel (strfind (source, 'ob_event_record(m,')) != 1 ...
      || numel (strfind (source, 'ob_accel_event(i,when,')) != counters - 1)
    unsupported (unknown);
  endif
endfunction

function capacity_error (t, failed, capacity, retries, detail)
  if (! isempty (detail)), detail = [' and ' detail]; endif
  error ('octave_blocks:accelerate_capacity', ...
         ['ob_accelerate: compiled model failed at t = %.17g (sample %d): Transport Delay ' ...
          'history exceeded its compiled capacity of %s samples (OB_DELAY_OVERFLOW) after ' ...
          '%d enlargements%s; delayed discontinuities accumulate faster than the history ' ...
          'allows, so run interpreted (accelerate=''auto'' does so automatically)'], ...
         t(max (1, failed)), failed, capacity_text (capacity), retries, detail);
endfunction

function key = export_fingerprint (model, options, t, cache, translations)
  % Byte-exact digest of the export inputs through Octave's binary format.
  % That format records whether a string was single- or double-quoted, so
  % the normalized solver name is hashed as character codes ('rk4' and the
  % default "rk4" are the same setting).
  options.accelerate = true;
  options.solver = double (options.solver);
  % With translate_functions off (ob_solver_options then leaves the field
  % out) the digest covers exactly what it did before the option existed.
  translate = isfield (options, 'translate_functions') && options.translate_functions;
  % How each Function name resolves now: whether a builtin is shadowed
  % decides between C math and an Octave call (ob_c_function), so an export
  % made before a user file appeared (or disappeared) is not reused.
  names = reshape (unique (function_names (model)), 1, []);
  resolution = cell (size (names));
  for k = 1:numel (names)
    resolution{k} = {exist(names{k}), function_file(names{k})};
  endfor
  data = struct ('model', model, 'options', options, 't', t, 'cache', cache, ...
                 'functions', {[names; resolution]}, 'version', 'ob-accelerate-v2');
  if (translate)
    % Path, text digest and translation (or the reason there is none) of
    % every user Function file, so an edit, a move, or a builtin it calls
    % becoming shadowed gives a new export.
    data.translations = translations;
  endif
  file = [tempname() '.ob-fingerprint'];
  unwind_protect
    save ('-binary', file, 'data');
    fid = fopen (file, 'rb');
    bytes = fread (fid, Inf, 'uint8=>char')';
    fclose (fid);
  unwind_protect_cleanup
    if (exist (file, 'file')), unlink (file); endif
  end_unwind_protect
  key = hash ('sha1', bytes);
endfunction

function names = function_names (model)
  % Function and Multiple Function names, through every subsystem body.
  names = {};
  if (! isstruct (model) || ! isscalar (model) || ! isfield (model, 'blocks') ...
      || ! isstruct (model.blocks) || ! isfield (model.blocks, 'type'))
    return;
  endif
  for k = 1:numel (model.blocks)
    block = model.blocks(k);
    if (any (strcmp (block.type, {'Function', 'Multiple Function'})))
      if (isfield (block, 'name') && ischar (block.name) && isvarname (block.name))
        names{end+1} = block.name;
      endif
    elseif (isfield (block, 'value') && isstruct (block.value))
      names = [names function_names(block.value)];
    endif
  endfor
endfunction

function translations = function_translations (model, options)
  % For translate_functions: each Function name's user file (path, text
  % digest) and its C translation, or why there is none.  Empty when the
  % option is off, so that nothing is read.
  translations = struct ('name', {}, 'file', {}, 'digest', {}, 'ok', {}, 'reason', {}, ...
                         'expression', {}, 'inputs', {});
  if (! isfield (options, 'translate_functions') || ! options.translate_functions), return; endif
  names = reshape (unique (function_names (model)), 1, []);
  for k = 1:numel (names)
    [file, reason] = ob_function_source (names{k});
    digest = '';
    translation = struct ('ok', false, 'reason', reason, 'expression', '', 'inputs', 0);
    if (! isempty (file))
      try
        text = fileread (file);
        digest = hash ('sha1', [file char(10) text]);
        translation = ob_function_translate (names{k}, file, text);
      catch err
        translation.reason = ['cannot read the file: ' err.message];
      end_try_catch
    endif
    translations(end+1) = struct ('name', names{k}, 'file', file, 'digest', digest, ...
                                  'ok', translation.ok, 'reason', translation.reason, ...
                                  'expression', translation.expression, 'inputs', translation.inputs);
  endfor
endfunction

function file = function_file (name)
  try
    file = functions (str2func (name)).file;
  catch
    file = '';
  end_try_catch
endfunction

function yes = same_folder (folders, folder)
  if (ispc ())
    yes = strcmpi (strrep (folders, '\', '/'), strrep (folder, '\', '/'));
  else
    yes = strcmp (folders, folder);
  endif
endfunction

function [plan, compiled] = require_subset (model, options, translations)
  % Reject what the exporters or this gateway do not cover before
  % generating or compiling anything, and choose the exporter.  translations
  % (function_translations) marks the Functions without a C mapping that
  % translate_functions may compile to C (plan.translations).  compiled
  % (requested by the engine) holds ob_compile_model's flat, signal_map
  % and paths.
  if (! isstruct (model) || ! isscalar (model) || ! isfield (model, 'blocks') ...
      || ! isstruct (model.blocks) || ! isfield (model.blocks, 'type'))
    error ('octave_blocks:accelerate_argument', 'ob_accelerate: expected a model struct with blocks');
  endif
  if (nargout > 1)
    [flat, signal_map, paths] = ob_compile_model (model);
    compiled = struct ('flat', {flat}, 'signal_map', {signal_map}, 'paths', {paths});
  else
    flat = ob_compile_model (model);
  endif
  types = {flat.blocks.type};
  if (isempty (types))
    unsupported ('the model has no blocks');
  endif
  typed = any (ismember (types, {'Conditional Subsystem', 'Multiple Function', 'Function Output'})) ...
          || ob_has_continuous_control (model) || options.zero_crossings;
  plan = struct ('exporter', 'flat', 'ids', zeros (1, 0), 'names', {{}}, ...
                 'translations', struct ('id', {}, 'name', {}, 'expression', {}, ...
                                         'inputs', {}, 'digest', {}));
  if (typed)
    plan.exporter = 'typed';
    return;
  endif
  if (! strcmp (options.solver, 'rk4') && ! (isa (options.reltol, 'double') ...
      && isa (options.abstol, 'double') && isa (options.maxstep, 'double')))
    % ob_run takes the Dormand-Prince path that the C port reproduces only
    % for double settings; otherwise Octave's ode45 runs in their class.
    unsupported ('%s C export needs double reltol, abstol and maxstep', options.solver);
  endif
  % Function blocks without a C mapping (ob_c_function) call Octave.
  counts = accumarray (flat.edges(:,3), 1, [numel(types) 1]);
  for id = find (strcmp (types, 'Function'))
    name = flat.blocks(id).name;
    try
      ob_c_function (name, counts(id));
    catch
      if (! ischar (name) || ! isvarname (name))
        unsupported ('Function block %d has no valid function name', id);
      endif
      plan.ids(end+1) = id;
      plan.names{end+1} = name;
      % A translation whose declared inputs match the block's.
      k = find (strcmp ({translations.name}, name), 1);
      if (! isempty (k) && translations(k).ok && translations(k).inputs == counts(id))
        plan.translations(end+1) = struct ('id', id, 'name', name, ...
                                           'expression', translations(k).expression, ...
                                           'inputs', counts(id), 'digest', translations(k).digest);
      endif
    end_try_catch
  endfor
endfunction

function guards = event_guards (model)
  % The typed exporter's static guard inventory, as ob_codegen_conditional
  % builds it: C record index i (zero-based) is guards(i+1), whose public
  % path, type, channel, side and boundary are those of ob_run's records.
  [unused, guards] = ob_c_event_inventory (ob_c_conditional_unit (model));
endfunction

function text = value_class (value)
  text = class (value);
  if (isnumeric (value) && ! isreal (value)), text = ['complex ' text]; endif
  if (issparse (value)), text = ['sparse ' text]; endif
  if (ndims (value) > 2), text = sprintf ('%d-D %s', ndims (value), text); endif
endfunction

function result = assemble (model, t, options, runtime, generated, values, ticks, steps, records)
  % Mirror ob_run's result fields, field order and value shapes.
  count = numel (t);
  blocks = runtime.model.blocks;
  n = numel (blocks);
  % The gateway stores each sample in a column, with each matrix in
  % column-major order. Reshape the block slice directly.
  flat_values = cell (count, n);
  cores = false (1, n);
  for id = 1:n
    shape = generated.shapes{id};
    width = prod (shape);
    columns = generated.offsets(id) + (1:width);
    if (any (strcmp (blocks(id).type, {'Conditional Subsystem', 'Multiple Function'})))
      cores(id) = true;
    elseif (width == 1)
      flat_values(:, id) = num2cell (values(columns, :).');
    else
      stacked = reshape (values(columns, :), [shape count]);
      flat_values(:, id) = reshape (num2cell (stacked, [1 2]), count, 1);
    endif
  endfor
  % Typed cores have no numeric channel.  A Multiple Function core is the
  % cell of its outputs, which are exactly its Function Output proxies.  A
  % Conditional Subsystem core is an interpreted child context in ob_run;
  % the compiled child context stays in C, and the accelerated core holds
  % only its held outputs (field 'outputs', equal to the interpreted
  % context's), which are exactly its Conditional Output proxies.
  edges = runtime.model.edges;
  for id = find (cores)
    proxies = edges(edges(:, 1) == id, 3)';
    ports = arrayfun (@(p) blocks(p).value, proxies);
    [unused, order] = sort (ports);
    % One cell row of outputs per sample, built without a per-sample loop
    % (it dominated warm calls of long conditional runs).
    per_sample = num2cell (flat_values(:, proxies(order)), 2);
    if (strcmp (blocks(id).type, 'Multiple Function'))
      flat_values(:, id) = per_sample;
    else
      flat_values(:, id) = num2cell (cell2struct (per_sample', {'outputs'}, 1));
    endif
  endfor
  result = struct ('t', t(:), 'values', {flat_values}, 'order', runtime.order, ...
                   'solver', options.solver, 'solver_options', options, ...
                   'integration_steps', steps);
  result.flat_values = flat_values;
  result.signal_map = runtime.signal_map;
  result.block_paths = runtime.block_paths;
  result.compiled_model = runtime.model;
  result.inputs = runtime.model.inputs;
  result.sample_hits = ob_accelerate_hits (runtime, t, ticks, generated.sample_times);
  result.sample_times = runtime.rates;
  result.events = runtime.events;
  if (! isempty (records)), result.events = [result.events records]; endif
  result.values = ob_root_values (flat_values, runtime.signal_map, numel (model.blocks));
  % The same fields as an ob_run result (see ob_run).
  result.accelerated = true;
  result.accelerate_fallback = [];
endfunction

function capacity = delay_capacity (source)
  capacity = [];
  match = regexp (source, 'const size_t ob_delay_capacity\[OB_DELAY_COUNT\] = \{([0-9,]+)\};', 'tokens', 'once');
  if (! isempty (match)), capacity = str2double (strsplit (match{1}, ',')); endif
endfunction

function shortest = delay_shortest (source)
  shortest = [];
  match = regexp (source, 'static const double ob_delay_shortest = ([^;]+);', 'tokens', 'once');
  if (! isempty (match)), shortest = str2double (match{1}); endif
endfunction

function text = capacity_text (capacity)
  text = strjoin (arrayfun (@num2str, capacity, 'uniformoutput', false), '/');
endfunction

function text = status_text (status, entry, options, message, call)
  switch (status)
    case 1, text = 'invalid time or sample schedule (OB_BAD_ARGUMENT)';
    case 2, text = 'a signal became nonfinite (OB_NONFINITE)';
    case 3, text = 'root input error (OB_INPUT_ERROR)';
    case 4, text = 'nonsettling or chattering event regime, or event limit reached (OB_EVENT_ERROR)';
    case 6
      % The same limit and wording as ob_run (private/ob_runtime_integrate.m).
      text = sprintf (['Transport Delay of %.17g needs more than 1e6 segments per output ' ...
                       'interval (OB_DELAY_SEGMENTS)'], entry.delay_shortest);
    case 7
      % ob_run: "<solver> failed to reach time ... with finite states".
      text = sprintf (['%s failed to reach the end of an integration segment with finite ' ...
                       'states (OB_STEP_FAILED)'], options.solver);
    case 8
      text = sprintf ('Function ''%s'' failed (OB_EXTERNAL_ERROR): %s', entry.calls.names{call}, message);
    case -1, text = 'out of memory or no worker thread';
    otherwise, text = sprintf ('error code %d', status);
  endswitch
endfunction

function flags = compile_flags ()
  % No FMA contraction, so arithmetic rounds as in Octave on any target.
  flags = '-O2 -ffp-contract=off';
  if (! ispc ()), flags = [flags ' -pthread -DOB_ACCEL_PTHREAD']; endif
endfunction

function [compiler, note] = build (entry, cache)
  % Compile entry.text into entry.binary.  compiler is 'direct' when the
  % recorded compile and link commands built it in one shell call, and
  % 'mkoctfile' when mkoctfile did; note says why it was not direct.
  %
  % The first build with a toolchain (record_toolchain) runs mkoctfile
  % --verbose and records the commands it echoes, with its MEX version
  % object, in the cache.  Later builds run exactly those commands with
  % their own file names (direct_build), which skips mkoctfile's process,
  % its MEX version compile, and Octave's cd and movefile calls.  The
  % compiler, flags, libraries and link order are mkoctfile's, so the
  % compiled code is the same.  Whenever the commands are unknown, cannot be
  % recorded or fail, compile builds with mkoctfile as before (its errors
  % unchanged).  OB_ACCELERATOR_DIRECT=0 always uses compile.
  flags = compile_flags ();
  libraries = entry.link_flags;
  compiler = 'mkoctfile';
  if (strcmp (getenv ('OB_ACCELERATOR_DIRECT'), '0'))
    compile (entry.source, entry.binary, entry.text, flags, libraries);
    note = 'OB_ACCELERATOR_DIRECT is 0';
    return;
  endif
  chain = toolchain (cache, flags, libraries);
  note = chain.note;
  switch (chain.state)
    case 'direct'
      if (direct_build (entry, cache, chain))
        compiler = 'direct';
        note = '';
        return;
      endif
      compile (entry.source, entry.binary, entry.text, flags, libraries);
      % mkoctfile succeeded where the recorded commands failed: use
      % mkoctfile for the rest of the session and record them again in the
      % next one.
      note = 'the recorded commands failed where mkoctfile succeeded';
      forget_toolchain (chain, note);
    case 'unknown'
      [built, chain] = record_toolchain (entry, cache, chain, flags, libraries);
      note = chain.note;
      if (! built)
        compile (entry.source, entry.binary, entry.text, flags, libraries);
        % The verbose build (with compile's SUNDIALS 6 retry) failed where
        % the plain one succeeded: do not try again in this session; the
        % next one records again.
        chain.state = 'none';
        toolchain_memo (chain.slot, chain);
      endif
    otherwise
      compile (entry.source, entry.binary, entry.text, flags, libraries);
  endswitch
endfunction

function chain = toolchain (cache, flags, libraries)
  % The recorded commands for this toolchain and cache: from this session
  % or the cache's record file.  state is 'direct' (commands known),
  % 'none' (mkoctfile only, see note) or 'unknown' (not recorded yet).
  key = toolchain_key (flags, libraries);
  slot = [key '|' cache];
  chain = toolchain_memo (slot);
  if (! isempty (chain))
    if (! strcmp (chain.state, 'direct') || exist (fullfile (cache, chain.object), 'file'))
      return;
    endif
  endif
  name = ['ob_toolchain_' key(1:16)];
  chain = struct ('state', 'unknown', 'key', key, 'slot', slot, 'cache', cache, ...
                  'record', fullfile (cache, [name '.txt']), 'object', [name '.o'], ...
                  'compile', '', 'link', '', 'note', '');
  if (ispc () && any (cache == '%' | cache == '!'))
    % cmd.exe expands %...% even inside double quotes, and !...! where
    % delayed expansion is turned on.
    chain.state = 'none';
    chain.note = 'the cache path contains % or !, which cmd.exe can expand';
    toolchain_memo (slot, chain);
    return;
  endif
  % The record holds commands that the shell runs: on POSIX use it only in a
  % folder that no other user can write to (not, say, a folder that another
  % user created under /tmp).
  [details, err] = stat (cache);
  if (! ispc () && (err != 0 || ! private_to_user (details)))
    chain.state = 'none';
    chain.note = 'the cache folder is not private to this user';
    toolchain_memo (slot, chain);
    return;
  endif
  [details, err] = stat (chain.record);
  if (err != 0), return; endif
  if (! ispc () && ! private_to_user (details))
    chain.state = 'none';
    chain.note = 'the toolchain record is not private to this user';
    toolchain_memo (slot, chain);
    return;
  endif
  try
    lines = regexp (fileread (chain.record), '\r?\n', 'split');
  catch
    return;
  end_try_catch
  if (numel (lines) < 4 || ! strcmp (lines{1}, 'ob-toolchain-v1') || ! strcmp (lines{2}, key))
    return;
  endif
  if (strcmp (lines{3}, 'none'))
    chain.state = 'none';
    chain.note = lines{4};
  elseif (strcmp (lines{3}, 'direct') && numel (lines) >= 5 && ! isempty (lines{4}) ...
          && ! isempty (lines{5}) && exist (fullfile (cache, chain.object), 'file'))
    chain.state = 'direct';
    chain.compile = lines{4};
    chain.link = lines{5};
  else
    return;
  endif
  toolchain_memo (slot, chain);
endfunction

function yes = private_to_user (details)
  % A file or folder (stat details) owned by this user that no other user
  % can write to; group write only for the user's own group (user private
  % groups with umask 002).
  yes = details.uid == geteuid () && bitand (details.mode, 2) == 0 ...
        && (bitand (details.mode, 16) == 0 || details.gid == getegid ());
endfunction

function chain = toolchain_memo (slot, chain)
  % Toolchains known in this session, by key and cache folder.
  persistent memo
  if (isempty (memo)), memo = containers.Map (); endif
  if (nargin > 1)
    memo(slot) = chain;
  elseif (isKey (memo, slot))
    chain = memo(slot);
  else
    chain = [];
  endif
endfunction

function key = toolchain_key (flags, libraries)
  % Everything that decides mkoctfile's commands: the Octave build, the
  % mkoctfile function and driver, the libraries, and the environment the
  % driver reads (its variables, with CFLAGS and LDFLAGS as compile sets
  % them, and PATH, which finds the compiler).
  bindir = __octave_config_info__ ('bindir');
  driver = fullfile (bindir, sprintf ('mkoctfile-%s%s', OCTAVE_VERSION, __octave_config_info__ ('EXEEXT')));
  [stamp, err] = stat (driver);
  if (err == 0), stamp = sprintf ('%.17g %.17g', stamp.mtime, stamp.size); else stamp = ''; endif
  names = {'PATH', 'OCTAVE_HOME', 'OCTAVE_EXEC_HOME', 'CC', 'CXX', 'CPP', 'F77', 'CPPFLAGS', ...
           'CPICFLAG', 'CXXPICFLAG', 'FPICFLAG', 'CFLAGS', 'CXXFLAGS', 'FFLAGS', 'XTRA_CFLAGS', ...
           'XTRA_CXXFLAGS', 'ALL_CFLAGS', 'ALL_CXXFLAGS', 'ALL_FFLAGS', 'INCFLAGS', 'INCLUDEDIR', ...
           'OCTINCLUDEDIR', 'LIBDIR', 'OCTLIBDIR', 'LDFLAGS', 'ALL_LDFLAGS', 'DL_LD', 'DL_LDFLAGS', ...
           'LD_CXX', 'CXXLD', 'LD_STATIC_FLAG', 'RDYNAMIC_FLAG', 'LFLAGS', 'LIBS', 'FLIBS', ...
           'LIBOCTAVE', 'LIBOCTINTERP', 'LIBOCTMEX', 'OCTAVE_LIBS', 'OCTAVE_LINK_DEPS', ...
           'OCTAVE_LINK_OPTS', 'OCT_LINK_DEPS', 'OCT_LINK_OPTS', 'BLAS_LIBS', 'LAPACK_LIBS', ...
           'FFTW3_LDFLAGS', 'FFTW3_LIBS', 'FFTW3F_LDFLAGS', 'FFTW3F_LIBS', 'FFTW_LIBS', ...
           'READLINE_LIBS', 'SPECIAL_MATH_LIB', 'F77_INTEGER8_FLAG', 'DEPEND_FLAGS', ...
           'DEPEND_EXTRA_SED_PATTERN', 'RANLIB'};
  values = cellfun (@getenv, names, 'uniformoutput', false);
  values{strcmp (names, 'CFLAGS')} = flags;
  if (! ispc ()), values{strcmp (names, 'LDFLAGS')} = [getenv('LDFLAGS') ' -pthread']; endif
  settings = cellfun (@(name, value) [name '=' value], names, values, 'uniformoutput', false);
  key = hash ('sha1', strjoin ([{'ob-toolchain-v1', OCTAVE_VERSION, computer(), mexext(), ...
                                 which('mkoctfile'), driver, stamp, sprintf('%s ', libraries{:})}, ...
                                settings], char (10)));
endfunction

function [built, chain] = record_toolchain (entry, cache, chain, flags, libraries)
  % Build entry with mkoctfile --verbose, as compile does on Windows (in
  % the cache folder, with relative file names), but with mkoctfile's
  % temporary files in a private subfolder, and record the echoed commands
  % (ob_accelerate_commands) and mkoctfile's MEX version object for direct
  % builds.  built is false when this build failed (compile then builds).
  built = false;
  [unused, base] = fileparts (entry.binary);
  number = floor (rand () * 1e9);
  temporary = sprintf ('%s_%d_%d', base, getpid (), number);
  probe = sprintf ('ob_probe_%d_%d', getpid (), number);
  target = [temporary '.' mexext()];
  source = [base '.c'];
  if (! store_source (entry.source, entry.text))
    chain.note = 'cannot write the source without a shell';
    return;
  endif
  [ok, unused] = mkdir (cache, probe);
  if (! ok)
    chain.note = 'cannot create a folder for mkoctfile''s temporary files';
    return;
  endif
  previous_directory = pwd ();
  variables = {'CFLAGS', 'LDFLAGS', 'TMPDIR', 'TMP', 'TEMP'};
  previous = cellfun (@getenv, variables, 'uniformoutput', false);
  unwind_protect
    setenv ('CFLAGS', flags);
    if (! ispc ()), setenv ('LDFLAGS', [previous{2} ' -pthread']); endif
    cd (cache);
    for variable = variables(3:end), setenv (variable{1}, probe); endfor
    try
      [output, status] = mkoctfile ('--mex', '--verbose', '-o', target, source, libraries{:});
      if (status != 0 && any (strcmp (libraries, '-lsundials_core')))
        % As in compile: SUNDIALS 6 provides the core routines in the
        % component libraries.  The commands that linked are recorded, under
        % the key of the requested libraries, as compile links them there.
        libraries(strcmp (libraries, '-lsundials_core')) = [];
        [output, status] = mkoctfile ('--mex', '--verbose', '-o', target, source, libraries{:});
      endif
    catch err
      chain.note = ['mkoctfile --verbose failed: ' err.message];
      return;
    end_try_catch
    if (status != 0 || ! exist (fullfile (cache, target), 'file'))
      chain.note = 'mkoctfile --verbose failed';
      return;
    endif
    publish (fullfile (cache, target), entry.binary);
    built = true;
    commands = ob_accelerate_commands (output, probe, source, target, chain.object);
    chain.state = 'none';
    chain.note = commands.note;
    transient = false;
    if (commands.ok)
      [chain, transient] = keep_version_object (chain, commands, cache);
    endif
    if (transient)
      % For example a file held by a virus scanner: mkoctfile for the rest
      % of this session, and record again in the next one.
      toolchain_memo (chain.slot, chain);
    else
      save_toolchain (chain);
    endif
  unwind_protect_cleanup
    cd (previous_directory);
    restore_environment (variables, previous);
    if (exist (fullfile (cache, target), 'file'))
      [unused, unused_message] = unlink (fullfile (cache, target));
    endif
    confirm = confirm_recursive_rmdir (false);
    [unused, unused_message] = rmdir (fullfile (cache, probe), 's');
    confirm_recursive_rmdir (confirm);
  end_unwind_protect
endfunction

function [chain, transient] = keep_version_object (chain, commands, cache)
  % Keep mkoctfile's compiled MEX version object (it stays in the probe
  % folder where mkoctfile cannot delete it, as on Windows); if only its
  % source is left, compile that with mkoctfile's own command.  Without
  % either the commands cannot link a loadable MEX file.  transient is true
  % when the object exists but cannot be kept now (not saved as a record).
  transient = false;
  object = fullfile (cache, commands.version_object);
  if (! exist (object, 'file') && exist (fullfile (cache, commands.version_source), 'file'))
    [status, unused] = system (commands.version_compile);
    if (status != 0 && exist (object, 'file')), [unused, unused_message] = unlink (object); endif
  endif
  [details, err] = stat (object);
  if (err != 0 || details.size == 0)
    chain.note = 'mkoctfile deleted its MEX version object and source';
    return;
  endif
  kept = fullfile (cache, chain.object);
  if (! exist (kept, 'file'))
    [err, message] = rename (object, kept);
    if (err != 0 && ! exist (kept, 'file'))
      chain.note = ['cannot keep the MEX version object: ' message];
      transient = true;
      return;
    endif
  endif
  chain.state = 'direct';
  chain.compile = commands.compile;
  chain.link = commands.link;
  chain.note = 'mkoctfile --verbose built the file; its commands are recorded for direct builds';
endfunction

function save_toolchain (chain)
  % Remember the toolchain in this session and in the cache's record file
  % (best effort: without the file the next session records it again).
  toolchain_memo (chain.slot, chain);
  if (strcmp (chain.state, 'direct'))
    lines = {'ob-toolchain-v1', chain.key, 'direct', chain.compile, chain.link};
  else
    lines = {'ob-toolchain-v1', chain.key, 'none', strrep(chain.note, char(10), ' ')};
  endif
  store_source (chain.record, [strjoin(lines, char (10)) char(10)]);
endfunction

function forget_toolchain (chain, note)
  % Drop the record and the kept MEX version object (which may be what
  % failed); the next session records both again.  A file that cannot be
  % deleted now (in use by another session) is left as it is.
  chain.state = 'none';
  chain.note = note;
  toolchain_memo (chain.slot, chain);
  for file = {chain.record, fullfile(chain.cache, chain.object)}
    if (exist (file{1}, 'file')), [unused, unused_message] = unlink (file{1}); endif
  endfor
endfunction

function ok = direct_build (entry, cache, chain)
  % One shell call in the cache folder runs the recorded compile and link
  % commands on this build's files (relative names, as mkoctfile got
  % them); the result is published like compile's.  False when the commands
  % fail (compile then builds with mkoctfile).
  ok = false;
  [unused, base] = fileparts (entry.binary);
  temporary = sprintf ('%s_%d_%d', base, getpid (), floor (rand () * 1e9));
  object = [temporary '.o'];
  target = [temporary '.' mexext()];
  built = fullfile (cache, target);
  if (! store_source (entry.source, entry.text)), return; endif
  compile_line = strrep (strrep (chain.compile, '@SRC@', [base '.c']), '@OBJ@', object);
  link_line = strrep (strrep (chain.link, '@OUT@', target), '@OBJ@', object);
  % gcc's messages are discarded: when a command fails, mkoctfile builds
  % the file again and shows them.
  if (ispc ())
    directory = ['cd /d "' cache '"'];
    quiet = ' 2>NUL';
  else
    directory = ['cd ''' strrep(cache, '''', '''\''''') ''''];
    quiet = ' 2>/dev/null';
  endif
  variables = {'TMPDIR', 'TMP', 'TEMP'};
  previous_temporary = cellfun (@getenv, variables, 'uniformoutput', false);
  unwind_protect
    % mkoctfile's builds on Windows ran with temporary files in the cache.
    if (ispc ())
      for variable = variables, setenv (variable{1}, '.'); endfor
    endif
    [status, unused] = system ([directory quiet ' && ' compile_line quiet ' && ' link_line quiet]);
    ok = status == 0 && exist (built, 'file') != 0;
    if (ok), publish (built, entry.binary); endif
  unwind_protect_cleanup
    if (ispc ()), restore_environment (variables, previous_temporary); endif
    for file = {built, fullfile(cache, object)}
      if (exist (file{1}, 'file')), [unused, unused_message] = unlink (file{1}); endif
    endfor
  end_unwind_protect
endfunction

function restore_environment (names, values)
  % Set each variable back to its value before a build; one that was empty
  % (or unset) is unset again.
  for index = 1:numel (names)
    if (isempty (values{index}))
      unsetenv (names{index});
    else
      setenv (names{index}, values{index});
    endif
  endfor
endfunction

function publish (built, binary)
  % Give the new build its cache name without ever replacing a file there
  % (another session may have stored, and loaded, it first): a hard link
  % fails when the name exists.  Where links are unavailable, an existence
  % check and movefile (as in earlier versions) are used.
  if (exist (binary, 'file')), return; endif
  try
    [err, unused] = link (built, binary);
  catch
    err = -1;
  end_try_catch
  if (err == 0 || exist (binary, 'file')), return; endif
  [ok, message] = movefile (built, binary);
  if (! ok && ! exist (binary, 'file'))
    unavailable ('cannot store %s: %s', binary, message);
  endif
endfunction

function ok = store_source (file, text)
  % write_file without a shell where possible (ob_store_file renames the
  % new file in place unless the name exists); false instead of an error
  % when it fails.
  ok = false;
  temporary = [file '.tmp' sprintf('%d', getpid ())];
  fid = fopen (temporary, 'wb');
  if (fid < 0), return; endif
  count = fwrite (fid, text, 'char');
  if (fclose (fid) != 0 || count != numel (text))
    unlink (temporary);
    return;
  endif
  ok = ob_store_file (temporary, file);
  if (! ok && exist (temporary, 'file')), unlink (temporary); endif
endfunction

function compile (file, binary, text, flags, libraries)
  % Write the source and compile to a private name, then rename, so that
  % concurrent sessions never load a partial file.
  [folder, base] = fileparts (binary);
  temporary = fullfile (folder, sprintf ('%s_%d_%d', base, getpid (), floor (rand () * 1e9)));
  write_file (file, text);
  previous = getenv ('CFLAGS'); previous_ld = getenv ('LDFLAGS');
  previous_directory = pwd ();
  temporary_variables = {'TMPDIR','TMP','TEMP'};
  previous_temporary = cellfun(@getenv,temporary_variables,'uniformoutput',false);
  unwind_protect
    setenv ('CFLAGS', flags);
    if (! ispc ()), setenv ('LDFLAGS', [previous_ld ' -pthread']); endif
    try
      if (ispc ())
        cd (folder);
        for variable = temporary_variables, setenv(variable{1},'.'); endfor
        [unused,source_name,source_extension] = fileparts(file);
        [unused,binary_name] = fileparts(temporary);
        target = [binary_name '.' mexext()];
        source = [source_name source_extension];
      else
        target = [temporary '.' mexext()];
        source = file;
      endif
      [output, status] = mkoctfile ('--mex', '-o', target, source, libraries{:});
      if (status != 0 && any (strcmp (libraries, '-lsundials_core')))
        % SUNDIALS 6 provides the core routines in the component libraries.
        libraries(strcmp (libraries, '-lsundials_core')) = [];
        [output, status] = mkoctfile ('--mex', '-o', target, source, libraries{:});
      endif
    catch err
      unavailable ('mkoctfile failed: %s', err.message);
    end_try_catch
    if (status != 0)
      unavailable ('mkoctfile --mex failed for %s:\n%s', file, output);
    endif
    publish ([temporary '.' mexext()], binary);
  unwind_protect_cleanup
    cd (previous_directory);
    for index = 1:numel(temporary_variables)
      setenv(temporary_variables{index},previous_temporary{index});
    endfor
    setenv ('CFLAGS', previous);
    if (! ispc ()), setenv ('LDFLAGS', previous_ld); endif
    for extension = {['.' mexext()], '.o'}
      if (exist ([temporary extension{1}], 'file')), unlink ([temporary extension{1}]); endif
    endfor
  end_unwind_protect
endfunction

function write_file (file, text)
  temporary = [file '.tmp' sprintf('%d', getpid ())];
  fid = fopen (temporary, 'wb');
  if (fid < 0), unavailable ('cannot write %s', temporary); endif
  unwind_protect
    fwrite (fid, text, 'char');
  unwind_protect_cleanup
    fclose (fid);
  end_unwind_protect
  [ok, message] = movefile (temporary, file, 'f');
  if (! ok), unavailable ('cannot write %s: %s', file, message); endif
endfunction

function folder = cache_directory ()
  folder = getenv ('OB_ACCELERATOR_CACHE');
  if (! isempty (folder))
    if (!cache_writable(folder)), unavailable ('OB_ACCELERATOR_CACHE is not writable: %s',folder); endif
    return;
  endif
  if (ispc ())
    base = getenv ('LOCALAPPDATA');
    if (isempty (base)), base = tempdir (); endif
  else
    base = getenv ('XDG_CACHE_HOME');
    if (isempty (base)), base = fullfile (getenv ('HOME'), '.cache'); endif
  endif
  platform = regexprep (computer (), '[^A-Za-z0-9_.-]', '_');
  folder = fullfile (base, 'octave-blocks', 'accelerator', [OCTAVE_VERSION '-' platform]);
  if (!cache_writable(folder))
    folder = fullfile(tempdir(),'octave-blocks','accelerator',[OCTAVE_VERSION '-' platform]);
    if (!cache_writable(folder)), unavailable ('no writable accelerator cache; set OB_ACCELERATOR_CACHE'); endif
  endif
endfunction

function yes = cache_writable (folder)
  yes = false;
  if (!exist(folder,'dir'))
    try
      [ok,unused] = mkdir(folder);
    catch
      return;
    end_try_catch
    if (!ok), return; endif
  endif
  probe = [tempname(folder) '.probe'];
  fid = fopen(probe,'wb');
  if (fid < 0), return; endif
  fclose(fid); unlink(probe); yes = true;
endfunction

function unsupported (varargin)
  error ('octave_blocks:accelerate_unsupported', '%s', ...
         ['ob_accelerate: model is outside the accelerated C subset: ' sprintf(varargin{:})]);
endfunction

function unavailable (varargin)
  error ('octave_blocks:accelerate_unavailable', '%s', ['ob_accelerate: ' sprintf(varargin{:})]);
endfunction
