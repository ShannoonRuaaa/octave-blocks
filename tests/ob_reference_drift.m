function r = ob_reference_drift (recorded_dir, fresh_dir, out_dir, mode)
  % Compare freshly produced reference JSON with the recorded references.
  %   r = ob_reference_drift (recorded_dir, fresh_dir)
  %   r = ob_reference_drift (recorded_dir, fresh_dir, out_dir, mode)
  % recorded_dir  usually tests/reference;
  % fresh_dir     the folder tests/reference/run_reference_producers.m wrote
  %               (live MATLAB/Simulink, e.g. the simulink-live-references
  %               artifact of the Simulink accuracy workflow);
  % out_dir       where drift.md (a Markdown table for $GITHUB_STEP_SUMMARY)
  %               and drift.json are written; empty writes nothing;
  % mode          'exact', 'tolerant' or 'auto' (default).  'auto' is exact
  %               only when both folders were recorded by the same MATLAB
  %               version on the same computer type (matlab-environment.json,
  %               run-manifest.json or the benchmark file's 'computer'), so a
  %               Linux CI rerun of the Windows-recorded files is tolerant.
  % Every recorded *.json is decoded on both sides and walked recursively.
  % File statuses: identical, within-tolerance, DRIFT, MISSING (absent from
  % fresh_dir), not-run (absent, and fresh_dir/run-manifest.json shows its
  % producer was not selected), extra (only in fresh_dir) and
  % environment-only (matlab-environment.json: reported, never failing).
  % r.ok is false on any DRIFT or MISSING.  Key sets, array sizes, classes,
  % logical values and strings must match exactly; numeric leaves are
  % compared exactly ('exact') or within the tolerance tables below
  % ('tolerant').  Volatile fields (timings, machine details) are never
  % compared.  Runs in Octave (and in MATLAB); it changes no file it reads.
  % See doc/REFERENCE_EVIDENCE.md#live-simulink-ci.

  % ---- Policy tables (widen a tolerance only with a comment naming the
  % ---- evidence; see doc/VALIDATION.md, "Live Simulink accuracy check").
  % Keys whose values are never compared (at any depth); their presence is.
  policy.volatile_keys = {'computer', 'cores', 'c_compiler', 'matlab_version', 'simulink_version'};
  % Regular expressions on key names: wall-clock timings (seconds,
  % *_seconds) and every Fast Restart measurement of the benchmark file.
  policy.volatile_patterns = {'seconds$', '^fast_restart'};
  % Top-level keys whose differences are reported but never fail:
  % installed toolboxes change what reference_ob_analysis records, and the
  % benchmark repetition count is a driver argument.
  policy.reported = {'simulink-analysis-reference.json', 'toolboxes'; ...
                     'simulink-benchmark-reference.json', 'runs'};
  % Strings are compared after these replacements (model names a producer
  % derives from tempname, which differ on every run).
  policy.normalize = {'(?<![A-Za-z0-9])tp[0-9a-f]{6,}[0-9a-f_]*', '<tempname>'};
  % Tolerant mode: |fresh - recorded| <= atol + rtol*|recorded|, elementwise,
  % NaN equal to NaN.  Default for every numeric leaf:
  policy.default_tol = [1e-12 1e-12];              % [rtol atol]
  % Whole files: dde23, linmod/trim and step/sine traces, benchmark outputs
  % (variable-step heavy) and the MATLAB numeric builtins (libm results may
  % differ by an ulp or so between platforms).
  policy.file_tol = {'matlab-dde-reference.json',         [1e-6 1e-6]; ...
                     'simulink-analysis-reference.json',  [1e-6 1e-6]; ...
                     'simulink-benchmark-reference.json', [1e-6 1e-6]; ...
                     'matlab-numeric-reference.json',     [4*eps 0]};
  % A struct whose solver/Solver field names a variable-step solver gives its
  % whole subtree this tolerance (when looser than the file's).
  policy.variable_step_tol = [1e-6 1e-6];
  policy.fixed_step_solvers = '^(ode[1-8]|ode14x|ode1be|FixedStepDiscrete|FixedStepAuto|fixed)$';
  policy.max_listed = 25;                          % differences listed per file
  % ---------------------------------------------------------------------

  if nargin < 3, out_dir = ''; end
  if nargin < 4 || isempty (mode), mode = 'auto'; end
  mode = lower (mode);
  if ~any (strcmp (mode, {'exact', 'tolerant', 'auto'}))
    error ('ob_reference_drift:mode', 'ob_reference_drift: mode must be exact, tolerant or auto');
  end
  recorded_env = environment_of (recorded_dir);
  fresh_env = environment_of (fresh_dir);
  requested = mode;
  if strcmp (mode, 'auto')
    same = ~isempty (recorded_env.matlab_version) && ~isempty (recorded_env.computer) ...
           && strcmp (recorded_env.matlab_version, fresh_env.matlab_version) ...
           && strcmp (recorded_env.computer, fresh_env.computer);
    if same, mode = 'exact'; else, mode = 'tolerant'; end
  end
  selected = selected_files (fresh_dir);

  recorded = json_names (recorded_dir);
  fresh = json_names (fresh_dir);
  files = struct ('file', {}, 'producer', {}, 'status', {}, 'max_abs', {}, 'max_scaled', {}, ...
                  'differences', {}, 'difference_count', {}, 'notes', {});
  for k = 1:numel (recorded)
    name = recorded{k};
    entry = struct ('file', name, 'producer', '', 'status', '', 'max_abs', 0, 'max_scaled', 0, ...
                    'differences', {{}}, 'difference_count', 0, 'notes', {{}});
    rec = jsondecode (fileread (fullfile (recorded_dir, name)));
    entry.producer = producer_of (rec);
    if strcmp (name, 'matlab-environment.json')
      entry.status = 'environment-only';
      entry.notes = {sprintf('recorded: %s', describe_environment (recorded_dir)), ...
                     sprintf('fresh: %s', describe_environment (fresh_dir))};
    elseif ~any (strcmp (fresh, name))
      if iscell (selected) && ~any (strcmp (selected, name))
        entry.status = 'not-run';
        entry.notes = {'its producer was not selected in this run (run-manifest.json)'};
      else
        entry.status = 'MISSING';
      end
    else
      fr = jsondecode (fileread (fullfile (fresh_dir, name)));
      tol = policy.default_tol;
      row = find (strcmp (policy.file_tol(:, 1), name), 1);
      if ~isempty (row), tol = policy.file_tol{row, 2}; end
      st = struct ('file', name, 'mode', mode, 'diffs', {{}}, 'count', 0, 'structural', 0, ...
                   'beyond', 0, 'within', 0, 'max_abs', 0, 'max_scaled', 0, 'notes', {{}}, ...
                   'max_listed', policy.max_listed);
      st = walk (st, policy, rec, fr, '', tol);
      entry.max_abs = st.max_abs;
      entry.max_scaled = st.max_scaled;
      entry.differences = st.diffs;
      entry.difference_count = st.count;
      entry.notes = st.notes;
      if st.structural > 0 || st.beyond > 0
        entry.status = 'DRIFT';
      elseif st.within > 0
        entry.status = 'within-tolerance';
      else
        entry.status = 'identical';
      end
    end
    files(end+1) = entry; %#ok<AGROW>
  end
  for k = 1:numel (fresh)
    if ~any (strcmp (recorded, fresh{k}))
      fr = jsondecode (fileread (fullfile (fresh_dir, fresh{k})));
      files(end+1) = struct ('file', fresh{k}, 'producer', producer_of (fr), 'status', 'extra', ...
                             'max_abs', 0, 'max_scaled', 0, 'differences', {{}}, ...
                             'difference_count', 0, 'notes', {{'not in the recorded folder'}}); %#ok<AGROW>
    end
  end

  statuses = {files.status};
  r = struct ();
  r.ok = ~any (strcmp (statuses, 'DRIFT') | strcmp (statuses, 'MISSING'));
  r.mode = mode;
  r.requested_mode = requested;
  r.recorded_dir = recorded_dir;
  r.fresh_dir = fresh_dir;
  r.recorded_environment = recorded_env;
  r.fresh_environment = fresh_env;
  r.counts = struct ();
  for s = {'identical', 'within-tolerance', 'DRIFT', 'MISSING', 'not-run', 'extra', 'environment-only'}
    r.counts.(strrep (s{1}, '-', '_')) = sum (strcmp (statuses, s{1}));
  end
  r.files = files;
  r.markdown = markdown (r);
  fprintf ('%s', r.markdown);
  if ~isempty (out_dir)
    if ~exist (out_dir, 'dir'), mkdir (out_dir); end
    write_text (fullfile (out_dir, 'drift.md'), r.markdown);
    write_text (fullfile (out_dir, 'drift.json'), jsonencode (rmfield (r, 'markdown')));
  end
end

% ---- recursive comparison ---------------------------------------------

function st = walk (st, policy, a, b, path, tol)
  if isstruct (a) && isstruct (b)
    if ~isequal (size (a), size (b))
      st = structural (st, path, sprintf ('struct array size %s, fresh %s', dims (a), dims (b)));
      return;
    end
    fa = fieldnames (a); fb = fieldnames (b);
    only_a = setdiff (fa, fb); only_b = setdiff (fb, fa);
    if ~isempty (only_a) || ~isempty (only_b)
      st = structural (st, path, sprintf ('keys only recorded: {%s}; only fresh: {%s}', ...
                                          strjoin (only_a(:)', ', '), strjoin (only_b(:)', ', ')));
    end
    keys = intersect (fa, fb);
    for e = 1:numel (a)
      base = path;
      if numel (a) > 1, base = sprintf ('%s(%d)', path, e); end
      local = tol;
      for s = {'solver', 'Solver'}
        if isfield (a, s{1}) && ischar (a(e).(s{1})) && ~isempty (a(e).(s{1})) ...
           && isempty (regexpi (a(e).(s{1}), policy.fixed_step_solvers, 'once'))
          local = max (local, policy.variable_step_tol);
        end
      end
      for k = 1:numel (keys)
        key = keys{k};
        child = key;
        if ~isempty (base), child = [base '.' key]; end
        if is_volatile (policy, key), continue; end
        if isempty (path) && is_reported (policy, st.file, key)
          if ~isequaln (a(e).(key), b(e).(key))
            st.notes{end+1} = sprintf ('%s differs (reported, not failing): recorded %s, fresh %s', ...
                                       child, short_value (a(e).(key)), short_value (b(e).(key)));
          end
          continue;
        end
        st = walk (st, policy, a(e).(key), b(e).(key), child, local);
      end
    end
  elseif iscell (a) && iscell (b)
    if ~isequal (size (a), size (b))
      st = structural (st, path, sprintf ('cell size %s, fresh %s', dims (a), dims (b)));
      return;
    end
    for e = 1:numel (a)
      st = walk (st, policy, a{e}, b{e}, sprintf ('%s{%d}', path, e), tol);
    end
  elseif ischar (a) && ischar (b)
    na = normalize_text (policy, a); nb = normalize_text (policy, b);
    if ~strcmp (na, nb)
      st = structural (st, path, sprintf ('recorded "%s", fresh "%s"', clip (na), clip (nb)));
    end
  elseif islogical (a) || islogical (b)
    if ~(islogical (a) && islogical (b)) || ~isequal (size (a), size (b)) || ~isequal (a, b)
      st = structural (st, path, sprintf ('recorded %s, fresh %s', short_value (a), short_value (b)));
    end
  elseif isnumeric (a) && isnumeric (b)
    if ~isequal (size (a), size (b))
      st = structural (st, path, sprintf ('size %s, fresh %s', dims (a), dims (b)));
      return;
    end
    if isequaln (a, b), return; end
    leaf = regexp (path, '[A-Za-z_]\w*$', 'match', 'once');
    a = double (a); b = double (b);
    d = abs (b - a);
    same = (a == b) | (isnan (a) & isnan (b));
    d(same) = 0;
    d(~same & (isnan (a) | isnan (b) | isinf (a) | isinf (b))) = Inf;
    allowed = tol(2) + tol(1) * abs (a);
    scaled = d ./ max (allowed, realmin);
    scaled(d == 0) = 0;
    [worst, at] = max (scaled(:));
    st.max_abs = max (st.max_abs, max (d(:)));
    st.max_scaled = max (st.max_scaled, worst);
    flag = strcmp (leaf, 'ok');
    failing = strcmp (st.mode, 'exact') || flag || worst > 1;
    where = index_text (path, size (a), at);
    text = sprintf ('%s: recorded %.17g, fresh %.17g (|d| %.3g, %.3g x tol; %d of %d element(s) differ)', ...
                    where, a(at), b(at), d(at), worst, sum (~same(:)), numel (a));
    if failing
      st.beyond = st.beyond + 1;
      st = listed (st, text);
    else
      st.within = st.within + 1;
    end
  else
    st = structural (st, path, sprintf ('class %s, fresh %s', class (a), class (b)));
  end
end

function st = structural (st, path, text)
  st.structural = st.structural + 1;
  if isempty (path), path = '<root>'; end
  st = listed (st, [path ': ' text]);
end

function st = listed (st, text)
  st.count = st.count + 1;
  if numel (st.diffs) < st.max_listed, st.diffs{end+1} = text; end
end

function yes = is_volatile (policy, key)
  yes = any (strcmp (policy.volatile_keys, key));
  for k = 1:numel (policy.volatile_patterns)
    yes = yes || ~isempty (regexp (key, policy.volatile_patterns{k}, 'once'));
  end
end

function yes = is_reported (policy, file, key)
  yes = any (strcmp (policy.reported(:, 1), file) & strcmp (policy.reported(:, 2), key));
end

function text = normalize_text (policy, text)
  for k = 1:size (policy.normalize, 1)
    text = regexprep (text, policy.normalize{k, 1}, policy.normalize{k, 2});
  end
end

% ---- folder information ------------------------------------------------

function names = json_names (folder)
  listing = dir (fullfile (folder, '*.json'));
  names = sort ({listing.name});
  names = names(~strcmp (names, 'run-manifest.json'));
end

function selected = selected_files (folder)
  % Files the driver was asked to write, from run-manifest.json; 0 when
  % there is no manifest (every recorded file is then expected).
  selected = 0;
  file = fullfile (folder, 'run-manifest.json');
  if ~exist (file, 'file'), return; end
  manifest = jsondecode (fileread (file));
  if ~isfield (manifest, 'producers'), return; end
  p = manifest.producers;
  if iscell (p), p = [p{:}]; end
  selected = {};
  for k = 1:numel (p)
    selected{end+1} = p(k).file; %#ok<AGROW>
  end
end

function env = environment_of (folder)
  % MATLAB version and computer type of a reference folder: from
  % matlab-environment.json, then run-manifest.json, then the benchmark file
  % (the only recorded reference that stores 'computer').
  env = struct ('matlab_version', '', 'computer', '');
  sources = {'matlab-environment.json', 'run-manifest.json', 'simulink-benchmark-reference.json'};
  for k = 1:numel (sources)
    file = fullfile (folder, sources{k});
    if ~exist (file, 'file'), continue; end
    data = jsondecode (fileread (file));
    if isempty (env.matlab_version) && isfield (data, 'matlab_version') && ischar (data.matlab_version)
      env.matlab_version = data.matlab_version;
    end
    if isempty (env.computer) && isfield (data, 'computer') && ischar (data.computer)
      env.computer = data.computer;
    end
  end
end

function text = describe_environment (folder)
  file = fullfile (folder, 'matlab-environment.json');
  if ~exist (file, 'file'), text = 'absent'; return; end
  e = jsondecode (fileread (file));
  parts = {};
  for key = {'matlab_version', 'simulink_version', 'simulink_license_checkout', ...
             'simulation_ok', 'simulation_max_error', 'simulation_message'}
    if isfield (e, key{1}), parts{end+1} = sprintf ('%s=%s', key{1}, short_value (e.(key{1}))); end %#ok<AGROW>
  end
  env = environment_of (folder);
  parts{end+1} = sprintf ('computer=%s', env.computer);
  text = strjoin (parts, ', ');
end

function name = producer_of (data)
  name = '';
  if isstruct (data) && isscalar (data)
    for key = {'producer', 'reference_script', 'driver'}
      if isfield (data, key{1}) && ischar (data.(key{1}))
        name = regexprep (data.(key{1}), '\.m$', '');
        return;
      end
    end
  end
end

% ---- formatting ----------------------------------------------------------

function text = markdown (r)
  lines = {'## Reference drift (live Simulink vs recorded)', '', ...
           sprintf('Mode: **%s** (requested %s). Recorded: %s on %s. Fresh: %s on %s.', ...
                   r.mode, r.requested_mode, blank (r.recorded_environment.matlab_version), ...
                   blank (r.recorded_environment.computer), blank (r.fresh_environment.matlab_version), ...
                   blank (r.fresh_environment.computer)), ''};
  verdict = 'PASS';
  if ~r.ok, verdict = 'FAIL'; end
  c = r.counts;
  lines{end+1} = sprintf ('Result: **%s**: %d identical, %d within tolerance, %d DRIFT, %d MISSING, %d not run, %d extra.', ...
                          verdict, c.identical, c.within_tolerance, c.DRIFT, c.MISSING, c.not_run, c.extra);
  lines{end+1} = '';
  lines{end+1} = '| File | Producer | Status | Max abs | Max scaled | First differences |';
  lines{end+1} = '| --- | --- | --- | --- | --- | --- |';
  for k = 1:numel (r.files)
    f = r.files(k);
    first = '';
    if ~isempty (f.differences)
      first = strjoin (cellfun (@cell_text, f.differences(1:min (3, end)), 'UniformOutput', false), '<br>');
      if f.difference_count > 3, first = sprintf ('%s<br>(%d in all)', first, f.difference_count); end
    elseif ~isempty (f.notes)
      first = strjoin (cellfun (@cell_text, f.notes, 'UniformOutput', false), '<br>');
    end
    max_abs = '-'; max_scaled = '-';
    if any (strcmp (f.status, {'identical', 'within-tolerance', 'DRIFT'}))
      max_abs = number (f.max_abs); max_scaled = number (f.max_scaled);
    end
    lines{end+1} = sprintf ('| %s | %s | %s | %s | %s | %s |', f.file, f.producer, f.status, ...
                            max_abs, max_scaled, first); %#ok<AGROW>
  end
  details = {};
  for k = 1:numel (r.files)
    f = r.files(k);
    if numel (f.differences) > 3 || (~isempty (f.differences) && ~isempty (f.notes))
      details{end+1} = sprintf ('### %s (%s)', f.file, f.status); %#ok<AGROW>
      details{end+1} = '';
      for j = 1:numel (f.differences), details{end+1} = ['- ' f.differences{j}]; end %#ok<AGROW>
      for j = 1:numel (f.notes), details{end+1} = ['- note: ' f.notes{j}]; end %#ok<AGROW>
      details{end+1} = '';
    end
  end
  if ~isempty (details)
    lines = [lines, {'', '### Differences (first 25 per file)', ''}, details];
  end
  lines{end+1} = '';
  text = sprintf ('%s\n', lines{:});
end

function text = cell_text (text)
  text = strrep (strrep (text, '|', '\|'), sprintf ('\n'), ' ');
end

function text = number (x)
  if x == 0, text = '0'; else, text = sprintf ('%.3g', x); end
end

function text = blank (text)
  if isempty (text), text = '(unknown)'; end
end

function text = dims (x)
  text = sprintf ('%dx', size (x));
  text = text(1:end-1);
end

function text = index_text (path, sz, at)
  if prod (sz) == 1
    text = path;
  elseif numel (sz) == 2 && min (sz) == 1
    text = sprintf ('%s(%d)', path, at);
  else
    sub = cell (1, numel (sz));
    [sub{:}] = ind2sub (sz, at);
    text = sprintf ('%s(%s)', path, strjoin (cellfun (@num2str, sub, 'UniformOutput', false), ','));
  end
end

function text = short_value (x)
  if ischar (x)
    text = ['"' clip(x) '"'];
  elseif (isnumeric (x) || islogical (x)) && numel (x) <= 6
    text = mat2str (double (x), 17);
  elseif isnumeric (x) || islogical (x)
    text = sprintf ('<%s %s>', dims (x), class (x));
  elseif isstruct (x) && isscalar (x)
    text = sprintf ('{%s}', strjoin (fieldnames (x)', ', '));
  else
    text = sprintf ('<%s %s>', dims (x), class (x));
  end
end

function text = clip (text)
  text = regexprep (text, '\s+', ' ');
  if numel (text) > 120, text = [text(1:117) '...']; end
end

function write_text (file, text)
  fid = fopen (file, 'w');
  if fid < 0
    error ('ob_reference_drift:cannotWrite', 'ob_reference_drift: cannot write %s', file);
  end
  fprintf (fid, '%s', text);
  fclose (fid);
end
