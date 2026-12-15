function [runtime, values, first, fresh, info] = ob_octave_codegen (model, t, options)
  % ob_run with accelerate = 'octave' (1.2.0, opt-in): run the model's
  % simulation loop in a generated, model-specific Octave function whose
  % results are bit-identical to the interpreted run.
  %
  % [runtime, values, first, fresh, info] = ob_octave_codegen (model, t, options)
  %
  % MODEL, T (a double row of output times, as ob_run checked it) and
  % OPTIONS (normalized by ob_solver_options) are ob_run's.  The outputs are
  % the state of ob_run's own loop: RUNTIME is the context after sample
  % FIRST - 1, VALUES holds rows 1 to FIRST - 1 of the flat values, and
  % FRESH is the loop's reuse flag for sample FIRST (ob_runtime_engine
  % 'owned-step').  ob_run continues its unchanged loop from FIRST: no
  % sample is left after a generated run (FIRST = numel (T) + 1), and FIRST
  % is 2 when the model is outside the subset below and ob_run interprets
  % it from the start.  INFO: mode ('octave' or 'interpreted'), function
  % (the generated function's name), reused (session cache hit), defined
  % (the function was defined in this call), generate_time, run_time and
  % reason (why the model was interpreted, or '').
  %
  % Identity.  The generated loop performs the interpreter's operations
  % for this model (ob_runtime_engine advance's single-hit branch,
  % ob_runtime_integrate's packed_rk4 and flat RK4 branches, its
  % boundaries, delay records and adaptive segments with
  % ob_dormand_prince's own text, and ob_program_eval's block expressions)
  % with the same operands, in the same order and with the same operators,
  % so every value is bit-identical.  Transport Delay outputs, records and
  % jumps, saturating controls with other than finite double scalar inputs
  % and Inport shape checks call the interpreter's own helpers (passed as
  % function handles, since the generated function cannot see this private
  % folder), and every Function block is called with feval at every
  % evaluation the interpreter makes, in the same order.  Derivatives are
  % checked as flat_derivatives checks them, with its error for the first
  % failing Integrator, and ode45 right-hand sides pack derivatives that
  % are not double scalars as pack_states does.  RK4 keeps scalar double
  % states packed only when every derivative is statically a double
  % scalar; otherwise it uses the flat branch's per-integrator arithmetic,
  % which gives the same bits for double scalars and follows the
  % interpreter's cell arithmetic when a Function returns single or integer
  % values.  The generated loop therefore never gives an interval back to
  % the interpreter and never calls user code twice.
  %
  % Subset (otherwise the run is interpreted from the start and the reason
  % is reported): a model with an evaluation program (no algebraic loop,
  % conditional subsystem, Conditional Output, Rate Transition or unknown
  % block) that ob_runtime_engine steps with its single-hit branch (no
  % Unit Delay, Discrete Integrator, resettable or Limited Integrator,
  % sample clock or zero crossings, and learned Transport Delay shapes);
  % solver rk4, or ode45 with double tolerances and maxstep; Integrator
  % states all real full double scalars, or (rk4 only) at least one
  % non-scalar; Step values real full double triples; External Inputs
  % without repeat_step or zero_after; no Function named like a file in
  % this private folder; output times strictly increasing as doubles; a
  % model the fingerprint below can serialize.  See RUNTIME.md (Generated
  % Octave runs).
  %
  % Session cache: the compiled context before its first hit (ob_runtime_engine
  % 'init-static'), the analysis and the generated text are remembered for
  % the 64 most recently used fingerprints of model, options, t(1), the
  % package's install folder, the time stamps and sizes of the interpreter
  % sources the generated code mirrors (source_stamps), the Octave version
  % and every Function name's resolution and file text.  The function is
  % defined without a file (eval of its text; the name is ob_octave_ plus a
  % digest of the text), so nothing depends on the load path or file times.
  % clear all, or clear of the function, is safe: it is defined again when
  % needed.
  persistent memo recent active
  if (isempty (memo)), memo = containers.Map (); recent = {}; active = 0; endif
  info = struct ('mode', 'octave', 'function', '', 'reused', false, 'defined', false, ...
                 'generate_time', 0, 'run_time', 0, 'reason', '');
  clock = tic ();
  % A value the fingerprint cannot serialize (a classdef object, say) leaves
  % the run to the interpreter, without the cache, so the caller sees the
  % interpreter's own result or error.
  key = ''; unkeyed = '';
  try
    key = fingerprint (model, options, t(1));
  catch err
    unkeyed = ['the model cannot be fingerprinted: ' err.message];
  end_try_catch
  if (! isempty (key) && isKey (memo, key))
    entry = memo(key);
    info.reused = true;
    recent = [recent(! strcmp (recent, key)) {key}];
  else
    % Errors here are exactly ob_runtime_init's (the same code).
    entry = struct ('static', ob_runtime_engine ('init-static', model, t(1), options), ...
                    'reason', unkeyed, 'meta', [], 'name', '', 'texts', {{}}, 'names', {{}});
  endif
  runtime = ob_runtime_engine ('init-hit', entry.static);
  values = cell (numel (t), numel (runtime.model.blocks));
  values(1, :) = runtime.current;
  first = 2; fresh = false;
  if (! info.reused && ! isempty (key))
    try
      [entry.reason, entry.meta] = analyze (runtime, options);
      if (isempty (entry.reason))
        [entry.reason, entry.name, entry.texts, entry.names] = generate (entry.meta);
      endif
    catch err
      entry.reason = ['the generator failed: ' err.message];
    end_try_catch
    [memo, recent] = remember (memo, recent, key, entry, active);
  endif
  reason = entry.reason;
  if (isempty (reason))
    reason = entry_check (runtime, entry.meta, t);
  endif
  if (isempty (reason) && ! all (cellfun (@(name) exist (name) == 103, entry.names)))
    reason = define (entry.texts, entry.names);
    info.defined = isempty (reason);
    if (! isempty (reason) && isKey (memo, key))
      % Decided once: later calls with this key interpret at once.
      entry.reason = reason;
      memo(key) = entry;
    endif
  endif
  if (! isempty (reason))
    info.mode = 'interpreted';
    info.reason = reason;
    info.generate_time = toc (clock);
    return;
  endif
  meta = entry.meta;
  info.function = entry.name;
  info.generate_time = toc (clock);
  clock = tic ();
  helpers = struct ('TD', @ob_transport_delay, 'DO', @ob_delay_output, ...
                    'CO', @ob_control_output, 'CHK', @ob_check_port_shape);
  % ACTIVE counts generated runs in progress (a Function block may start a
  % nested ob_run), so that an eviction never clears a running function.
  active += 1;
  unwind_protect
    [L, C, X, D, steps] = feval (entry.name, t, meta.W, runtime.states(meta.ints), ...
                                 runtime.states(meta.delays), runtime.integration_steps, helpers);
  unwind_protect_cleanup
    active -= 1;
  end_unwind_protect
  info.run_time = toc (clock);
  % Rows 2 to N, exactly as the interpreter's runtime.current at each
  % output time: logged values, the constants' value objects, the output
  % times, and the copies (Scope, Inport, Outport) of their sources.
  n = numel (t);
  rows = 2:n;
  if (! isempty (rows))
    for k = 1:numel (meta.lcols)
      values(rows, meta.lcols(k)) = num2cell (L(rows, k));
    endfor
    for k = 1:numel (meta.ccols)
      values(rows, meta.ccols(k)) = C(rows, k);
    endfor
    for id = meta.const_ids
      values(rows, id) = {runtime.model.blocks(id).value};
    endfor
    for id = meta.time_ids
      values(rows, id) = num2cell (t(rows)');
    endfor
    for id = meta.alias_ids
      values(rows, id) = values(rows, meta.root(id));
    endfor
  endif
  runtime.states(meta.ints) = X;
  runtime.states(meta.delays) = D;
  runtime.current = values(n, :);
  runtime.time = t(n);
  runtime.integration_steps = steps;
  first = n + 1;
endfunction

%% Session cache

function [memo, recent] = remember (memo, recent, key, entry, active)
  % A bounded LRU, as ob_accelerate's memo: a full memo forgets the entry
  % used longest ago, and its generated functions (the loop and the ode45
  % norm) unless another entry uses the same name (the same text) or a
  % generated run is in progress (ACTIVE > 0; it may be one of them).
  if (memo.Count >= 64 && ! isKey (memo, key))
    if (isempty (recent)), recent = keys (memo); endif
    old = memo(recent{1});
    remove (memo, recent{1});
    recent(1) = [];
    if (active == 0 && ! isempty (old.names))
      others = values (memo);
      for name = reshape (old.names, 1, [])
        used = false;
        for other = others
          used = used || any (strcmp (other{1}.names, name{1}));
        endfor
        if (! used && exist (name{1}) == 103), clear ('-f', name{1}); endif
      endfor
    endif
  endif
  memo(key) = entry;
  recent = [recent(! strcmp (recent, key)) {key}];
endfunction

function reason = define (texts, names)
  % Define the generated functions as command-line functions: no file, so
  % no load path or file time is involved.  Where eval cannot define a
  % function, a temporary script that defines it is sourced and deleted.
  reason = '';
  for k = 1:numel (texts)
    if (exist (names{k}) == 103), continue; endif
    try
      eval (texts{k});
    catch
    end_try_catch
    if (exist (names{k}) != 103)
      file = [tempname() '.m'];
      try
        fid = fopen (file, 'w');
        fprintf (fid, '1;\n%s\n', texts{k});
        fclose (fid);
        source (file);
      catch
      end_try_catch
      if (exist (file, 'file')), unlink (file); endif
    endif
    if (exist (names{k}) != 103)
      reason = sprintf ('the generated function %s could not be defined', names{k});
      return;
    endif
  endfor
endfunction

function key = fingerprint (model, options, t1)
  % sha1 of a byte-exact serialization of everything the cached entry
  % depends on: the model, the options, the start time, this package's
  % folder and mirrored sources, the Octave version and, for every
  % Function and Multiple Function name, how it resolves and its file's
  % text.
  names = reshape (unique (function_names (model)), 1, []);
  resolution = cell (size (names));
  for k = 1:numel (names)
    file = function_file (names{k});
    digest = '';
    if (! isempty (file))
      try
        digest = hash ('sha1', fileread (file));
      catch
        digest = 'unreadable';
      end_try_catch
    endif
    resolution{k} = {exist(names{k}), file, digest};
  endfor
  data = {'ob-octave-v2', OCTAVE_VERSION (), mfilename ('fullpath'), source_stamps (), ...
          model, options, t1, names, resolution};
  [text, ok] = encode (data);
  if (ok)
    key = hash ('sha1', text);
  else
    key = ['save:' saved_digest(data)];
  endif
endfunction

function stamps = source_stamps ()
  % Modification time and size of each interpreter source whose semantics
  % the generated text copies or hard-codes.  Octave reloads an edited
  % function file by its time stamp, so a key with the same stamps means
  % the interpreter runs the code the entry was generated from; a
  % reinstall or an edit is a new key (this file's own edit also clears
  % the memo, which is persistent here).
  folder = fileparts (mfilename ('fullpath'));
  files = {fullfile(folder, 'ob_dormand_prince.m'), fullfile(folder, 'ob_program_eval.m'), ...
           fullfile(folder, 'ob_runtime_integrate.m'), fullfile(folder, 'ob_runtime_engine.m'), ...
           fullfile(fileparts (folder), 'ob_run.m')};
  stamps = -ones (numel (files), 2);
  for k = 1:numel (files)
    [s, err] = stat (files{k});
    if (! err), stamps(k, :) = [s.mtime s.size]; endif
  endfor
endfunction

function [text, ok] = encode (value)
  % Class, size, complexity, sparsity, field names in order, text lengths
  % and the data's bytes (so -0 and NaN payloads count); objects are not
  % encoded (ok false).  Each level concatenates its children's texts
  % once, so the cost grows with the data times the nesting depth.
  text = ''; ok = true;
  head = [class(value) '|' sprintf('%d,', size (value)) '|'];
  if (isstruct (value))
    names = fieldnames (value);
    parts = cell (1, 1 + numel (value) * numel (names));
    parts{1} = ['S' head sprintf('%d|', numel (names)) strjoin(reshape (names, 1, []), ',') '|'];
    n = 1;
    for k = 1:numel (value)
      for f = 1:numel (names)
        n += 1;
        [parts{n}, ok] = encode (value(k).(names{f}));
        if (! ok), return; endif
      endfor
    endfor
    text = [parts{:}];
  elseif (iscell (value))
    parts = cell (1, 1 + numel (value));
    parts{1} = ['C' head];
    for k = 1:numel (value)
      [parts{k+1}, ok] = encode (value{k});
      if (! ok), return; endif
    endfor
    text = [parts{:}];
  elseif (ischar (value))
    text = ['A' head reshape(value, 1, [])];
  elseif (isobject (value))
    ok = false;
  elseif (islogical (value) || isnumeric (value))
    flags = sprintf ('%d%d|', iscomplex (value), issparse (value));
    if (issparse (value)), value = full (value); endif
    if (islogical (value))
      data = char ('0' + reshape (value, 1, []));
    elseif (iscomplex (value))
      data = [bytes_of(real (value)) bytes_of(imag (value))];
    else
      data = bytes_of (value);
    endif
    text = ['N' head flags data];
  elseif (is_function_handle (value))
    name = func2str (value);
    [inner, ok] = encode (functions (value));
    if (! ok), return; endif
    text = ['F' head sprintf('%d|', numel (name)) name inner];
  else
    ok = false;
  endif
endfunction

function text = bytes_of (value)
  text = char (reshape (typecast (value(:), 'uint8'), 1, []));
endfunction

function digest = saved_digest (data)
  % ob_accelerate's digest through Octave's binary format, for values the
  % encoder above does not cover.
  file = [tempname() '.ob-fingerprint'];
  unwind_protect
    save ('-binary', file, 'data');
    fid = fopen (file, 'rb');
    bytes = fread (fid, Inf, 'uint8=>char')';
    fclose (fid);
  unwind_protect_cleanup
    if (exist (file, 'file')), unlink (file); endif
  end_unwind_protect
  digest = hash ('sha1', bytes);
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

function file = function_file (name)
  try
    file = functions (str2func (name)).file;
  catch
    file = '';
  end_try_catch
endfunction

function reason = entry_check (runtime, meta, t)
  % What the cached code assumed and initialization (which calls Function
  % blocks) decides again on every call: learned delay shapes.
  reason = '';
  for k = 1:numel (meta.delays)
    shape = runtime.states{meta.delays(k)}.shape;
    if (isempty (shape))
      reason = sprintf ('Transport Delay block %d has not learned its input shape', meta.delays(k));
      return;
    elseif (! isequal (shape, meta.shapes{k}))
      reason = sprintf ('the input shape of Transport Delay block %d differs from the generated code''s', ...
                        meta.delays(k));
      return;
    endif
  endfor
  % ob_run checks the times in their own class; as doubles (int64 times
  % beyond 2^53, say) two samples can coincide, which the interpreter
  % rejects at that sample (ob_runtime_step's next_time check).
  gaps = diff (t);
  if (! all (gaps > 0 & isfinite (gaps)))
    reason = 'the output times are not strictly increasing finite doubles';
  endif
endfunction

%% Analysis

function [reason, m] = analyze (runtime, options)
  % The subset check (on the context after its first hit) and everything
  % the emitter needs: block kinds, static types, liveness, hoisted values.
  reason = ''; m = [];
  model = runtime.model;
  plan = [];
  if (isfield (model, 'runtime_info'))
    info = model.runtime_info;
    if (isstruct (info) && isscalar (info) && isfield (info, 'kind') && isfield (info, 'plan') ...
        && ischar (info.kind) && strcmp (info.kind, 'octave-blocks-runtime-info-v1'))
      plan = info.plan;
    endif
  endif
  if (isempty (plan))
    reason = 'the compiled model has no evaluation plan'; return;
  endif
  if (! isfield (plan, 'program'))
    reason = ['the model has no evaluation program (an algebraic loop, a conditional ' ...
              'subsystem, a Conditional Output, a Rate Transition or an unknown block)'];
    return;
  endif
  if (! plan.lite)
    reason = ['the model has a conditional subsystem, a Unit Delay, a Discrete Integrator, ' ...
              'a Rate Transition or a resettable integrator'];
    return;
  endif
  if (any (runtime.next_hits != Inf)), reason = 'the model has sample clocks'; return; endif
  if (options.zero_crossings), reason = 'zero_crossings is true'; return; endif
  if (runtime.embedded || ! isempty (runtime.nested_clocks))
    reason = 'the model has nested clocks'; return;
  endif
  solver = options.solver;
  if (strcmp (solver, 'ode15s')), reason = 'solver ode15s is not supported'; return; endif
  if (strcmp (solver, 'ode45') && ! (isa (options.reltol, 'double') && isa (options.abstol, 'double') ...
                                     && isa (options.maxstep, 'double')))
    reason = 'ode45 needs double reltol, abstol and maxstep'; return;
  endif
  if (plan.limited), reason = 'the model has a Limited Integrator'; return; endif
  program = plan.program;
  blocks = model.blocks;
  count = program.count;
  ints = plan.integrator_blocks;
  for id = ints
    if (plan.codes(id) != 18 || numel (plan.sources{id}) != 1)
      reason = sprintf ('Integrator block %d does not have exactly one input', id); return;
    endif
  endfor
  states = runtime.states(ints);
  if (isempty (ints))
    mode = 'none';
  elseif (all (cellfun (@is_ds, states)))
    mode = 'packed';
  elseif (any (cellfun ('prodofsize', states) != 1))
    if (! strcmp (solver, 'rk4'))
      reason = 'ode45 with non-scalar Integrator states is not supported'; return;
    endif
    mode = 'generic';
  else
    reason = 'scalar Integrator states that are not all real full double'; return;
  endif
  ops = program.ops;
  bad = ops(! ismember (ops, [1 4 5 6 7 8 9 10 11 12 13 14 20 21]));
  if (! isempty (bad))
    reason = sprintf ('the program has an unsupported operation (code %d)', bad(1)); return;
  endif
  if (numel (program.slots) > 2000)
    reason = 'the model has more than 2000 evaluated blocks'; return;
  endif
  if (! isfield (model, 'inputs') || ! iscell (model.inputs))
    reason = 'the compiled model has no input table'; return;
  endif
  for p = 1:numel (model.inputs)
    signal = model.inputs{p};
    if (! isstruct (signal) || ! isscalar (signal) || isfield (signal, 'repeat_step') ...
        || isfield (signal, 'zero_after') || ! all (isfield (signal, {'t', 'values', 'method', 'shape'})) ...
        || ! isa (signal.t, 'double'))
      reason = sprintf ('external input %d repeats, ends at zero or has non-double times', p); return;
    endif
  endfor
  folder = fileparts (mfilename ('fullpath'));
  for k = 1:numel (program.slots)
    id = program.slots(k);
    switch (ops(k))
      case 4
        value = blocks(id).value;
        if (! isnumeric (value) || numel (value) != 3 || ! isa (value, 'double') ...
            || ! isreal (value) || issparse (value))
          reason = sprintf ('Step block %d value is not a real full double [time initial final]', id); return;
        endif
      case 1
        index = blocks(id).value;
        if (! isnumeric (index) || ! isscalar (index) || ! isreal (index) || index != fix (index) ...
            || index < 1 || index > numel (model.inputs))
          reason = sprintf ('External Input block %d has no valid input index', id); return;
        endif
      case {11, 13}
        name = blocks(id).name;
        if (ischar (name) && rows (name) == 1 && exist (fullfile (folder, [name '.m']), 'file'))
          reason = sprintf ('Function block %d is named like a package-private function', id); return;
        endif
    endswitch
  endfor
  delays = plan.delay_blocks;
  shapes = cell (1, numel (delays));
  dsrc = zeros (1, numel (delays));
  for k = 1:numel (delays)
    id = delays(k);
    params = plan.parameters{id};
    if (numel (plan.sources{id}) != 1 || ! isstruct (params) || ! isscalar (params) ...
        || ! all (isfield (params, {'delay', 'initial'})) || ! isa (params.delay, 'double') ...
        || ! isscalar (params.delay) || ! isreal (params.delay))
      reason = sprintf ('Transport Delay block %d has no single input or no double delay', id); return;
    endif
    shapes{k} = runtime.states{id}.shape;
    if (isempty (shapes{k}))
      reason = sprintf ('Transport Delay block %d has not learned its input shape', id); return;
    endif
    dsrc(k) = plan.sources{id};
  endfor

  % Block kinds: 1 held state, 2 constant, 3 time, 4 evaluated op, 5 copy
  % of another block (op 12, op 21 and the sinks), with its root source.
  slots = program.slots;
  nslots = numel (slots);
  kind = zeros (1, count); src = zeros (1, count); slot_of = zeros (1, count);
  kind(program.held) = 1; kind(program.constants) = 2; kind(program.times) = 3;
  for k = 1:nslots
    id = slots(k); slot_of(id) = k;
    if (ops(k) == 12 || ops(k) == 21), kind(id) = 5; src(id) = program.first(k);
    else kind(id) = 4; endif
  endfor
  kind(program.sinks) = 5; src(program.sinks) = program.sink_sources;
  root = 1:count;
  for id = find (kind == 5)
    r = id; hops = 0;
    while (kind(r) == 5 && hops <= count), r = src(r); hops += 1; endwhile
    if (kind(r) == 5 || kind(r) == 0)
      reason = sprintf ('block %d copies no evaluated value', id); return;
    endif
    root(id) = r;
  endfor
  if (any (kind == 0)), reason = 'the program does not cover every block'; return; endif
  jof = zeros (1, count); jof(ints) = 1:numel (ints);
  if (any (kind(ints) != 1)), reason = 'an Integrator is not a held block'; return; endif

  routes = zeros (1, numel (ints));
  for j = 1:numel (ints), routes(j) = plan.sources{ints(j)}; endfor

  % Static types: ds marks values that are always real full double scalars.
  % Held states count as such in packed mode.  RK4 stages add derivatives
  % to the states, so a derivative that is not statically a double scalar
  % (a Function's, say, which may return single) could change a state's
  % class: such models take the per-integrator (generic) RK4 code, whose
  % arithmetic is the flat branch's (bitwise the packed one's for double
  % scalars) and which types nothing held.  ode45 states always come from
  % its double solution vector (pack_states converts), so they stay packed.
  for pass = 1:2
    ds = false (1, count);
    ds(program.held) = strcmp (mode, 'packed');
    for id = program.constants, ds(id) = is_ds (blocks(id).value); endfor
    ds(program.times) = true;
    for k = 1:nslots
      id = slots(k); f = program.first(k); s = program.second(k);
      switch (ops(k))
        case 5
          ds(id) = is_ds (blocks(id).value) && ds(root(f));
        case {6, 7}
          ds(id) = ds(root(f)) && ds(root(s));
        case 4
          ds(id) = true;
        case 20
          ds(id) = is_ds (plan.parameters{id}.initial) && isequal (runtime.states{id}.shape, [1 1]);
        case 1
          signal = model.inputs{blocks(id).value};
          ds(id) = isa (signal.values, 'double') && isreal (signal.values) && ! issparse (signal.values) ...
                   && columns (signal.values) == 1 && isequal (signal.shape, [1 1]);
      endswitch
    endfor
    for id = find (kind == 5), ds(id) = ds(root(id)); endfor
    if (strcmp (mode, 'packed') && strcmp (solver, 'rk4') && ! all (ds(root(routes))))
      mode = 'generic';
    else
      break;
    endif
  endfor

  % Ops kept at every evaluation (they can fail or call user code) and
  % the inputs of each op.
  kept = false (1, nslots);
  deps = cell (1, nslots);
  for k = 1:nslots
    id = slots(k); op = ops(k);
    kept(k) = any (op == [8 9 10 11 13 14 21]) || (any (op == [1 5 6 7]) && ! ds(id));
    switch (op)
      case {5, 12, 14, 21}, deps{k} = program.first(k);
      case {6, 7}, deps{k} = [program.first(k) program.second(k)];
      case {8, 9, 10, 11, 13}, deps{k} = program.inputs{k};
      otherwise, deps{k} = [];
    endswitch
  endfor

  m = struct ();
  m.count = count; m.slots = slots; m.ops = ops; m.first = program.first; m.second = program.second;
  m.inputs = program.inputs; m.deps = deps; m.kind = kind; m.root = root; m.slot_of = slot_of;
  m.jof = jof; m.ds = ds; m.kept = kept;
  m.ints = ints; m.nint = numel (ints); m.mode = mode; m.ode45 = strcmp (solver, 'ode45');
  m.routes = routes;
  m.delays = delays; m.dsrc = dsrc; m.shapes = shapes;
  m.steps = plan.boundary_blocks;
  m.has_inputs = ! isempty (model.inputs);
  m.reuse = isempty (model.inputs) && isempty (delays) && ! any (ismember (ops, [1 11 13 20]));
  logged = find (kind == 1 | kind == 4);
  m.lcols = logged(ds(logged)); m.ccols = logged(! ds(logged));
  m.lcol = zeros (1, count); m.lcol(m.lcols) = 1:numel (m.lcols);
  m.ccol = zeros (1, count); m.ccol(m.ccols) = 1:numel (m.ccols);
  m.const_ids = find (kind == 2); m.time_ids = find (kind == 3); m.alias_ids = find (kind == 5);
  m.live_all = true (1, nslots);
  m.live_r = live_set (m, m.routes);
  m.live_d = live_set (m, dsrc);
  m.live_rd = live_set (m, [m.routes dsrc]);

  % Values the generated function reads once (W): block values, delay
  % parameters, control blocks, Function names, input tables, tolerances.
  ids = 1:count;
  slot_op = zeros (1, count); slot_op(slots) = ops;
  m.hoist.P = ids(kind == 2 | ismember (slot_op, [4 5 8 9 10 13 14 21]));
  m.hoist.R = delays;
  m.hoist.B = ids(ismember (slot_op, [8 9 10]));
  m.hoist.N = ids(ismember (slot_op, [11 13]));
  m.hoist.I = ids(slot_op == 1);
  W = struct ();
  W.P = cell (1, count); W.R = W.P; W.B = W.P; W.N = W.P; W.I = W.P;
  for id = m.hoist.P, W.P{id} = blocks(id).value; endfor
  for id = m.hoist.R, W.R{id} = plan.parameters{id}; endfor
  for id = m.hoist.B, W.B{id} = blocks(id); endfor
  for id = m.hoist.N, W.N{id} = blocks(id).name; endfor
  for id = m.hoist.I, W.I{id} = model.inputs{blocks(id).value}; endfor
  W.inputs = model.inputs;
  W.reltol = runtime.options.reltol; W.abstol = runtime.options.abstol;
  W.maxstep = runtime.options.maxstep;
  m.W = W;
endfunction

function yes = is_ds (value)
  yes = isa (value, 'double') && ! isobject (value) && isreal (value) && ! issparse (value) ...
        && numel (value) == 1;
endfunction

function live = live_set (m, needed)
  % Ops one evaluation must run: the kept ops, the ops computing NEEDED
  % blocks, and every op they read, transitively.  Dropped ops are pure
  % and cannot fail (static doubles, Steps, delay outputs, typed inputs).
  live = m.kept;
  stack = find (live);
  for id = reshape (needed, 1, [])
    r = m.root(id);
    if (m.kind(r) == 4 && ! live(m.slot_of(r)))
      live(m.slot_of(r)) = true; stack(end+1) = m.slot_of(r);
    endif
  endfor
  while (! isempty (stack))
    k = stack(end); stack(end) = [];
    for id = reshape (m.deps{k}, 1, [])
      r = m.root(id);
      if (m.kind(r) == 4 && ! live(m.slot_of(r)))
        live(m.slot_of(r)) = true; stack(end+1) = m.slot_of(r);
      endif
    endfor
  endwhile
endfunction

%% Emitter

function [reason, name, texts, names] = generate (m)
  % The text of the generated function (and of the Dormand-Prince norm it
  % calls), named after a digest of the text.
  reason = ''; name = ''; texts = {}; names = {};
  dp = [];
  if (m.ode45 && m.nint > 0)
    [dp, reason] = dormand_prince_parts ();
    if (! isempty (reason)), return; endif
  endif
  c = {};
  c = put (c, 1, 'TD = H.TD; DO = H.DO; CO = H.CO; CHK = H.CHK;');
  for id = m.hoist.P, c = put (c, 1, sprintf ('P%d = W.P{%d};', id, id)); endfor
  for id = m.hoist.R, c = put (c, 1, sprintf ('R%d = W.R{%d};', id, id)); endfor
  for id = m.hoist.B, c = put (c, 1, sprintf ('B%d = W.B{%d};', id, id)); endfor
  for id = m.hoist.N, c = put (c, 1, sprintf ('N%d = W.N{%d};', id, id)); endfor
  for id = m.hoist.I, c = put (c, 1, sprintf ('I%d = W.I{%d};', id, id)); endfor
  if (m.has_inputs), c = put (c, 1, 'G_ins = W.inputs;'); endif
  if (! isempty (m.delays))
    % delay_boundaries' shortest delay, with its own min chain.
    c = put (c, 1, 'G_sh = Inf;');
    for d = m.delays, c = put (c, 1, sprintf ('G_sh = min (G_sh, R%d.delay);', d)); endfor
  endif
  if (! isempty (dp))
    c = put (c, 1, 'reltol = W.reltol;');
    c = put (c, 1, 'abstol = W.abstol;');
    c = put (c, 1, 'G_mx = W.maxstep;');
    for k = 1:numel (dp.constants), c = put (c, 1, dp.constants{k}); endfor
  endif
  for j = 1:m.nint, c = put (c, 1, sprintf ('S%d = X0{%d};', j, j)); endfor
  for k = 1:numel (m.delays), c = put (c, 1, sprintf ('D%d = D0{%d};', m.delays(k), k)); endfor
  c = put (c, 1, sprintf ('current = cell (1, %d);', m.count));
  c = put (c, 1, 'G_N = numel (t);');
  c = put (c, 1, sprintf ('L = zeros (G_N, %d);', numel (m.lcols)));
  c = put (c, 1, sprintf ('C = cell (G_N, %d);', numel (m.ccols)));
  c = put (c, 1, 'for G_s = 2:G_N');
  c = put (c, 2, 'G_b0 = t(G_s - 1);');
  c = put (c, 2, 'G_b1 = t(G_s);');
  if (m.nint > 0 || ! isempty (m.delays))
    % ob_runtime_integrate returns at once without integrators and delays.
    c = integration (c, 2, m, dp);
  endif
  % advance: the output evaluation at the output time, then the delays'
  % right-limit records.
  site = make_site ('G_b1', 'false', state_names ('S', m.nint), m.live_all, false (1, m.count));
  c = emit_site (c, 2, m, site);
  for id = m.lcols
    c = put (c, 2, sprintf ('L(G_s, %d) = %s;', m.lcol(id), expr (m, site, id)));
  endfor
  for id = m.ccols
    c = put (c, 2, sprintf ('C{G_s, %d} = %s;', m.ccol(id), expr (m, site, id)));
  endfor
  if (m.reuse && m.nint > 0 && ! m.ode45)
    % ob_run's fresh output evaluation, the next step's first stage.
    for j = 1:m.nint
      c = put (c, 2, sprintf ('F%d = %s;', j, expr (m, site, m.routes(j))));
    endfor
  endif
  c = records (c, 2, m, site, 'G_b1', 'right');
  c = put (c, 1, 'endfor');
  c = put (c, 1, ['X = {' strjoin(state_names ('S', m.nint), ', ') '};']);
  c = put (c, 1, ['D = {' strjoin(arrayfun (@(d) sprintf ('D%d', d), m.delays, 'UniformOutput', false), ', ') '};']);
  head = 'function [L, C, X, D, G_steps] = @@NAME@@ (t, W, X0, D0, G_steps, H)';
  template = strjoin ([{head} c {'endfunction'}], "\n");
  if (! isempty (dp))
    norm_template = dp.norm;
    norm_name = ['ob_octave_n_' digest24(norm_template)];
    norm_text = strrep (norm_template, '@@NORM@@', norm_name);
    template = strrep (template, '@@NORM@@', norm_name);
    texts{end+1} = norm_text; names{end+1} = norm_name;
  endif
  name = ['ob_octave_' digest24(template)];
  texts{end+1} = strrep (template, '@@NAME@@', name);
  names{end+1} = name;
endfunction

function text = digest24 (template)
  text = hash ('sha1', template);
  text = text(1:24);
endfunction

function c = integration (c, d, m, dp)
  % advance's lite step from G_b0 to G_b1 (ob_runtime_integrate).
  % Boundaries: the interval, Step times strictly inside (enabled_boundaries),
  % input knots, unique, and delay_boundaries.
  c = put (c, d, 'G_b = [G_b0 G_b1];');
  for id = m.steps
    c = put (c, d, sprintf ('G_ev = P%d(1);', id));
    c = put (c, d, 'if (G_ev > G_b0 && G_ev < G_b1), G_b(end + 1) = G_ev; endif');
  endfor
  if (m.has_inputs)
    c = put (c, d, 'G_kn = cell (1, numel (G_ins));');
    c = put (c, d, 'for G_pt = 1:numel (G_ins)');
    c = put (c, d+1, 'G_tt = G_ins{G_pt}.t;');
    c = put (c, d+1, 'G_lo = lookup (G_tt, G_b0) + 1;');
    c = put (c, d+1, 'G_hi = lookup (G_tt, G_b1);');
    c = put (c, d+1, 'while (G_hi >= G_lo && G_tt(G_hi) == G_b1), G_hi -= 1; endwhile');
    c = put (c, d+1, 'G_kn{G_pt} = G_tt(G_lo:G_hi)'';');
    c = put (c, d, 'endfor');
    c = put (c, d, 'G_b = [G_b G_kn{:}];');
  endif
  if (! isempty (m.steps) || m.has_inputs)
    c = put (c, d, 'if (numel (G_b) != 2 || ! (G_b(1) < G_b(2))), G_b = unique (G_b); endif');
  endif
  if (! isempty (m.delays))
    c = put (c, d, 'G_bg = G_b(1); G_fn = G_b(end);');
    c = put (c, d, 'G_add = false;');
    for id = m.delays
      c = put (c, d, sprintf ('G_j = TD (''jumps'', R%d, D%d, G_bg, G_fn, G_b);', id, id));
      c = put (c, d, 'G_add = G_add || ! isempty (G_j);');
      c = put (c, d, 'G_b = [G_b G_j];');
    endfor
    c = put (c, d, 'if (G_add), G_b = unique (G_b); endif');
    c = put (c, d, 'G_ref = G_b(1);');
    c = put (c, d, 'for G_k = 2:numel (G_b)');
    c = put (c, d+1, 'G_gap = G_b(G_k) - G_b(G_k-1);');
    c = put (c, d+1, 'G_pc = ceil (G_gap / G_sh * (1 - 4*eps));');
    c = put (c, d+1, 'if (G_pc > 1)');
    c = put (c, d+2, 'if (G_pc > 1e6)');
    c = put (c, d+3, 'error (''ob_run: Transport Delay of %.17g needs more than 1e6 segments per output interval'', G_sh);');
    c = put (c, d+2, 'endif');
    c = put (c, d+2, 'G_ref = [G_ref G_b(G_k-1) + (1:G_pc-1) * (G_gap / G_pc)];');
    c = put (c, d+1, 'endif');
    c = put (c, d+1, 'G_ref(end+1) = G_b(G_k);');
    c = put (c, d, 'endfor');
    c = put (c, d, 'G_b = G_ref;');
  endif
  c = put (c, d, 'for G_seg = 1:numel (G_b) - 1');
  c = put (c, d+1, 'G_beg = G_b(G_seg);');
  c = put (c, d+1, 'G_fin = G_b(G_seg + 1);');
  S = state_names ('S', m.nint);
  none = false (1, m.count);
  if (m.nint == 0)
    % Only the delay histories advance.
    if (! isempty (m.delays))
      c = put (c, d+1, 'if (G_seg > 1)');
      site = make_site ('G_beg', 'false', S, m.live_d, none);
      c = emit_site (c, d+2, m, site);
      c = records (c, d+2, m, site, 'G_beg', 'right');
      c = put (c, d+1, 'endif');
    endif
  elseif (! m.ode45)
    c = rk4_segment (c, d+1, m);
  else
    c = ode45_segment (c, d+1, m, dp);
  endif
  if (! isempty (m.delays))
    % The left-limit record at the segment end.  packed_rk4 reuses its
    % endpoint's delay outputs; outputs are pure functions of the same
    % history, time and side, so the flat branch's recomputed values equal
    % them, and only the ode45 and delay-only paths evaluate them again.
    shared = none;
    if (m.nint > 0 && ! m.ode45), shared = shared_delays (m, m.live_r); endif
    site = make_site ('G_fin', 'true', S, m.live_d, shared);
    c = emit_site (c, d+1, m, site);
    c = records (c, d+1, m, site, 'G_fin', 'left');
  endif
  c = put (c, d, 'endfor');
endfunction

function c = rk4_segment (c, d, m)
  % packed_rk4 (scalar double states) or the flat branch (other states),
  % with the stage-1 evaluation from the segment start, the right-limit
  % record evaluation (interior boundary with delays) or ob_run's fresh
  % output evaluation (first segment, reuse allowed).
  packed = strcmp (m.mode, 'packed');
  S = state_names ('S', m.nint); Z = state_names ('Z', m.nint);
  none = false (1, m.count);
  c = put (c, d, 'G_h = G_fin - G_beg;');
  k1 = make_site ('G_beg', 'false', S, m.live_r, none);
  if (! isempty (m.delays))
    c = put (c, d, 'if (G_seg > 1)');
    site = make_site ('G_beg', 'false', S, m.live_rd, none);
    c = emit_site (c, d+1, m, site);
    c = records (c, d+1, m, site, 'G_beg', 'right');
    c = capture (c, d+1, m, site, 'Ka');
    c = put (c, d, 'else');
    c = emit_site (c, d+1, m, k1);
    c = capture (c, d+1, m, k1, 'Ka');
    c = put (c, d, 'endif');
  elseif (m.reuse)
    c = put (c, d, 'if (G_seg == 1 && G_s > 2)');
    for j = 1:m.nint, c = put (c, d+1, sprintf ('Ka%d = F%d;', j, j)); endfor
    c = put (c, d, 'else');
    c = emit_site (c, d+1, m, k1);
    c = capture (c, d+1, m, k1, 'Ka');
    c = put (c, d, 'endif');
  else
    c = emit_site (c, d, m, k1);
    c = capture (c, d, m, k1, 'Ka');
  endif
  c = check (c, d, m, 'Ka', S, packed);
  for j = 1:m.nint, c = put (c, d, sprintf ('Z%d = S%d + G_h / 2 * Ka%d;', j, j, j)); endfor
  c = put (c, d, 'G_tm = G_beg + G_h / 2;');
  k2 = make_site ('G_tm', 'false', Z, m.live_r, none);
  c = emit_site (c, d, m, k2);
  c = capture (c, d, m, k2, 'Kb');
  c = check (c, d, m, 'Kb', Z, packed);
  for j = 1:m.nint, c = put (c, d, sprintf ('Z%d = S%d + G_h / 2 * Kb%d;', j, j, j)); endfor
  % k3 reuses k2's delay outputs (packed_rk4's shared argument; the same
  % pure values in the flat branch).
  k3 = make_site ('G_tm', 'false', Z, m.live_r, shared_delays (m, m.live_r));
  c = emit_site (c, d, m, k3);
  c = capture (c, d, m, k3, 'Kc');
  c = check (c, d, m, 'Kc', Z, packed);
  for j = 1:m.nint, c = put (c, d, sprintf ('Z%d = S%d + G_h * Kc%d;', j, j, j)); endfor
  k4 = make_site ('G_fin', 'true', Z, m.live_r, none);
  c = emit_site (c, d, m, k4);
  c = capture (c, d, m, k4, 'Kd');
  c = check (c, d, m, 'Kd', Z, packed);
  for j = 1:m.nint
    if (packed)
      c = put (c, d, sprintf ('S%d = S%d + G_h / 6 * (Ka%d + 2*Kb%d + 2*Kc%d + Kd%d);', j, j, j, j, j, j));
    else
      c = put (c, d, sprintf ('S%d += G_h / 6 * (Ka%d + 2*Kb%d + 2*Kc%d + Kd%d);', j, j, j, j, j));
    endif
  endfor
  c = put (c, d, 'G_steps += 1;');
endfunction

function c = ode45_segment (c, d, m, dp)
  % adaptive_segment with ob_dormand_prince's own body, its right-hand side
  % calls replaced by adaptive_rhs inline, then the interior right-limit
  % records of the accepted points.
  S = state_names ('S', m.nint); Y = state_names ('Y', m.nint);
  none = false (1, m.count);
  if (! isempty (m.delays))
    c = put (c, d, 'if (G_seg > 1)');
    site = make_site ('G_beg', 'false', S, m.live_d, none);
    c = emit_site (c, d+1, m, site);
    c = records (c, d+1, m, site, 'G_beg', 'right');
    c = put (c, d, 'endif');
  endif
  c = put (c, d, 't0 = G_beg;');
  c = put (c, d, 'tf = G_fin;');
  c = put (c, d, ['x0 = [' strjoin(S, '; ') '];']);
  c = put (c, d, 'maxstep = min (G_mx, G_fin - G_beg);');
  c = put (c, d, 'monitor = [];');
  pad = repmat (' ', 1, 2 * d);
  for k = 1:numel (dp.body)
    call = dp.calls{k};
    if (isempty (call))
      c{end+1} = [pad dp.body{k}];
      continue;
    endif
    e = d + call.depth;
    c = put (c, e, ['G_rt = ' call.time ';']);
    c = put (c, e, ['G_rx = ' call.state ';']);
    c = put (c, e, 'G_lt = G_rt >= G_fin;');
    c = put (c, e, 'if (G_lt), G_rt = G_fin; endif');
    for j = 1:m.nint, c = put (c, e, sprintf ('Y%d = G_rx(%d);', j, j)); endfor
    site = make_site ('G_rt', 'G_lt', Y, m.live_r, none);
    c = emit_site (c, e, m, site);
    c = capture (c, e, m, site, 'Ka');
    c = rhs_value (c, e, m, 'Ka', Y);
    c = put (c, e, [call.lhs ' = G_rf;']);
  endfor
  c = put (c, d, 'G_tol = 8 * eps (1) * max ([realmin() abs(G_beg) abs(G_fin)]);');
  c = put (c, d, ['if (numel (times) < 2 || ! isfinite (times(end)) || times(end) <= G_beg ' ...
                  '|| abs (times(end) - G_fin) > G_tol || any (! isfinite (solution(end, :))))']);
  c = put (c, d+1, 'error (''ob_run: %s failed to reach time %.17g with finite states'', ''ode45'', G_fin);');
  c = put (c, d, 'endif');
  for j = 1:m.nint, c = put (c, d, sprintf ('S%d = solution(end, %d);', j, j)); endfor
  c = put (c, d, 'G_steps += numel (times) - 1;');
  if (! isempty (m.delays))
    c = put (c, d, 'for G_p = 2:numel (times)-1');
    c = put (c, d+1, 'G_tp = times(G_p);');
    for j = 1:m.nint, c = put (c, d+1, sprintf ('Y%d = solution(G_p, %d);', j, j)); endfor
    site = make_site ('G_tp', 'false', Y, m.live_d, none);
    c = emit_site (c, d+1, m, site);
    c = records (c, d+1, m, site, 'G_tp', 'right');
    c = put (c, d, 'endfor');
  endif
endfunction

function c = capture (c, d, m, site, prefix)
  % The derivatives (routes) of one evaluation, copied before any stage
  % state changes.
  for j = 1:m.nint
    c = put (c, d, sprintf ('%s%d = %s;', prefix, j, expr (m, site, m.routes(j))));
  endfor
endfunction

function c = check (c, d, m, prefix, held, packed)
  % RK4 stage derivatives, checked as the interpreter checks them.  Every
  % path (packed_rk4's fast test, flat_derivatives' row test, derivatives)
  % ends in flat_derivatives' per-integrator test when its fast test fails,
  % which raises its error for the first failing Integrator, and passes
  % whenever the fast test passes.  Packed mode only runs when every
  % derivative is statically a double scalar, which fails that test only
  % when it is not finite; the generic mode emits the test itself.  No
  % other branch is possible, so the stage arithmetic that follows is the
  % interpreter's whichever branch it took.
  for j = 1:m.nint
    k = sprintf ('%s%d', prefix, j);
    if (packed)
      test = ['isfinite (' k ')'];
    else
      test = full_test (k, held{j});
    endif
    c = put (c, d, ['if (! (' test '))']);
    c = put (c, d+1, derivative_error (m.ints(j)));
    c = put (c, d, 'endif');
  endfor
endfunction

function c = rhs_value (c, d, m, prefix, held)
  % adaptive_rhs's value (G_rf) from the captured derivatives:
  % flat_derivatives' row when its fast test passes, otherwise its
  % per-integrator test (raising its error for the first failing
  % Integrator) and pack_states, which concatenates double scalars as they
  % are and converts anything else with double (s(:)).  States always come
  % from the solver's double vectors, so statically double scalar
  % derivatives only need isfinite.
  K = state_names (prefix, m.nint);
  typed = m.ds(m.root(m.routes));
  fast = cell (1, m.nint);
  for j = 1:m.nint
    if (typed(j))
      fast{j} = ['isfinite (' K{j} ')'];
    else
      fast{j} = ['isa (' K{j} ', ''double'') && ! isobject (' K{j} ') && numel (' K{j} ') == 1 && ! issparse (' ...
                 K{j} ') && isreal (' K{j} ') && isfinite (' K{j} ')'];
    endif
  endfor
  if (all (typed))
    for j = 1:m.nint
      c = put (c, d, ['if (! (' fast{j} '))']);
      c = put (c, d+1, derivative_error (m.ints(j)));
      c = put (c, d, 'endif');
    endfor
    c = put (c, d, ['G_rf = [' strjoin(K, '; ') '];']);
    return;
  endif
  c = put (c, d, ['if (' strjoin(cellfun (@(x) ['(' x ')'], fast, 'UniformOutput', false), ' && ') ')']);
  c = put (c, d+1, ['G_rf = [' strjoin(K, '; ') '];']);
  c = put (c, d, 'else');
  for j = 1:m.nint
    c = put (c, d+1, ['if (! (' full_test(K{j}, held{j}) '))']);
    c = put (c, d+2, derivative_error (m.ints(j)));
    c = put (c, d+1, 'endif');
  endfor
  doubles = strjoin (cellfun (@(x) ['strcmp (class (' x '), ''double'') && numel (' x ') == 1'], K, ...
                              'UniformOutput', false), ' && ');
  c = put (c, d+1, ['if (' doubles ')']);
  c = put (c, d+2, ['G_rf = [' strjoin(K, ', ') '].'';']);
  c = put (c, d+1, 'else');
  c = put (c, d+2, ['G_rf = vertcat (' strjoin(cellfun (@(x) ['double (' x '(:))'], K, 'UniformOutput', false), ', ') ');']);
  c = put (c, d+1, 'endif');
  c = put (c, d, 'endif');
endfunction

function test = full_test (k, held)
  % flat_derivatives' (and derivatives') per-integrator condition.
  test = ['isnumeric (' k ') && isreal (' k ') && size_equal (' k ', ' held ') && ! any (! isfinite (' k '(:)))'];
endfunction

function line = derivative_error (id)
  % flat_derivatives' error, with its arguments (the id as text).
  line = sprintf (['error (''ob_run: Integrator block %%s derivative must be finite, real, ' ...
                   'and match its state shape'', ''%d'');'], id);
endfunction

function shared = shared_delays (m, live)
  % Delay blocks whose outputs the previous evaluation (with LIVE ops) left
  % in their O variables.
  shared = false (1, m.count);
  for id = m.delays
    shared(id) = live(m.slot_of(id));
  endfor
endfunction

function c = records (c, d, m, site, time, side)
  % record_delays: every delay in plan order, from the evaluation's values.
  for k = 1:numel (m.delays)
    id = m.delays(k);
    c = put (c, d, sprintf ('D%d = TD (''record'', R%d, D%d, %s, %s, ''%s'', %d);', ...
                            id, id, id, time, expr (m, site, m.dsrc(k)), side, id));
  endfor
endfunction

function site = make_site (T, LL, held, live, shared)
  % One program evaluation: time and left-limit expressions, the held
  % states' variables, the ops to run and the delays whose outputs are
  % already in their O variables.
  site.T = T; site.LL = LL; site.held = held; site.live = live; site.shared = shared;
endfunction

function names = state_names (prefix, n)
  names = arrayfun (@(j) sprintf ('%s%d', prefix, j), 1:n, 'UniformOutput', false);
endfunction

function text = expr (m, site, id)
  % The expression holding block ID's value in this evaluation.
  r = m.root(id);
  switch (m.kind(r))
    case 1
      text = site.held{m.jof(r)};
    case 2
      text = sprintf ('P%d', r);
    case 3
      text = site.T;
    otherwise
      text = sprintf ('O%d', r);
  endswitch
endfunction

function c = emit_site (c, d, m, site)
  % ob_program_eval's ops, in program order, for the live ops.
  for k = find (site.live)
    id = m.slots(k); op = m.ops(k);
    if (op == 12 || (op == 20 && site.shared(id))), continue; endif
    c = emit_op (c, d, m, site, k, id, op);
  endfor
endfunction

function c = emit_op (c, d, m, site, k, id, op)
  O = sprintf ('O%d', id);
  P = sprintf ('P%d', id);
  args = strjoin (arrayfun (@(b) expr (m, site, b), reshape (m.inputs{k}, 1, []), 'UniformOutput', false), ', ');
  switch (op)
    case 1
      c = emit_input (c, d, site, id);
    case 4
      % Step
      if (strcmp (site.LL, 'false'))
        test = [site.T ' < ' P '(1)'];
      elseif (strcmp (site.LL, 'true'))
        test = [site.T ' < ' P '(1) || ' site.T ' == ' P '(1)'];
      else
        test = [site.T ' < ' P '(1) || (' site.LL ' && ' site.T ' == ' P '(1))'];
      endif
      c = put (c, d, ['if (' test ')']);
      c = put (c, d+1, [O ' = ' P '(2);']);
      c = put (c, d, 'else');
      c = put (c, d+1, [O ' = ' P '(3);']);
      c = put (c, d, 'endif');
    case 5
      % Gain
      c = put (c, d, [O ' = ' P ' * ' expr(m, site, m.first(k)) ';']);
    case 6
      % Sum
      c = put (c, d, [O ' = ' expr(m, site, m.first(k)) ' + ' expr(m, site, m.second(k)) ';']);
    case 7
      % Product
      c = put (c, d, [O ' = ' expr(m, site, m.first(k)) ' * ' expr(m, site, m.second(k)) ';']);
    case {8, 9, 10}
      c = emit_control (c, d, id, op, args);
    case 11
      % Function
      c = put (c, d, sprintf ('current{%d} = feval (N%d, %s);', id, id, args));
      c = put (c, d, sprintf ('%s = current{%d};', O, id));
    case 13
      % Multiple Function
      c = put (c, d, ['returned = cell (1, ' P ');']);
      c = put (c, d, sprintf ('[returned{:}] = feval (N%d, %s);', id, args));
      c = put (c, d, sprintf ('current{%d} = returned;', id));
      c = put (c, d, [O ' = returned;']);
    case 14
      % Function Output
      f = m.first(k);
      c = put (c, d, sprintf ('current{%d} = %s;', f, expr (m, site, f)));
      c = put (c, d, sprintf ('current{%d} = current{%d}{%s};', id, f, P));
      c = put (c, d, sprintf ('%s = current{%d};', O, id));
    case 20
      % Transport Delay
      c = put (c, d, sprintf ('%s = DO (R%d, D%d, %s, %s);', O, id, id, site.T, site.LL));
    case 21
      % Checked Inport: a copy and ob_check_port_shape.
      c = put (c, d, ['CHK (' P '(1), ' P '(2:3), size (' expr(m, site, m.first(k)) '));']);
  endswitch
endfunction

function c = emit_control (c, d, id, op, args)
  % ob_program_eval's Saturation, Dead Zone and Switch: its scalar test and
  % inline bodies, otherwise ob_control_output (no frozen modes here).
  O = sprintf ('O%d', id);
  c = put (c, d, ['G_in = {' args '};']);
  c = put (c, d, 'G_sc = all (cellfun (''isclass'', G_in, ''double'')) && all (cellfun (''prodofsize'', G_in) == 1);');
  c = put (c, d, 'if (G_sc)');
  c = put (c, d+1, 'G_pk = [G_in{:}];');
  c = put (c, d+1, 'G_sc = isreal (G_pk) && ! issparse (G_pk) && all (isfinite (G_pk));');
  c = put (c, d, 'endif');
  c = put (c, d, 'if (! G_sc)');
  c = put (c, d+1, sprintf ('%s = CO (B%d, G_in, %d, []);', O, id, id));
  c = put (c, d, 'else');
  c = put (c, d+1, sprintf ('G_v = double (P%d);', id));
  switch (op)
    case 8
      c = put (c, d+1, 'G_o = min (max (G_in{1}, G_v(1)), G_v(2));');
    case 9
      c = put (c, d+1, 'G_x = G_in{1};');
      c = put (c, d+1, 'G_o = zeros (size (G_x));');
      c = put (c, d+1, 'G_lo = G_x < G_v(1); G_hi = G_x > G_v(2);');
      c = put (c, d+1, 'G_o(G_lo) = G_x(G_lo) - G_v(1);');
      c = put (c, d+1, 'G_o(G_hi) = G_x(G_hi) - G_v(2);');
    otherwise
      c = put (c, d+1, 'G_sel = G_in{2} >= G_v;');
      c = put (c, d+1, 'if (isscalar (G_sel))');
      c = put (c, d+2, 'if (G_sel), G_o = G_in{1}; else G_o = G_in{3}; endif');
      c = put (c, d+1, 'else');
      c = put (c, d+2, 'G_o = ifelse (G_sel, G_in{1}, G_in{3});');
      c = put (c, d+1, 'endif');
  endswitch
  c = put (c, d+1, 'if (any (! isfinite (G_o(:))))');
  c = put (c, d+2, sprintf ('error (''ob_run: %%s block %%d produced nonfinite output'', B%d.type, %d);', id, id));
  c = put (c, d+1, 'endif');
  c = put (c, d+1, [O ' = G_o;']);
  c = put (c, d, 'endif');
endfunction

function c = emit_input (c, d, site, id)
  % ob_program_eval's External Input branch for a finite real double
  % scalar time (always the case here), with its expressions.
  O = sprintf ('O%d', id);
  T = site.T; LL = site.LL;
  c = put (c, d, sprintf ('G_sig = I%d;', id));
  c = put (c, d, 'G_knots = G_sig.t;');
  c = put (c, d, ['if (' T ' < G_knots(1))']);
  c = put (c, d+1, 'G_row = G_sig.values(1, :);');
  c = put (c, d, ['elseif (' T ' > G_knots(end))']);
  c = put (c, d+1, 'G_row = G_sig.values(end, :);');
  c = put (c, d, 'else');
  c = put (c, d+1, ['G_knot = lookup (G_knots, ' T ');']);
  c = put (c, d+1, 'G_zoh = strcmp (G_sig.method, ''zoh'');');
  c = put (c, d+1, ['if (G_knots(G_knot) == ' T ')']);
  c = put (c, d+2, ['if (' LL ' && (G_zoh || isa (' T ', ''double'')))']);
  c = put (c, d+3, ['while (G_knot > 1 && G_knots(G_knot-1) == ' T '), G_knot -= 1; endwhile']);
  c = put (c, d+3, 'if (G_zoh && G_knot > 1), G_knot -= 1; endif');
  c = put (c, d+2, 'endif');
  c = put (c, d+2, 'G_row = G_sig.values(G_knot, :);');
  c = put (c, d+1, 'elseif (G_zoh)');
  c = put (c, d+2, 'G_row = G_sig.values(G_knot, :);');
  c = put (c, d+1, 'else');
  c = put (c, d+2, ['G_alpha = (' T ' - G_knots(G_knot)) / (G_knots(G_knot + 1) - G_knots(G_knot));']);
  c = put (c, d+2, 'G_row = (1 - G_alpha) * G_sig.values(G_knot, :) + G_alpha * G_sig.values(G_knot + 1, :);');
  c = put (c, d+1, 'endif');
  c = put (c, d, 'endif');
  c = put (c, d, [O ' = reshape (G_row, G_sig.shape);']);
endfunction

function c = put (c, depth, text)
  c{end+1} = [repmat(' ', 1, 2 * depth) text];
endfunction

%% ob_dormand_prince's text

function [dp, reason] = dormand_prince_parts ()
  % ob_dormand_prince.m, read as text: the main body with its persistent
  % tables as plain assignments (DP.constants), every line 'LHS = fcn (A, B);'
  % marked for the inline right-hand side (DP.calls), abs_rel_norm renamed
  % to @@NORM@@, and abs_rel_norm itself (DP.norm).  An unexpected layout
  % or a name the generated code also uses leaves ode45 interpreted.
  dp = []; reason = '';
  bad = 'ob_dormand_prince.m has an unexpected layout';
  file = fullfile (fileparts (mfilename ('fullpath')), 'ob_dormand_prince.m');
  try
    text = strrep (fileread (file), "\r", '');
  catch
    reason = 'ob_dormand_prince.m cannot be read'; return;
  end_try_catch
  lines = strsplit (text, "\n");
  main = find (! cellfun ('isempty', regexp (lines, '^\s*function\s+\[times,\s*solution\]\s*=\s*ob_dormand_prince\s*\(', 'once')));
  norm = find (! cellfun ('isempty', regexp (lines, '^\s*function\s+retval\s*=\s*abs_rel_norm\s*\(', 'once')));
  ends = find (! cellfun ('isempty', regexp (lines, '^\s*endfunction\s*$', 'once')));
  if (numel (main) != 1 || numel (norm) != 1)
    reason = bad; return;
  endif
  main_end = ends(find (ends > main, 1));
  norm_end = ends(find (ends > norm, 1));
  if (isempty (main_end) || isempty (norm_end) || norm < main_end)
    reason = bad; return;
  endif
  constants = {}; body = {}; calls = {};
  k = main + 1;
  while (k < main_end)
    line = lines{k};
    trimmed = strtrim (line);
    if (isempty (trimmed) || any (trimmed(1) == '%#'))
      k += 1; continue;
    endif
    if (strncmp (trimmed, 'persistent ', 11))
      statement = trimmed(12:end);
      depth = sum (statement == '[') - sum (statement == ']');
      while (depth > 0 && k + 1 < main_end)
        k += 1;
        statement = [statement "\n" lines{k}];
        depth += sum (lines{k} == '[') - sum (lines{k} == ']');
      endwhile
      if (depth != 0), reason = bad; return; endif
      constants{end+1} = statement;
      k += 1; continue;
    endif
    if (! isempty (regexp (trimmed, '^return\b', 'once')))
      reason = bad; return;
    endif
    tokens = regexp (line, '^(\s*)(\S.*?)\s*=\s*fcn\s*\((.*)\)\s*;\s*$', 'tokens', 'once');
    if (! isempty (tokens))
      arguments = split_arguments (tokens{3});
      if (numel (arguments) != 2)
        reason = bad; return;
      endif
      body{end+1} = '';
      calls{end+1} = struct ('depth', floor (numel (tokens{1}) / 2), 'lhs', tokens{2}, ...
                             'time', strtrim (arguments{1}), 'state', strtrim (arguments{2}));
    else
      body{end+1} = regexprep (line, '(?<!\w)abs_rel_norm\s*\(', '@@NORM@@ (');
      calls{end+1} = [];
    endif
    k += 1;
  endwhile
  kept = body(cellfun ('isempty', calls));
  code = strjoin ([kept constants], "\n");
  if (numel (calls(! cellfun ('isempty', calls))) != 9 ...
      || ! isempty (regexp (code, '(?<![\w.])fcn(?!\w)', 'once')) ...
      || isempty (regexp (code, '^\s*times\s*=', 'once', 'lineanchors')) ...
      || isempty (regexp (code, '^\s*solution\s*=', 'once', 'lineanchors')))
    reason = bad; return;
  endif
  % Names of the generated code must not occur in the copied body.
  for k = find (! cellfun ('isempty', calls))
    code = [code "\n" calls{k}.lhs "\n" calls{k}.time "\n" calls{k}.state];
  endfor
  code = regexprep (code, '"[^"\n]*"', '""');
  names = unique (regexp (code, '[A-Za-z_]\w*', 'match'));
  reserved = ['^(G_\w*|[SZOFYQEDPRBNI]\d+|K[a-d]\d+|current|returned|TD|DO|CO|CHK|' ...
              'L|C|W|H|X|D|X0|D0|t)$'];
  if (any (! cellfun ('isempty', regexp (names, reserved, 'once'))))
    reason = 'ob_dormand_prince.m uses a name of the generated code'; return;
  endif
  norm_lines = lines(norm:norm_end);
  norm_lines{1} = regexprep (norm_lines{1}, '(?<!\w)abs_rel_norm(?!\w)', '@@NORM@@');
  dp = struct ('constants', {constants}, 'body', {body}, 'calls', {calls}, ...
               'norm', strjoin (norm_lines, "\n"));
endfunction

function parts = split_arguments (text)
  % Split at commas outside parentheses, brackets and braces.
  parts = {};
  depth = 0; start = 1;
  for k = 1:numel (text)
    ch = text(k);
    if (any (ch == '([{')), depth += 1;
    elseif (any (ch == ')]}')), depth -= 1;
    elseif (ch == ',' && depth == 0)
      parts{end+1} = text(start:k-1); start = k + 1;
    endif
  endfor
  parts{end+1} = text(start:end);
endfunction
