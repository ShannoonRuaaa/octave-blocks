function [runtime, values, first, fresh, info] = ob_octave_codegen (model, t, options)
  % ob_run with accelerate = 'octave' (1.1.0, opt-in): run the model's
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
  % (the function was defined in this call), generate_time, run_time,
  % reason (why the model was interpreted, or ''), inlined_functions and
  % inlined_delays (compiled block ids of the Function blocks evaluated
  % inline and of the Transport Delays whose histories are local arrays).
  %
  % Identity.  The generated loop performs the interpreter's operations
  % for this model (ob_runtime_engine advance's single-hit branch,
  % ob_runtime_integrate's packed_rk4 and flat RK4 branches, its
  % boundaries, delay records and adaptive segments with
  % ob_dormand_prince's own text, and ob_program_eval's block expressions)
  % with the same operands, in the same order and with the same operators,
  % so every value is bit-identical.  A Transport Delay with a learned
  % scalar shape whose input is statically a real double scalar keeps its
  % history in local arrays and runs ob_delay_output and
  % ob_transport_delay's record, jumps and shape_input as inline code with
  % their expressions (Inline Transport Delays below); other delays,
  % saturating controls with other than finite double scalar inputs and
  % Inport shape checks call the interpreter's own helpers (passed as
  % function handles, since the generated function cannot see this private
  % folder).  A Function whose file is one arithmetic assignment of its
  % inputs (ob_function_translate's subset without builtin calls) and whose
  % inputs are all statically real double scalars is evaluated inline as
  % the file's own expression text, which performs the same operations and
  % cannot fail on such inputs; every other Function block is called with
  % feval at every evaluation the interpreter makes, in the same order.
  % Derivatives are checked as flat_derivatives checks them, with its error
  % for the first failing Integrator, and adaptive right-hand sides pack
  % derivatives that are not double scalars as pack_states does.  RK4 keeps
  % scalar double states packed only when every derivative is statically a
  % double scalar; otherwise it uses the flat branch's per-integrator
  % arithmetic, which gives the same bits for double scalars and follows
  % the interpreter's cell arithmetic when a Function returns single or
  % integer values.  The generated loop therefore never gives an interval
  % back to the interpreter and never calls user code twice.
  %
  % Checks are merged only where nothing between a check and the merged
  % test can raise an error or call user code: packed derivatives are
  % tested with one isfinite of their sum (finite only when every term is)
  % per stage, or once per RK4 step when the later stages evaluate only
  % ops that cannot fail, and the per-integrator tests then raise the
  % error of the first failing Integrator in the interpreter's order.
  %
  % Inline Transport Delays.  The visible history t(lo:hi), u(lo:hi),
  % left(lo:hi) sits in column buffers (G_ht, G_hu, G_hl and the indices
  % G_ha, G_hz): pruning the front moves lo instead of deleting, the
  % buffer is compacted or grown when hi reaches its end, and times past
  % hi are Inf, so lookup over the whole buffer, which is sorted, gives
  % the interpreter's lookup and find (t <= horizon, 1, 'last') on the
  % visible samples as absolute indices.  Every index and neighbour test
  % is the interpreter's, shifted by lo - 1.  start is G_hs (Inf while the
  % history has none; entry_check requires a start once samples exist).
  % The histories are written back into their structs when the run ends.
  %
  % Subset (otherwise the run is interpreted from the start and the reason
  % is reported): a model with an evaluation program (no algebraic loop,
  % conditional subsystem, Conditional Output, Rate Transition or unknown
  % block) that ob_runtime_engine steps with its single-hit branch (no
  % Unit Delay, Discrete Integrator, resettable or Limited Integrator,
  % sample clock or zero crossings, and learned Transport Delay shapes);
  % solver rk4, or ode23/ode45 with double tolerances and maxstep; Integrator
  % states all real full double scalars, or at least one
  % non-scalar (adaptive arrays require matching delay history shapes);
  % Step values real full double triples; External Inputs
  % with double times; no Function named like a file in
  % this private folder; output times strictly increasing as doubles; a
  % model the fingerprint below can serialize.  See RUNTIME.md (Generated
  % Octave runs).
  %
  % Session cache: the compiled context before its first hit (ob_runtime_engine
  % 'init-static'), the analysis and the generated text are remembered for
  % the 64 most recently used fingerprints of model, options, t(1), the
  % package's install folder, the time stamps and sizes of the interpreter
  % sources the generated code mirrors (source_stamps), the Octave version
  % and every Function name's resolution, file text and ob_function_source
  % answer (inlining depends on it).  The function is
  % defined without a file (eval of its text; the name is ob_octave_ plus a
  % digest of the text), so nothing depends on the load path or file times.
  % clear all, or clear of the function, is safe: it is defined again when
  % needed.
  persistent memo recent active
  if (isempty (memo)), memo = containers.Map (); recent = {}; active = 0; endif
  info = struct ('mode', 'octave', 'function', '', 'reused', false, 'defined', false, ...
                 'generate_time', 0, 'run_time', 0, 'reason', '', ...
                 'inlined_functions', zeros (1, 0), 'inlined_delays', zeros (1, 0));
  clock = tic ();
  % A value the fingerprint cannot serialize (a classdef object, say) leaves
  % the run to the interpreter, without the cache, so the caller sees the
  % interpreter's own result or error.
  % Acceleration selects this driver only. Nested contexts are interpreted.
  options.accelerate = false;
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
  info.inlined_functions = meta.fn_ids;
  info.inlined_delays = reshape (meta.delays(meta.dinline), 1, []);
  info.generate_time = toc (clock);
  clock = tic ();
  helpers = struct ('TD', @ob_transport_delay, 'DO', @ob_delay_output, ...
                    'CO', @ob_control_output, 'CHK', @ob_check_port_shape, ...
                    'input', @ob_input_value, 'knots', @ob_repeat_knots);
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
  % used longest ago, and its generated functions (the loop, the adaptive
  % norm, the delay slope) unless another entry uses the same name (the
  % same text) or a generated run is in progress (ACTIVE > 0; it may be
  % one of them).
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
    detail = '';
    if (exist (names{k}) == 103), continue; endif
    try
      eval (texts{k});
    catch err
      detail = err.message;
    end_try_catch
    if (exist (names{k}) != 103)
      file = [tempname() '.m'];
      try
        fid = fopen (file, 'w');
        fprintf (fid, '1;\n%s\n', texts{k});
        fclose (fid);
        source (file);
      catch err
        detail = err.message;
      end_try_catch
      if (exist (file, 'file')), unlink (file); endif
    endif
    if (exist (names{k}) != 103)
      reason = sprintf ('the generated function %s could not be defined: %s', names{k}, detail);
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
    % The file inline_candidate reads and its text, and whether it may be
    % inlined (ob_function_source's reason: a @double method of the name
    % elsewhere on the path, say).  function_file above resolves the name
    % from this file, where a subfunction of the same name wins;
    % ob_function_source has no subfunctions and resolves it as feval does.
    [source, why] = ob_function_source (names{k});
    source_digest = '';
    if (! isempty (source))
      try
        source_digest = hash ('sha1', [source char(10) fileread(source)]);
      catch
        source_digest = 'unreadable';
      end_try_catch
    endif
    resolution{k} = {exist(names{k}), file, digest, source, source_digest, why};
  endfor
  data = {'ob-octave-v3', OCTAVE_VERSION(), mfilename('fullpath'), source_stamps(), ...
          model, options, t1, names, resolution};
  [text, ok] = encode (data);
  if (ok)
    key = hash ('sha1', text);
  else
    key = ['save:' ob_binary_digest(data)];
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
           fullfile(folder, 'ob_delay_output.m'), fullfile(folder, 'ob_transport_delay.m'), ...
           fullfile(folder, 'ob_function_source.m'), fullfile(folder, 'ob_function_translate.m'), ...
           fullfile(folder, 'ob_repeat_knots.m'), fullfile(fileparts (folder), 'ob_input_value.m'), ...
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
    elseif (meta.dinline(k) && ! history_ok (runtime.states{meta.delays(k)}))
      reason = sprintf ('the history of Transport Delay block %d does not have the layout the generated code reads', ...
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

function ok = history_ok (h)
  % A scalar history as ob_transport_delay builds it, which the inline
  % code holds in its buffers: finite nondecreasing double times, a
  % double column of values and a logical column of sides, one per time,
  % and a finite double start once there are samples (none before).
  ok = isstruct (h) && isscalar (h) && all (isfield (h, {'t', 'u', 'left', 'start'}));
  if (! ok), return; endif
  t = h.t; n = numel (t);
  ok = isa (t, 'double') && isreal (t) && ! issparse (t) && isequal (size (t), [n 1]) ...
       && all (isfinite (t)) && all (diff (t) >= 0) ...
       && isa (h.u, 'double') && isreal (h.u) && ! issparse (h.u) && isequal (size (h.u), [n 1]) ...
       && islogical (h.left) && ! issparse (h.left) && isequal (size (h.left), [n 1]) ...
       && ((n == 0 && isempty (h.start)) || (is_ds (h.start) && isfinite (h.start)));
endfunction

%% Analysis

function [reason, m] = analyze (runtime, options)
  % The subset check (on the context after its first hit) and everything
  % the emitter needs: block kinds, static types, liveness, hoisted values.
  reason = ''; m = [];
  model = runtime.model;
  plan = [];
  if (isfield (model, 'simulink_ode4') && model.simulink_ode4 ...
      && (! isempty (model.inputs) || any (ismember ({model.blocks.type}, {'Limited Integrator', 'Transport Delay', 'Step'}))))
    reason = 'Simulink ode4 stage or history semantics require interpreted execution';
    return;
  endif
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
  if (isfield (model, 'simulink_delay45') || isfield (model, 'simulink_level45'))
    reason = 'persistent adaptive step control requires interpreted execution';
    return;
  endif
  solver = options.solver;
  if (! any (strcmp (solver, {'rk4','ode23','ode45'})))
    reason = ['solver ' solver ' is not supported']; return;
  endif
  if (! strcmp (solver, 'rk4') && ! (isa (options.reltol, 'double') && isa (options.abstol, 'double') ...
                                     && isa (options.maxstep, 'double')))
    reason = [solver ' needs double reltol, abstol and maxstep']; return;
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
    if (! isstruct (signal) || ! isscalar (signal) ...
        || ! all (isfield (signal, {'t', 'values', 'method', 'shape'})) ...
        || ! isa (signal.t, 'double'))
      reason = sprintf ('external input %d has an invalid table or non-double times', p); return;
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
    if (! strcmp (solver, 'rk4') && strcmp (mode, 'generic') ...
        && ! isequal (size (params.initial), shapes{k}))
      reason = sprintf ('Transport Delay block %d requires initial output expansion with adaptive array states', id);
      return;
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

  % Function blocks whose file is one arithmetic expression of its inputs:
  % its Octave text (inputs written @K@), inlined below when every input is
  % statically a double scalar, and whether it then gives a real double
  % scalar (integer powers only).
  inline_text = repmat ({''}, 1, nslots); integer_powers = false (1, nslots);
  for k = find (ops == 11)
    [inline_text{k}, integer_powers(k)] = inline_candidate (blocks(slots(k)).name, ...
                                                            numel (program.inputs{k}));
  endfor

  % Static types: ds marks values that are always real full double scalars.
  % Held states count as such in packed mode.  RK4 stages add derivatives
  % to the states, so a derivative that is not statically a double scalar
  % (a Function's, say, which may return single) could change a state's
  % class: such models take the per-integrator (generic) RK4 code, whose
  % arithmetic is the flat branch's (bitwise the packed one's for double
  % scalars) and which types nothing held.  adaptive states always come from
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
        case 11
          % + - * / and integer powers of real double scalars.
          ds(id) = ! isempty (inline_text{k}) && integer_powers(k) ...
                   && all (ds(root(program.inputs{k})));
      endswitch
    endfor
    for id = find (kind == 5), ds(id) = ds(root(id)); endfor
    if (strcmp (mode, 'packed') && strcmp (solver, 'rk4') && ! all (ds(root(routes))))
      mode = 'generic';
    else
      break;
    endif
  endfor

  % Inlined Functions: real double scalar inputs, so the expression (+ - *
  % / and powers) can neither fail nor dispatch to a class method.
  for k = find (ops == 11)
    if (! all (ds(root(program.inputs{k})))), inline_text{k} = ''; endif
  endfor
  inlined = ! cellfun ('isempty', inline_text);

  % Ops kept at every evaluation (they can fail or call user code) and
  % the inputs of each op.
  kept = false (1, nslots);
  deps = cell (1, nslots);
  for k = 1:nslots
    id = slots(k); op = ops(k);
    kept(k) = any (op == [8 9 10 13 14 21]) || (op == 11 && ! inlined(k)) ...
              || (any (op == [1 5 6 7]) && ! ds(id));
    switch (op)
      case {5, 12, 14, 21}, deps{k} = program.first(k);
      case {6, 7}, deps{k} = [program.first(k) program.second(k)];
      case {8, 9, 10, 11, 13}, deps{k} = program.inputs{k};
      otherwise, deps{k} = [];
    endswitch
  endfor

  m = struct ();
  m.step_endpoint = isfield (model, 'step_endpoint') && model.step_endpoint;
  m.count = count; m.slots = slots; m.ops = ops; m.first = program.first; m.second = program.second;
  m.inputs = program.inputs; m.deps = deps; m.kind = kind; m.root = root; m.slot_of = slot_of;
  m.jof = jof; m.ds = ds; m.kept = kept;
  m.ints = ints; m.nint = numel (ints); m.mode = mode;
  % Column ranges match pack_states and unpack_states in ob_runtime_integrate.
  m.offsets = [0 cumsum(reshape (cellfun ('numel', states), 1, []))];
  m.adaptive = ! strcmp (solver, 'rk4'); m.solver = solver;
  m.routes = routes;
  m.delays = delays; m.dsrc = dsrc; m.shapes = shapes;
  m.inline_text = inline_text; m.fn_ids = reshape (slots(inlined), 1, []);
  % Inline delay histories: a scalar shape and an input that is always a
  % real double scalar, for which shape_input reduces to an isfinite test.
  m.dinline = false (1, numel (delays));
  for k = 1:numel (delays)
    m.dinline(k) = isequal (shapes{k}, [1 1]) && ds(root(dsrc(k)));
  endfor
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
  m.hoist.N = reshape (setdiff (ids(ismember (slot_op, [11 13])), m.fn_ids), 1, []);
  m.hoist.I = ids(slot_op == 1);
  W = struct ();
  W.P = cell (1, count); W.R = W.P; W.B = W.P; W.N = W.P; W.I = W.P;
  for id = m.hoist.P, W.P{id} = blocks(id).value; endfor
  for id = m.hoist.R, W.R{id} = plan.parameters{id}; endfor
  for id = m.hoist.B, W.B{id} = blocks(id); endfor
  for id = m.hoist.N, W.N{id} = blocks(id).name; endfor
  for id = m.hoist.I, W.I{id} = model.inputs{blocks(id).value}; endfor
  W.inputs = model.inputs;
  m.repeating = find (cellfun (@(s) isfield (s, 'repeat_step'), model.inputs));
  m.special = false (1, count);
  for id = m.hoist.I
    m.special(id) = isfield (W.I{id}, 'repeat_step') || isfield (W.I{id}, 'zero_after');
  endfor
  W.reltol = runtime.options.reltol; W.abstol = runtime.options.abstol;
  W.maxstep = runtime.options.maxstep;
  m.bounded = m.nint > 0 && ! m.adaptive && isfinite (W.maxstep);
  if (m.bounded), W.refine = @ob_rk4_boundaries; endif
  m.W = W;
endfunction

function yes = is_ds (value)
  yes = isa (value, 'double') && ! isobject (value) && isreal (value) && ! issparse (value) ...
        && numel (value) == 1;
endfunction

function [text, integer_powers] = inline_candidate (name, count)
  % The Octave text (inputs written @K@) of a Function block's expression
  % when it may be evaluated inline instead of by feval: the name resolves,
  % as ob_program_eval's feval resolves it, to a plain user file
  % (ob_function_source: no builtin, command-line, compiled, private,
  % class or package function, no @double method of the name), the file
  % is one assignment of an expression of its inputs
  % (ob_function_translate) that calls no builtin, and it declares as many
  % inputs as the block passes.  Otherwise '' (feval at every evaluation).
  % The fingerprint holds the file's text and ob_function_source's answer.
  text = ''; integer_powers = false;
  [file, ~] = ob_function_source (name);
  if (isempty (file)), return; endif
  try
    translation = ob_function_translate (name, file, fileread (file));
  catch
    return;
  end_try_catch
  if (translation.ok && translation.calls == 0 && translation.inputs == count)
    text = translation.octave;
    integer_powers = translation.integer_powers;
  endif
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
  if (m.adaptive && m.nint > 0)
    [dp, reason] = dormand_prince_parts (m.solver);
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
    if (m.bounded), c = put (c, 1, 'G_sh = double (W.maxstep);'); endif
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
  for id = m.delays(m.dinline)
    % The inline history's buffers (entry_check verified the layout).
    v = history_names (id);
    c = put (c, 1, sprintf ('%s = R%d.delay; %s = R%d.initial;', v.d, id, v.i, id));
    c = put (c, 1, sprintf ('%s = [D%d.t; Inf(64, 1)];', v.t, id));
    c = put (c, 1, sprintf ('%s = [D%d.u; zeros(64, 1)];', v.u, id));
    c = put (c, 1, sprintf ('%s = [D%d.left; false(64, 1)];', v.l, id));
    c = put (c, 1, sprintf ('%s = 1; %s = numel (D%d.t);', v.a, v.z, id));
    c = put (c, 1, sprintf ('%s = Inf;', v.s));
    c = put (c, 1, sprintf ('if (! isempty (D%d.start)), %s = D%d.start; endif', id, v.s, id));
  endfor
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
  site.output = true;
  c = emit_site (c, 2, m, site);
  for id = m.lcols
    c = put (c, 2, sprintf ('L(G_s, %d) = %s;', m.lcol(id), expr (m, site, id)));
  endfor
  for id = m.ccols
    c = put (c, 2, sprintf ('C{G_s, %d} = %s;', m.ccol(id), expr (m, site, id)));
  endfor
  if (m.reuse && m.nint > 0 && ! m.adaptive)
    % ob_run's fresh output evaluation, the next step's first stage.
    for j = 1:m.nint
      c = put (c, 2, sprintf ('F%d = %s;', j, expr (m, site, m.routes(j))));
    endfor
  endif
  c = records (c, 2, m, site, 'G_b1', 'right');
  c = put (c, 1, 'endfor');
  for id = m.delays(m.dinline)
    % The interpreter's history struct: the visible samples (records never
    % empty a history, so an empty one was never touched) and the start.
    v = history_names (id);
    c = put (c, 1, sprintf ('if (%s >= %s)', v.z, v.a));
    c = put (c, 2, sprintf ('D%d.t = %s(%s:%s);', id, v.t, v.a, v.z));
    c = put (c, 2, sprintf ('D%d.u = %s(%s:%s);', id, v.u, v.a, v.z));
    c = put (c, 2, sprintf ('D%d.left = %s(%s:%s);', id, v.l, v.a, v.z));
    c = put (c, 1, 'endif');
    c = put (c, 1, sprintf ('if (%s != Inf), D%d.start = %s; endif', v.s, id, v.s));
  endfor
  c = put (c, 1, ['X = {' strjoin(state_names ('S', m.nint), ', ') '};']);
  c = put (c, 1, ['D = {' strjoin(arrayfun (@(d) sprintf ('D%d', d), m.delays, 'UniformOutput', false), ', ') '};']);
  head = 'function [L, C, X, D, G_steps] = @@NAME@@ (t, W, X0, D0, G_steps, H)';
  template = strjoin ([{head} c {'endfunction'}], "\n");
  if (! isempty (dp) && ! isempty (dp.norm))
    norm_template = dp.norm;
    norm_name = ['ob_octave_n_' digest24(norm_template)];
    norm_text = strrep (norm_template, '@@NORM@@', norm_name);
    template = strrep (template, '@@NORM@@', norm_name);
    texts{end+1} = norm_text; names{end+1} = norm_name;
  endif
  if (any (m.dinline))
    slope_template = strjoin (slope_lines (), "\n");
    slope_name = ['ob_octave_s_' digest24(slope_template)];
    template = strrep (template, '@@SLOPE@@', slope_name);
    texts{end+1} = strrep (slope_template, '@@SLOPE@@', slope_name);
    names{end+1} = slope_name;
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
  if (! m.bounded && isempty (m.steps) && ! m.has_inputs && isempty (m.delays))
    % The boundaries are [G_b0 G_b1]: the segment loop's single pass,
    % without the loop (integrators only, so G_seg would always be 1).
    c = put (c, d, 'G_beg = G_b0;');
    c = put (c, d, 'G_fin = G_b1;');
    if (! m.adaptive)
      c = rk4_segment (c, d, m, true);
    else
      c = adaptive_segment (c, d, m, dp);
    endif
    return;
  endif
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
    for port = reshape (m.repeating, 1, [])
      c = put (c, d, sprintf ('G_b = [G_b H.knots(G_ins{%d}, G_b0, G_b1)];', port));
    endfor
  endif
  if (! isempty (m.steps) || m.has_inputs)
    c = put (c, d, 'if (numel (G_b) != 2 || ! (G_b(1) < G_b(2))), G_b = unique (G_b); endif');
  endif
  if (! isempty (m.delays))
    c = put (c, d, 'G_bg = G_b(1); G_fn = G_b(end);');
    c = put (c, d, 'G_add = false;');
    for k = 1:numel (m.delays)
      id = m.delays(k);
      if (m.dinline(k))
        c = delay_jumps (c, d, history_names (id));
      else
        c = put (c, d, sprintf ('G_j = TD (''jumps'', R%d, D%d, G_bg, G_fn, G_b);', id, id));
        c = put (c, d, 'G_add = G_add || ! isempty (G_j);');
        c = put (c, d, 'G_b = [G_b G_j];');
      endif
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
  if (m.bounded && isempty (m.delays))
    c = put (c, d, 'if (G_b1 - G_b0 > double (W.maxstep)), G_b = W.refine (G_b, W.maxstep); endif');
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
  elseif (! m.adaptive)
    c = rk4_segment (c, d+1, m, false);
  else
    c = adaptive_segment (c, d+1, m, dp);
  endif
  if (! isempty (m.delays))
    % The left-limit record at the segment end.  packed_rk4 reuses its
    % endpoint's delay outputs; outputs are pure functions of the same
    % history, time and side, so the flat branch's recomputed values equal
    % them, and only the adaptive and delay-only paths evaluate them again.
    shared = none;
    if (m.nint > 0 && ! m.adaptive), shared = shared_delays (m, m.live_r); endif
    site = make_site ('G_fin', 'true', S, m.live_d, shared);
    c = emit_site (c, d+1, m, site);
    c = records (c, d+1, m, site, 'G_fin', 'left');
  endif
  c = put (c, d, 'endfor');
endfunction

function c = rk4_segment (c, d, m, single)
  % packed_rk4 (scalar double states) or the flat branch (other states),
  % with the stage-1 evaluation from the segment start, the right-limit
  % record evaluation (interior boundary with delays) or ob_run's fresh
  % output evaluation (first segment, reuse allowed).  SINGLE: emitted
  % without the segment loop (G_seg is 1).
  packed = strcmp (m.mode, 'packed');
  % Packed derivatives are tested once per step when stages 2 to 4
  % evaluate only ops that cannot fail or call user code: if a stage's
  % derivative is not finite, the interpreter raises its error before the
  % next stage, and here the later stages' pure arithmetic runs first and
  % changes nothing the error leaves visible.
  per_step = packed && ! any (m.kept & m.live_r);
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
    if (single)
      c = put (c, d, 'if (G_s > 2)');
    else
      c = put (c, d, 'if (G_seg == 1 && G_s > 2)');
    endif
    for j = 1:m.nint, c = put (c, d+1, sprintf ('Ka%d = F%d;', j, j)); endfor
    c = put (c, d, 'else');
    c = emit_site (c, d+1, m, k1);
    c = capture (c, d+1, m, k1, 'Ka');
    c = put (c, d, 'endif');
  else
    c = emit_site (c, d, m, k1);
    c = capture (c, d, m, k1, 'Ka');
  endif
  if (! per_step), c = check (c, d, m, 'Ka', S, packed); endif
  for j = 1:m.nint, c = put (c, d, sprintf ('Z%d = S%d + G_h / 2 * Ka%d;', j, j, j)); endfor
  c = put (c, d, 'G_tm = G_beg + G_h / 2;');
  k2 = make_site ('G_tm', 'false', Z, m.live_r, none);
  c = emit_site (c, d, m, k2);
  c = capture (c, d, m, k2, 'Kb');
  if (! per_step), c = check (c, d, m, 'Kb', Z, packed); endif
  for j = 1:m.nint, c = put (c, d, sprintf ('Z%d = S%d + G_h / 2 * Kb%d;', j, j, j)); endfor
  % k3 reuses k2's delay outputs (packed_rk4's shared argument; the same
  % pure values in the flat branch).
  k3 = make_site ('G_tm', 'false', Z, m.live_r, shared_delays (m, m.live_r));
  c = emit_site (c, d, m, k3);
  c = capture (c, d, m, k3, 'Kc');
  if (! per_step), c = check (c, d, m, 'Kc', Z, packed); endif
  for j = 1:m.nint, c = put (c, d, sprintf ('Z%d = S%d + G_h * Kc%d;', j, j, j)); endfor
  k4 = make_site ('G_fin', 'true', Z, m.live_r, none);
  c = emit_site (c, d, m, k4);
  c = capture (c, d, m, k4, 'Kd');
  if (per_step)
    K = [state_names('Ka', m.nint) state_names('Kb', m.nint) state_names('Kc', m.nint) ...
         state_names('Kd', m.nint)];
    c = finite_guard (c, d, K, repmat (m.ints, 1, 4));
  else
    c = check (c, d, m, 'Kd', Z, packed);
  endif
  for j = 1:m.nint
    if (packed)
      c = put (c, d, sprintf ('S%d = S%d + G_h / 6 * (Ka%d + 2*Kb%d + 2*Kc%d + Kd%d);', j, j, j, j, j, j));
    else
      c = put (c, d, sprintf ('S%d += G_h / 6 * (Ka%d + 2*Kb%d + 2*Kc%d + Kd%d);', j, j, j, j, j));
    endif
  endfor
  c = put (c, d, 'G_steps += 1;');
endfunction

function c = adaptive_segment (c, d, m, dp)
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
  arrays = strcmp (m.mode, 'generic');
  if (arrays)
    c = put (c, d, ['x0 = ' pack_arrays(S) ';']);
  else
    c = put (c, d, ['x0 = [' strjoin(S, '; ') '];']);
  endif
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
    for j = 1:m.nint
      if (arrays)
        c = put (c, e, sprintf ('Y%d = reshape (G_rx(%d:%d), size (S%d));', ...
                                j, m.offsets(j)+1, m.offsets(j+1), j));
      else
        c = put (c, e, sprintf ('Y%d = G_rx(%d);', j, j));
      endif
    endfor
    site = make_site ('G_rt', 'G_lt', Y, m.live_r, none);
    c = emit_site (c, e, m, site);
    c = capture (c, e, m, site, 'Ka');
    c = rhs_value (c, e, m, 'Ka', Y, call.lhs);
  endfor
  c = put (c, d, 'G_tol = 8 * eps (1) * max ([realmin() abs(G_beg) abs(G_fin)]);');
  c = put (c, d, ['if (numel (times) < 2 || ! isfinite (times(end)) || times(end) <= G_beg ' ...
                  '|| abs (times(end) - G_fin) > G_tol || any (! isfinite (solution(end, :))))']);
  c = put (c, d+1, 'error (''ob_run: %s failed to reach time %.17g with finite states'', method, G_fin);');
  c = put (c, d, 'endif');
  c = solution_states (c, d, m, 'S', 'end');
  c = put (c, d, 'G_steps += numel (times) - 1;');
  if (! isempty (m.delays))
    c = put (c, d, 'for G_p = 2:numel (times)-1');
    c = put (c, d+1, 'G_tp = times(G_p);');
    c = solution_states (c, d+1, m, 'Y', 'G_p');
    site = make_site ('G_tp', 'false', Y, m.live_d, none);
    c = emit_site (c, d+1, m, site);
    c = records (c, d+1, m, site, 'G_tp', 'right');
    c = put (c, d, 'endfor');
  endif
endfunction

function c = solution_states (c, d, m, prefix, row)
  % Delay records at interior accepted steps use the same column ranges
  % and state shapes as the final row, without overwriting the endpoint.
  for j = 1:m.nint
    if (strcmp (m.mode, 'generic'))
      line = sprintf ('%s%d = reshape (solution(%s, %d:%d), size (S%d));', ...
                      prefix, j, row, m.offsets(j)+1, m.offsets(j+1), j);
    else
      line = sprintf ('%s%d = solution(%s, %d);', prefix, j, row, j);
    endif
    c = put (c, d, line);
  endfor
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
  if (packed)
    c = finite_guard (c, d, state_names (prefix, m.nint), m.ints);
    return;
  endif
  for j = 1:m.nint
    k = sprintf ('%s%d', prefix, j);
    c = put (c, d, ['if (! (' full_test(k, held{j}) '))']);
    c = put (c, d+1, derivative_error (m.ints(j)));
    c = put (c, d, 'endif');
  endfor
endfunction

function c = finite_guard (c, d, K, ids)
  % Raise flat_derivatives' error for the first of the double scalars K
  % (derivatives of Integrators IDS, in the interpreter's checking order)
  % that is not finite.  One test of their sum guards the per-derivative
  % tests: a sum of doubles is finite only when every term is (a NaN or
  % an infinity makes it NaN or infinite), and when finite terms overflow
  % the per-derivative tests all pass, as without the guard.
  if (numel (K) == 1)
    c = put (c, d, ['if (! isfinite (' K{1} '))']);
    c = put (c, d+1, derivative_error (ids(1)));
    c = put (c, d, 'endif');
    return;
  endif
  c = put (c, d, ['if (! isfinite (' strjoin(K, ' + ') '))']);
  for j = 1:numel (K)
    c = put (c, d+1, ['if (! isfinite (' K{j} '))']);
    c = put (c, d+2, derivative_error (ids(j)));
    c = put (c, d+1, 'endif');
  endfor
  c = put (c, d, 'endif');
endfunction

function text = pack_arrays (names)
  parts = cellfun (@(x) ['double (' x '(:))'], names, 'UniformOutput', false);
  text = ['vertcat (' strjoin(parts, ', ') ')'];
endfunction

function c = rhs_value (c, d, m, prefix, held, lhs)
  % adaptive_rhs's value, assigned to LHS, from the captured derivatives:
  % flat_derivatives' row when its fast test passes, otherwise its
  % per-integrator test (raising its error for the first failing
  % Integrator) and pack_states, which concatenates double scalars as they
  % are and converts anything else with double (s(:)).  States always come
  % from the solver's double vectors, so statically double scalar
  % derivatives only need isfinite.
  K = state_names (prefix, m.nint);
  if (strcmp (m.mode, 'generic'))
    % Validate shapes before flattening so a transposed rate cannot pass.
    c = check (c, d, m, prefix, held, false);
    c = put (c, d, [lhs ' = ' pack_arrays(K) ';']);
    return;
  endif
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
    c = finite_guard (c, d, K, m.ints);
    c = put (c, d, [lhs ' = [' strjoin(K, '; ') '];']);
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
  c = put (c, d+2, ['G_rf = ' pack_arrays(K) ';']);
  c = put (c, d+1, 'endif');
  c = put (c, d, 'endif');
  c = put (c, d, [lhs ' = G_rf;']);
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
    if (m.dinline(k))
      c = delay_record (c, d, history_names (id), id, time, expr (m, site, m.dsrc(k)), strcmp (side, 'left'));
    else
      c = put (c, d, sprintf ('D%d = TD (''record'', R%d, D%d, %s, %s, ''%s'', %d);', ...
                              id, id, id, time, expr (m, site, m.dsrc(k)), side, id));
    endif
  endfor
endfunction

function site = make_site (T, LL, held, live, shared)
  % One program evaluation: time and left-limit expressions, the held
  % states' variables, the ops to run and the delays whose outputs are
  % already in their O variables.
  site.output = false;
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
      c = emit_input (c, d, m, site, id);
    case 4
      % Step
      if (m.step_endpoint || strcmp (site.LL, 'false'))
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
      % Function: its file's expression with the inputs substituted, or
      % feval.
      if (! isempty (m.inline_text{k}))
        text = m.inline_text{k};
        inputs = reshape (m.inputs{k}, 1, []);
        for p = 1:numel (inputs)
          text = strrep (text, sprintf ('@%d@', p), expr (m, site, inputs(p)));
        endfor
        c = put (c, d, sprintf ('%s = %s;', O, text));
      else
        c = put (c, d, sprintf ('current{%d} = feval (N%d, %s);', id, id, args));
        c = put (c, d, sprintf ('%s = current{%d};', O, id));
      endif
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
      j = find (m.delays == id, 1);
      if (m.dinline(j))
        c = delay_output (c, d, history_names (id), O, site.T, site.LL);
      else
        c = put (c, d, sprintf ('%s = DO (R%d, D%d, %s, %s);', O, id, id, site.T, site.LL));
      endif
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

function c = emit_input (c, d, m, site, id)
  % ob_program_eval's External Input branch for a finite real double
  % scalar time (always the case here), with its expressions.
  O = sprintf ('O%d', id);
  T = site.T; LL = site.LL;
  c = put (c, d, sprintf ('G_sig = I%d;', id));
  if (m.special(id))
    % Only outgoing flow sees zero at the exact final knot. Logged outputs
    % use the original table. Preserve the shared evaluator's tick tolerance.
    if (! site.output && isfield (m.W.I{id}, 'zero_after'))
      c = put (c, d, 'G_sig.flow_read = true;');
    endif
    c = put (c, d, [O ' = H.input (G_sig, ' T ', ' LL ');']);
    return;
  endif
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

%% Inline Transport Delays (scalar histories in local buffers)

function v = history_names (id)
  % Variables of delay ID's inline history: times t, values u, sides l
  % (column buffers), first and last visible index a and z, start s (Inf
  % when none), and the hoisted delay d and initial output i.
  v = struct ('t', sprintf ('G_ht%d', id), 'u', sprintf ('G_hu%d', id), 'l', sprintf ('G_hl%d', id), ...
              'a', sprintf ('G_ha%d', id), 'z', sprintf ('G_hz%d', id), 's', sprintf ('G_hs%d', id), ...
              'd', sprintf ('G_rd%d', id), 'i', sprintf ('G_ri%d', id));
endfunction

function text = near (a, b, delay)
  % same_instant (A, B, DELAY), the expression of ob_transport_delay and
  % ob_delay_output.
  text = sprintf ('abs (%s - %s) <= min (%s / 16, 8 * eps * max (max (abs (%s), abs (%s)), realmin ()))', ...
                  a, b, delay, a, b);
endfunction

function text = with_left (LL, test)
  % (LEFT_LIMIT && TEST) for a left-limit expression LL: '' when LL is
  % 'false' (the test never holds).
  switch (LL)
    case 'false', text = '';
    case 'true', text = test;
    otherwise, text = [LL ' && ' test];
  endswitch
endfunction

function c = delay_output (c, d, v, O, T, LL)
  % ob_delay_output (params, history, T, LL) into O for a scalar history:
  % its tests and expressions in its order, with indices into the buffers
  % (the interpreter's k is G_dk - lo + 1, so k > 0 is G_dk >= lo, k > 1
  % is G_dk > lo and n is hi).  The initial output is used as it is (a
  % scalar shape needs no broadcast); slope () is the generated
  % @@SLOPE@@.
  t = v.t; u = v.u; lo = v.a; hi = v.z;
  c = put (c, d, sprintf ('if (%s < %s)', hi, lo));
  c = put (c, d+1, sprintf ('%s = %s;', O, v.i));
  c = put (c, d, 'else');
  e = d + 1;
  c = put (c, e, sprintf ('G_dbd = %s + %s;', v.s, v.d));
  c = put (c, e, ['G_dat = ' near(T, 'G_dbd', v.d) ';']);
  test = sprintf ('(%s < G_dbd && ! G_dat)', T);
  left = with_left (LL, 'G_dat');
  if (! isempty (left)), test = [test ' || (' left ')']; endif
  c = put (c, e, ['if (' test ')']);
  c = put (c, e+1, sprintf ('%s = %s;', O, v.i));
  c = put (c, e, 'else');
  e += 1;
  c = put (c, e, sprintf ('G_dtau = max (%s - %s, %s);', T, v.d, v.s));
  c = put (c, e, sprintf ('if (G_dat), G_dtau = %s; endif', v.s));
  c = put (c, e, sprintf ('G_dk = max (lookup (%s, G_dtau), %s - 1);', t, lo));
  c = put (c, e, 'G_dsn = false;');
  c = put (c, e, sprintf ('if (G_dk < %s)', hi));
  c = put (c, e+1, sprintf ('G_dsf = %s(G_dk+1) + %s;', t, v.d));
  c = put (c, e+1, ['if (' near('G_dsf', T, v.d) ')']);
  c = put (c, e+2, sprintf ('G_dtau = %s(G_dk+1); G_dk += 1;', t));
  c = put (c, e+2, sprintf ('while (G_dk < %s && %s(G_dk+1) == G_dtau), G_dk += 1; endwhile', hi, t));
  c = put (c, e+2, 'G_dsn = true;');
  c = put (c, e+1, 'endif');
  c = put (c, e, 'endif');
  c = put (c, e, sprintf ('if (! G_dsn && G_dk >= %s && %s(G_dk) != G_dtau)', lo, t));
  c = put (c, e+1, sprintf ('G_dsf = %s(G_dk) + %s;', t, v.d));
  c = put (c, e+1, ['if (' near('G_dsf', T, v.d) sprintf('), G_dtau = %s(G_dk); endif', t)]);
  c = put (c, e, 'endif');
  c = put (c, e, sprintf ('if (G_dtau >= %s(%s))', t, hi));
  c = put (c, e+1, sprintf ('G_dk = %s;', hi));
  left = with_left (LL, sprintf ('G_dtau == %s(%s) && G_dk > %s && %s(G_dk-1) == %s(G_dk)', t, hi, lo, t, t));
  if (! isempty (left))
    c = put (c, e+1, ['if (' left '), G_dk -= 1; endif']);
  endif
  c = put (c, e+1, sprintf ('%s = %s(G_dk);', O, u));
  c = put (c, e, 'else');
  c = put (c, e+1, sprintf ('G_dk = max (%s, G_dk);', lo));
  left = with_left (LL, sprintf ('%s(G_dk) == G_dtau', t));
  if (isempty (left))
    c = hermite (c, e+1, v, O);
  else
    c = put (c, e+1, ['if (' left ')']);
    c = put (c, e+2, sprintf ('while (G_dk > %s && %s(G_dk-1) == G_dtau), G_dk -= 1; endwhile', lo, t));
    c = put (c, e+2, sprintf ('%s = %s(G_dk);', O, u));
    c = put (c, e+1, 'else');
    c = hermite (c, e+2, v, O);
    c = put (c, e+1, 'endif');
  endif
  c = put (c, e, 'endif');
  c = put (c, d+1, 'endif');
  c = put (c, d, 'endif');
endfunction

function c = hermite (c, d, v, O)
  % ob_delay_output's interpolation between samples G_dk and G_dk + 1:
  % the right sample at a stored jump, otherwise cubic Hermite with the
  % interior slopes inline and slope () otherwise, and its h00 to h11
  % products (parenthesized, so each is computed before it multiplies).
  t = v.t; u = v.u; lo = v.a; hi = v.z;
  c = put (c, d, sprintf ('G_da = %s(G_dk); G_db = %s(G_dk+1);', t, t));
  c = put (c, d, 'if (G_db == G_da)');
  c = put (c, d+1, sprintf ('%s = %s(G_dk+1);', O, u));
  c = put (c, d, 'else');
  c = put (c, d+1, 'G_dh = G_db - G_da; G_dw = (G_dtau - G_da) / G_dh;');
  c = put (c, d+1, sprintf ('if (G_dk > %s && G_dk + 2 <= %s && %s(G_dk-1) < G_da && %s(G_dk+2) > G_db)', ...
                            lo, hi, t, t));
  c = put (c, d+2, sprintf ('G_dh0 = G_da - %s(G_dk-1); G_dh2 = %s(G_dk+2) - G_db;', t, t));
  c = put (c, d+2, sprintf ('G_ds0 = (%s(G_dk) - %s(G_dk-1)) / G_dh0;', u, u));
  c = put (c, d+2, sprintf ('G_ds1 = (%s(G_dk+1) - %s(G_dk)) / G_dh;', u, u));
  c = put (c, d+2, sprintf ('G_ds2 = (%s(G_dk+2) - %s(G_dk+1)) / G_dh2;', u, u));
  c = put (c, d+2, 'G_dsa = (G_dh * G_ds0 + G_dh0 * G_ds1) / (G_dh0 + G_dh);');
  c = put (c, d+2, 'G_dsb = (G_dh2 * G_ds1 + G_dh * G_ds2) / (G_dh + G_dh2);');
  c = put (c, d+1, 'else');
  c = put (c, d+2, sprintf ('G_dsa = @@SLOPE@@ (%s, %s, G_dk, %s, %s);', t, u, lo, hi));
  c = put (c, d+2, sprintf ('G_dsb = @@SLOPE@@ (%s, %s, G_dk+1, %s, %s);', t, u, lo, hi));
  c = put (c, d+1, 'endif');
  c = put (c, d+1, sprintf (['%s = ((1 + 2*G_dw) * (1 - G_dw)^2) * %s(G_dk) + (G_dw * (1 - G_dw)^2) * G_dh * G_dsa ' ...
                             '+ (G_dw^2 * (3 - 2*G_dw)) * %s(G_dk+1) + (G_dw^2 * (G_dw - 1)) * G_dh * G_dsb;'], O, u, u));
  c = put (c, d, 'endif');
endfunction

function lines = slope_lines ()
  % ob_delay_output's slope () for a scalar history in a buffer whose
  % visible samples are lo to n: its tests (i > 1 is i > lo, i > 2 is
  % i > lo + 1) and expressions.  zeros (1, columns (u)) is 0 here.
  lines = {'function d = @@SLOPE@@ (t, u, i, lo, n)'
           '  left = i > lo && t(i-1) < t(i);'
           '  right = i < n && t(i+1) > t(i);'
           '  if (left && right)'
           '    h0 = t(i) - t(i-1); h1 = t(i+1) - t(i);'
           '    s0 = (u(i) - u(i-1)) / h0; s1 = (u(i+1) - u(i)) / h1;'
           '    d = (h1 * s0 + h0 * s1) / (h0 + h1);'
           '  elseif (right)'
           '    h0 = t(i+1) - t(i); s0 = (u(i+1) - u(i)) / h0;'
           '    if (i + 2 <= n && t(i+2) > t(i+1))'
           '      h1 = t(i+2) - t(i+1); s1 = (u(i+2) - u(i+1)) / h1;'
           '      d = s0 * (2*h0 + h1) / (h0 + h1) - s1 * h0 / (h0 + h1);'
           '    else'
           '      d = s0;'
           '    endif'
           '  elseif (left)'
           '    h1 = t(i) - t(i-1); s1 = (u(i) - u(i-1)) / h1;'
           '    if (i > lo + 1 && t(i-2) < t(i-1))'
           '      h0 = t(i-1) - t(i-2); s0 = (u(i-1) - u(i-2)) / h0;'
           '      d = s1 * (2*h1 + h0) / (h0 + h1) - s0 * h1 / (h0 + h1);'
           '    else'
           '      d = s1;'
           '    endif'
           '  else'
           '    d = 0;'
           '  endif'
           'endfunction'};
endfunction

function c = delay_record (c, d, v, id, T, V, left)
  % ob_transport_delay ('record', params, history, T, V, side, id) for a
  % scalar history and an input V that is a real double scalar:
  % shape_input's test reduces to isfinite (same error), row is V, and
  % same_row is ==.  Then record's branches (backward time, the first
  % start, same-instant merging, a stored jump, a repeated time) and its
  % pruning, with LEFT (side 'left') static.  Deleting the last sample
  % puts Inf back in its slot; pruning moves lo to the interpreter's new
  % first sample.
  t = v.t; u = v.u; l = v.l; lo = v.a; hi = v.z;
  if (left), flag = 'true'; else flag = 'false'; endif
  c = put (c, d, sprintf ('if (! isfinite (%s))', V));
  c = put (c, d+1, sprintf ('error (''ob_run: Transport Delay block %%d input must be a finite real matrix'', %d);', id));
  c = put (c, d, 'endif');
  c = put (c, d, sprintf ('if (%s >= %s)', hi, lo));
  e = d + 1;
  c = put (c, e, sprintf ('if (%s < %s(%s))', T, t, hi));
  c = put (c, e+1, sprintf ('error (''ob_run: Transport Delay block %%d history cannot move backward in time'', %d);', id));
  c = put (c, e, 'endif');
  c = put (c, e, sprintf ('if (%s > %s(%s) && %s)', T, t, hi, near (T, sprintf ('%s(%s)', t, hi), v.d)));
  c = put (c, e+1, sprintf ('if (! (%s(%s) == %s))', u, hi, V));
  c = put (c, e+2, sprintf ('if (%s > %s && %s(%s-1) == %s(%s))', hi, lo, t, hi, t, hi));
  c = put (c, e+3, sprintf ('%s(%s) = %s;', u, hi, V));
  c = put (c, e+2, 'else');
  c = put (c, e+3, sprintf ('%s(%s) = true;', l, hi));
  c = delay_append (c, e+3, v, sprintf ('%s(%s)', t, hi), V, 'false');
  c = put (c, e+2, 'endif');
  c = put (c, e+1, 'endif');
  c = put (c, e, sprintf ('elseif (%s == %s(%s))', T, t, hi));
  if (left)
    c = put (c, e+1, sprintf ('if (%s > %s && %s(%s-1) == %s)', hi, lo, t, hi, T));
    c = put (c, e+2, sprintf ('%s(%s) = Inf; %s -= 1;', t, hi, hi));
    c = put (c, e+1, 'endif');
    c = put (c, e+1, sprintf ('%s(%s) = %s; %s(%s) = true;', u, hi, V, l, hi));
  else
    c = put (c, e+1, sprintf ('if (%s(%s) && ! (%s(%s) == %s))', l, hi, u, hi, V));
    c = delay_append (c, e+2, v, T, V, 'false');
    c = put (c, e+1, 'else');
    c = put (c, e+2, sprintf ('%s(%s) = %s; %s(%s) = false;', u, hi, V, l, hi));
    c = put (c, e+1, 'endif');
  endif
  c = put (c, e, 'else');
  c = delay_append (c, e+1, v, T, V, flag);
  c = put (c, e, 'endif');
  c = put (c, d, 'else');
  c = put (c, d+1, sprintf ('if (%s == Inf), %s = %s; endif', v.s, v.s, T));
  c = delay_append (c, d+1, v, T, V, flag);
  c = put (c, d, 'endif');
  % Pruning: find (t <= T - delay, 1, 'last') is lookup on the sorted
  % buffer, a visible sample when it is at least lo.
  c = put (c, d, sprintf ('G_dk = lookup (%s, %s - %s);', t, T, v.d));
  c = put (c, d, sprintf ('if (G_dk >= %s)', lo));
  c = put (c, d+1, sprintf ('while (G_dk > %s && %s(G_dk-1) == %s(G_dk)), G_dk -= 1; endwhile', lo, t, t));
  c = put (c, d+1, sprintf ('%s = max (%s, G_dk - 1);', lo, lo));
  c = put (c, d, 'endif');
endfunction

function c = delay_append (c, d, v, T, V, L)
  % history.t(end+1) = T, u(end+1, :) = V, left(end+1) = L.  T is read
  % after a compaction, which keeps every visible sample's value: a full
  % buffer keeps its visible samples at the front, with room for as many
  % again plus 64.
  t = v.t; u = v.u; l = v.l; lo = v.a; hi = v.z;
  c = put (c, d, sprintf ('if (%s == numel (%s))', hi, t));
  c = put (c, d+1, sprintf ('G_dm = %s - %s + 1;', hi, lo));
  c = put (c, d+1, sprintf ('%s = [%s(%s:%s); Inf(G_dm + 64, 1)];', t, t, lo, hi));
  c = put (c, d+1, sprintf ('%s = [%s(%s:%s); zeros(G_dm + 64, 1)];', u, u, lo, hi));
  c = put (c, d+1, sprintf ('%s = [%s(%s:%s); false(G_dm + 64, 1)];', l, l, lo, hi));
  c = put (c, d+1, sprintf ('%s = 1; %s = G_dm;', lo, hi));
  c = put (c, d, 'endif');
  c = put (c, d, sprintf ('%s(%s+1) = %s; %s(%s+1) = %s; %s(%s+1) = %s; %s += 1;', ...
                          t, hi, T, u, hi, V, l, hi, L, hi));
endfunction

function c = delay_jumps (c, d, v)
  % ob_transport_delay ('jumps', params, history, G_bg, G_fn, G_b) for a
  % scalar history: stored jumps (equal neighbouring times) shifted by
  % the delay, then start + delay, those inside (G_bg, G_fn), each kept
  % unless it is the same instant as a boundary so far.  Kept times are
  % appended to G_b as they are kept, which is the generated loop's
  % G_b = [G_b G_j] with jumps ()'s growing EXISTING.
  t = v.t; lo = v.a; hi = v.z;
  c = put (c, d, 'G_jt = [];');
  c = put (c, d, sprintf ('if (%s > %s)', hi, lo));
  c = put (c, d+1, sprintf ('G_jt = %s(%s - 1 + find (%s(%s:%s-1) == %s(%s+1:%s)))'' + %s;', ...
                            t, lo, t, lo, hi, t, lo, hi, v.d));
  c = put (c, d, 'endif');
  c = put (c, d, sprintf ('if (isfinite (%s)), G_jt(end+1) = %s + %s; endif', v.s, v.s, v.d));
  c = put (c, d, 'G_jt = G_jt(G_jt > G_bg & G_jt < G_fn);');
  c = put (c, d, 'for G_jq = 1:numel (G_jt)');
  c = put (c, d+1, 'G_jv = G_jt(G_jq);');
  c = put (c, d+1, ['if (! any (' near('G_b', 'G_jv', v.d) '))']);
  c = put (c, d+2, 'G_b(end+1) = G_jv; G_add = true;');
  c = put (c, d+1, 'endif');
  c = put (c, d, 'endfor');
endfunction

function c = put (c, depth, text)
  c{end+1} = [repmat(' ', 1, 2 * depth) text];
endfunction

%% ob_dormand_prince's text

function [dp, reason] = dormand_prince_parts (solver)
  % ob_dormand_prince.m, read as text: the main body with its persistent
  % tables as plain assignments (DP.constants), every line 'LHS = fcn (A, B);'
  % marked for the inline right-hand side (DP.calls), abs_rel_norm renamed
  % to @@NORM@@, and abs_rel_norm itself (DP.norm).  An unexpected layout
  % or a name the generated code also uses leaves adaptive runs interpreted.
  dp = []; reason = '';
  bad = 'ob_dormand_prince.m has an unexpected layout';
  file = fullfile (fileparts (mfilename ('fullpath')), 'ob_dormand_prince.m');
  try
    text = strrep (fileread (file), "\r", '');
  catch
    reason = 'ob_dormand_prince.m cannot be read'; return;
  end_try_catch
  lines = strsplit (text, "\n");
  main = find (! cellfun ('isempty', regexp (lines, '^\s*function\s+\[times,\s*solution,\s*control\]\s*=\s*ob_dormand_prince\s*\(', 'once')));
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
  % The generated Octave backend shares the interpreter's default adaptive controller.
  constants = {sprintf('method = "%s";', solver)}; body = {}; calls = {};
  k = main + 1;
  while (k < main_end)
    line = lines{k};
    trimmed = strtrim (line);
    if (isempty (trimmed) || any (trimmed(1) == '%#'))
      k += 1; continue;
    endif
    % The generated solver only implements the default (empty control)
    % algorithm. Omit exactly the interpreted controller dispatch.
    if (strcmp (trimmed, 'if (! isempty (control))') && k + 3 < main_end ...
        && strcmp (strtrim (lines{k+1}), ['[times, solution, control] = simulink_policy ' ...
                                          '(fcn, t0, tf, x0(:), reltol, abstol, maxstep, control, a, b, c, order);']) ...
        && strcmp (strtrim (lines{k+2}), 'return;') && strcmp (strtrim (lines{k+3}), 'endif'))
      k += 4; continue;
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
  % Two initial evaluations, four ode23 stages and seven ode45 stages.
  if (numel (calls(! cellfun ('isempty', calls))) != 13 ...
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
  [body, calls, left] = inline_norm (body, calls, norm_lines);
  norm_text = '';
  if (left), norm_text = strjoin (norm_lines, "\n"); endif
  dp = struct ('constants', {constants}, 'body', {body}, 'calls', {calls}, 'norm', norm_text);
endfunction

function [body, calls, left] = inline_norm (body, calls, norm_lines)
  % abs_rel_norm's statements in place of its calls in the copied body,
  % which saves a function call per step: arguments that are not plain
  % names are first assigned to G_n<parameter>, in order, plain names are
  % used as they are (nothing assigns them before the statements read
  % them), the norm's own variables become G_n<name>, and the call
  % becomes G_n<output>.  The statements are the norm's, so every value
  % is the same.  A call in another kind of line, or a norm with another
  % layout, keeps the call (LEFT is then true: the norm function is still
  % needed).
  left = any (! cellfun ('isempty', strfind (body, '@@NORM@@')));
  header = regexp (norm_lines{1}, '^\s*function\s+([A-Za-z]\w*)\s*=\s*@@NORM@@\s*\(([^)]*)\)\s*$', ...
                   'tokens', 'once');
  if (isempty (header) || isempty (regexp (norm_lines{end}, '^\s*endfunction\s*$', 'once')))
    return;
  endif
  output = header{1};
  params = strtrim (strsplit (header{2}, ','));
  statements = {}; locals = {};
  for k = 2:numel (norm_lines) - 1
    line = strtrim (norm_lines{k});
    if (isempty (line) || any (line(1) == '%#')), continue; endif
    tokens = regexp (line, '^([A-Za-z]\w*)\s*=(?!=)\s*([^%#''"]*;)$', 'tokens', 'once');
    if (isempty (tokens) || ! isempty (strfind (line, '...'))), return; endif
    statements{end+1} = line;
    locals{end+1} = tokens{1};
  endfor
  if (! all (cellfun (@isvarname, params)) || ! any (strcmp (locals, output)) ...
      || any (ismember (params, locals)))
    return;
  endif
  % Names the statements read that are neither parameters nor their own
  % variables (the builtins max and abs): a plain-name argument must not
  % be one of them.
  used = regexp (strjoin (statements, ' '), '(?<![\w.])[A-Za-z_]\w*', 'match');
  others = setdiff (used, [params locals]);
  new_body = {}; new_calls = {};
  for k = 1:numel (body)
    line = body{k};
    at = strfind (line, '@@NORM@@ (');
    if (numel (at) != 1 || isempty (regexp (line, '^\s*[A-Za-z]\w*\s*=', 'once')))
      new_body{end+1} = line; new_calls{end+1} = calls{k};
      continue;
    endif
    a1 = at + numel ('@@NORM@@ (');
    depth = 1; a2 = 0;
    for q = a1:numel (line)
      if (any (line(q) == '([{')), depth += 1;
      elseif (any (line(q) == ')]}')), depth -= 1;
      endif
      if (depth == 0), a2 = q; break; endif
    endfor
    arguments = {};
    if (a2 > 0), arguments = strtrim (split_arguments (line(a1:a2-1))); endif
    if (numel (arguments) != numel (params))
      new_body{end+1} = line; new_calls{end+1} = calls{k};
      continue;
    endif
    pad = regexp (line, '^\s*', 'match', 'once');
    from = [params locals]; to = cell (size (from));
    for p = 1:numel (params)
      if (isvarname (arguments{p}) && ! any (strcmp (arguments{p}, others)))
        to{p} = arguments{p};
      else
        to{p} = ['G_n' params{p}];
        new_body{end+1} = [pad to{p} ' = ' arguments{p} ';']; new_calls{end+1} = [];
      endif
    endfor
    for p = 1:numel (locals)
      to{numel (params) + p} = ['G_n' locals{p}];
    endfor
    for s = 1:numel (statements)
      new_body{end+1} = [pad rename(statements{s}, from, to)]; new_calls{end+1} = [];
    endfor
    new_body{end+1} = [line(1:at-1) 'G_n' output line(a2+1:end)]; new_calls{end+1} = [];
  endfor
  body = new_body; calls = new_calls;
  left = any (! cellfun ('isempty', strfind (body, '@@NORM@@')));
endfunction

function text = rename (text, from, to)
  % Replace whole names (not field names) FROM{k} by TO{k}, in one pass.
  [names, parts] = regexp (text, '(?<![\w.])[A-Za-z_]\w*', 'match', 'split');
  for k = 1:numel (names)
    p = find (strcmp (from, names{k}), 1);
    if (! isempty (p)), names{k} = to{p}; endif
  endfor
  text = [parts; [names, {''}]];
  text = [text{:}];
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
