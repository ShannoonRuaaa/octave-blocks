function run_reference_producers (outdir, scratch, names)
  % Rerun the MATLAB/Simulink reference producers of tests/reference into a
  % fresh folder.  MATLAB only (R2026b with Simulink; reference_ob_dde.m needs
  % MATLAB alone):
  %   run_reference_producers (outdir, scratch)
  %   run_reference_producers (outdir, scratch, names)
  % outdir   absolute folder for the JSON files, created if missing; each
  %          producer writes the file name it is recorded under in
  %          tests/reference.
  % scratch  absolute working folder for slprj/, compiled MATLAB Function
  %          code and the Simulink cache and code generation folders.  The
  %          driver changes to it and restores the current folder and
  %          Simulink.fileGenControl when it returns.
  % names    optional cellstr, or a comma- or space-separated string, of
  %          producer names (reference_ob_*); empty runs every producer.
  % Each producer runs inside try/catch and is timed.  outdir/run-manifest.json
  % records the MATLAB and Simulink versions, the computer, the selected C
  % compiler, whether a Simulink license is available
  % (simulink_license), GITHUB_SHA/GITHUB_RUN_ID, the files selected and,
  % per producer, name, file, ok, seconds and message.  It is written
  % before the first producer (complete false) and rewritten after each
  % one, so a run that stops early still leaves a manifest; complete is
  % true at the end.  If any producer threw, the driver then raises
  % run_reference_producers:failed, so matlab -batch exits nonzero; the
  % other producers' files are kept, and tests/ob_reference_drift.m
  % reports the failed producer's file as FAILED.  The
  % driver does not judge the ok fields inside a reference file (some cases
  % record a rejection on purpose); tests/ob_reference_drift.m compares the
  % files with the recorded ones.  The Simulink accuracy workflow
  % (.github/workflows/simulink-accuracy.yml) calls it; see
  % doc/REFERENCE_EVIDENCE.md.  Fresh files are evidence; they are never
  % committed automatically.
  if exist ('OCTAVE_VERSION', 'builtin')
    error ('run_reference_producers:matlabOnly', ...
           'run_reference_producers: run this driver in MATLAB with Simulink');
  end
  if nargin < 2
    error ('run_reference_producers:usage', 'usage: run_reference_producers (outdir, scratch, names)');
  end
  if nargin < 3, names = {}; end
  table = producer_table ();
  selected = select_producers (table, names);

  here = fileparts (mfilename ('fullpath'));
  root = fileparts (fileparts (here));
  if ~exist (outdir, 'dir'), mkdir (outdir); end
  if ~exist (scratch, 'dir'), mkdir (scratch); end
  outdir = absolute_folder (outdir);
  scratch = absolute_folder (scratch);

  % Path, current folder and Simulink file generation settings are restored
  % on return (also after an error).
  saved_path = path ();
  saved_folder = pwd ();
  restore_path = onCleanup (@() path (saved_path)); %#ok<NASGU>
  addpath (here);
  addpath (fullfile (root, 'tests', 'benchmarks'));
  cd (scratch);
  restore_folder = onCleanup (@() cd (saved_folder)); %#ok<NASGU>
  load_system ('simulink');
  saved_config = Simulink.fileGenControl ('getConfig');
  restore_config = onCleanup (@() Simulink.fileGenControl ('setConfig', 'config', saved_config)); %#ok<NASGU>
  Simulink.fileGenControl ('set', 'CacheFolder', scratch, 'CodeGenFolder', scratch, 'createDir', true);

  compiler = ensure_c_compiler ();
  details = ver ('simulink');
  licensed = false;
  try
    licensed = logical (license ('test', 'Simulink'));
  catch
  end
  manifest = struct ('driver', 'run_reference_producers.m', ...
                     'matlab_version', version, ...
                     'simulink_version', '', ...
                     'computer', computer, ...
                     'c_compiler', compiler, ...
                     'simulink_license', licensed, ...
                     'github_sha', getenv ('GITHUB_SHA'), ...
                     'github_run_id', getenv ('GITHUB_RUN_ID'), ...
                     'outdir', outdir, 'scratch', scratch, ...
                     'started_utc', utc_now (), ...
                     'selected', {{table(selected).file}}, ...
                     'complete', false);
  if ~isempty (details)
    manifest.simulink_version = [details(1).Version ' ' details(1).Release];
  end
  fprintf ('run_reference_producers: MATLAB %s, Simulink %s, %s, C compiler "%s", Simulink license %d\n', ...
           manifest.matlab_version, manifest.simulink_version, manifest.computer, compiler, licensed);
  fprintf ('run_reference_producers: writing %d reference file(s) to %s\n', numel (selected), outdir);

  results = struct ('name', {}, 'file', {}, 'ok', {}, 'seconds', {}, 'message', {});
  manifest.producers = results;
  write_manifest (outdir, manifest);
  for k = 1:numel (selected)
    entry = table(selected(k));
    target = fullfile (outdir, entry.file);
    if exist (target, 'file'), delete (target); end
    fprintf ('[%2d/%2d] %-40s ...\n', k, numel (selected), entry.name);
    started = tic;
    ok = true; message = '';
    try
      feval (entry.name, target, entry.args{:});
      bdclose ('all');
      if ~exist (target, 'file')
        ok = false; message = 'the producer returned without writing its file';
      end
    catch err
      ok = false;
      message = err.message;
      if ~isempty (err.identifier), message = [err.identifier ': ' message]; end
      try, bdclose ('all'); catch, end %#ok<NOCOM>
    end
    seconds = toc (started);
    results(end+1) = struct ('name', entry.name, 'file', entry.file, 'ok', ok, ...
                             'seconds', seconds, 'message', message); %#ok<AGROW>
    status = 'ok';
    if ~ok, status = ['FAILED: ' message]; end
    fprintf ('[%2d/%2d] %-40s %8.1f s  %s\n', k, numel (selected), entry.name, seconds, status);
    cd (scratch);     % a producer that changed folder must not affect the next
    manifest.producers = results;
    write_manifest (outdir, manifest);
  end

  manifest.finished_utc = utc_now ();
  manifest.producers = results;
  manifest.complete = true;
  write_manifest (outdir, manifest);
  failed = results(~[results.ok]);
  fprintf ('run_reference_producers: %d of %d producer(s) succeeded; manifest %s\n', ...
           numel (results) - numel (failed), numel (results), fullfile (outdir, 'run-manifest.json'));
  if ~isempty (failed)
    error ('run_reference_producers:failed', 'run_reference_producers: %d producer(s) failed: %s', ...
           numel (failed), strjoin ({failed.name}, ', '));
  end
end

function write_manifest (outdir, manifest)
  file = fullfile (outdir, 'run-manifest.json');
  fid = fopen (file, 'w');
  if fid < 0
    error ('run_reference_producers:cannotWrite', 'run_reference_producers: cannot write %s', file);
  end
  fprintf (fid, '%s', jsonencode (manifest, 'PrettyPrint', true));
  fclose (fid);
end

function table = producer_table ()
  % Every producer of tests/reference and the file name it is recorded under.
  % reference_ob_reset_* are helpers that return traces (no JSON) and are
  % not listed, nor is ob_edge_case_models.m (the shared edge-case builder
  % reference_ob_simulink_edge_cases runs).  args are the documented default
  % arguments after the file.
  rows = {
    'reference_ob_environment',              'matlab-environment.json',                     {}
    'reference_ob_matlab_numeric',           'matlab-numeric-reference.json',               {}
    'reference_ob_dde',                      'matlab-dde-reference.json',                   {}
    'reference_ob_conditional',              'simulink-conditional-reference.json',         {}
    'reference_ob_combined',                 'simulink-combined-reference.json',            {}
    'reference_ob_nested_reset',             'simulink-nested-reset-reference.json',        {}
    'reference_ob_conditional_probes',       'simulink-conditional-probes-reference.json',  {}
    'reference_ob_conditional_outputs',      'simulink-conditional-outputs-reference.json', {}
    'reference_ob_simulink_continuous',      'simulink-continuous-reference.json',          {}
    'reference_ob_simulink_multioutput',     'simulink-multioutput-reference.json',         {}
    'reference_ob_simulink_inner_clocks',    'simulink-inner-clocks-reference.json',        {}
    'reference_ob_simulink_delay_integrator','simulink-delay-integrator-reference.json',    {}
    'reference_ob_simulink_api',             'simulink-api-reference.json',                 {}
    'reference_ob_nonlinear_builders',       'simulink-nonlinear-builders-reference.json',  {}
    'reference_ob_routing_builders',         'simulink-routing-builders-reference.json',    {}
    'reference_ob_analysis',                 'simulink-analysis-reference.json',            {}
    'reference_ob_simulink_benchmarks',      'simulink-benchmark-reference.json',           {7}
    'reference_ob_simulink_edge_cases',      'simulink-edge-cases-reference.json',          {}
  };
  table = struct ('name', rows(:, 1)', 'file', rows(:, 2)', 'args', rows(:, 3)');
end

function selected = select_producers (table, names)
  if ischar (names) || (isstring (names) && isscalar (names))
    names = regexp (strtrim (char (names)), '[,\s]+', 'split');
  end
  names = cellstr (names);
  names = names(~cellfun (@isempty, names));
  if isempty (names)
    selected = 1:numel (table);
    return;
  end
  known = {table.name};
  selected = zeros (1, 0);
  for k = 1:numel (names)
    index = find (strcmp (known, names{k}), 1);
    if isempty (index)
      error ('run_reference_producers:unknownProducer', ...
             'run_reference_producers: unknown producer "%s"; known: %s', names{k}, strjoin (known, ', '));
    end
    if ~any (selected == index), selected(end+1) = index; end %#ok<AGROW>
  end
end

function compiler = ensure_c_compiler ()
  % The MATLAB Function cases of reference_ob_simulink_multioutput compile C.
  % When no C compiler is selected (a fresh Linux runner), select the default
  % one quietly; the manifest records what was used.
  compiler = selected_compiler ();
  if isempty (compiler)
    try
      evalc ('mex -setup C');
    catch
    end
    compiler = selected_compiler ();
  end
end

function name = selected_compiler ()
  name = '';
  try
    c = mex.getCompilerConfigurations ('C', 'Selected');
    if ~isempty (c), name = c(1).Name; end
  catch
  end
end

function folder = absolute_folder (folder)
  previous = pwd ();
  cd (folder);
  folder = pwd ();
  cd (previous);
end

function text = utc_now ()
  text = char (datetime ('now', 'TimeZone', 'UTC', 'Format', 'yyyy-MM-dd''T''HH:mm:ss''Z'''));
end
