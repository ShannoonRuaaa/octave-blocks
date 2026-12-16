function report = ob_accuracy_report (out_dir, recorded_acc_dir, fresh_acc_dir, drift_json, gate_summaries)
  % Accuracy report of the Simulink accuracy workflow: per-case accuracy
  % logs of the reference suites run against the recorded and against the
  % fresh (live Simulink) references, the reference drift and the stage
  % results, as accuracy.md (for $GITHUB_STEP_SUMMARY) and accuracy.json.
  %   report = ob_accuracy_report (out_dir, recorded_acc_dir, fresh_acc_dir, ...
  %                                drift_json, gate_summaries)
  % out_dir           folder for accuracy.md and accuracy.json (created;
  %                   empty writes nothing);
  % recorded_acc_dir  OB_ACCURACY_LOG folder of the run against the recorded
  %                   references (*.tsv written by tests/ob_test_accuracy.m);
  % fresh_acc_dir     the same for the run against the fresh references;
  % drift_json        drift.json of tests/ob_reference_drift.m;
  % gate_summaries    {recorded summary.txt, fresh summary.txt} of
  %                   tests/run-tests-linux.sh (a char names only the first).
  % Any input may be missing or empty: the report says 'not available' and
  % goes on.  It is a report: it never fails on content (unreadable files
  % become notes).  'accuracy moved' flags a case whose fresh err/tol is
  % more than 10 times its recorded err/tol (and at least 1 % of its
  % tolerance), a documented difference whose gap grew or shrank more than
  % 10 times or disappeared, a case whose kind changed or that is logged in
  % one run only, a suite that logged under half of its recorded cases in
  % the fresh run (one row, 'aborted?', instead of one per case), and a
  % stage that passes against the recorded references but fails against
  % the fresh ones.  A case the recorded run logged as pending with no
  % measurement (no reference to compare with, as for a reference file
  % that only the fresh run has) is counted as first compared, not moved.
  % The stage cells name the stage, whose result covers every suite in it.
  % See doc/VALIDATION.md, "Reading the accuracy report".

  % ---- Suites, the reference files they read and their stage
  % ---- (tests/run-reference-accuracy.sh; doc/REFERENCE_EVIDENCE.md).
  suites = {
    'test_ob_simulink_conditional', {'simulink-conditional-reference.json', 'simulink-combined-reference.json', ...
                                     'simulink-nested-reset-reference.json', ...
                                     'simulink-conditional-probes-reference.json'}, 'reference-conditional'
    'test_ob_continuous_controls', {'simulink-conditional-probes-reference.json'}, 'events'
    'test_ob_simulink_extended', {'simulink-continuous-reference.json', 'simulink-multioutput-reference.json', ...
                                  'simulink-inner-clocks-reference.json', ...
                                  'simulink-conditional-outputs-reference.json'}, 'reference-extended'
    'test_ob_simulink_delay_integrator', {'simulink-delay-integrator-reference.json'}, 'api'
    'test_ob_simulink_api_reference', {'simulink-api-reference.json', 'simulink-conditional-probes-reference.json', ...
                                       'simulink-conditional-outputs-reference.json'}, 'api'
    'test_ob_nonlinear_builders', {'simulink-nonlinear-builders-reference.json'}, 'builders'
    'test_ob_routing_builders', {'simulink-routing-builders-reference.json'}, 'builders'
    'test_ob_analysis', {'simulink-analysis-reference.json'}, 'systems'
    'test_ob_simulink_benchmarks', {'simulink-benchmark-reference.json'}, 'reference-benchmarks'
    'test_ob_delay_matlab', {'matlab-dde-reference.json'}, 'systems'
    'test_ob_matlab_numeric', {'matlab-numeric-reference.json'}, 'systems'
    'test_ob_simulink_edge_cases', {'simulink-edge-cases-reference.json'}, 'reference-edge'
    'test_ob_simulink_edge_cases:analytic', {}, 'reference-edge'
  };
  kinds = {'match', 'documented', 'error-parity', 'pending', 'info'};
  moved_factor = 10;            % fresh err/tol above 10x the recorded one ...
  moved_floor = 0.01;           % ... and above 1 % of the tolerance
  aborted_fraction = 0.5;       % fresh case count below half the recorded one
  % --------------------------------------------------------------------

  if nargin < 1, out_dir = ''; end
  if nargin < 2, recorded_acc_dir = ''; end
  if nargin < 3, fresh_acc_dir = ''; end
  if nargin < 4, drift_json = ''; end
  if nargin < 5, gate_summaries = {}; end
  if ischar (gate_summaries), gate_summaries = {gate_summaries}; end
  if numel (gate_summaries) < 2, gate_summaries{2} = ''; end

  notes = {};
  [rec, notes] = read_log (recorded_acc_dir, 'recorded', notes);
  [fre, notes] = read_log (fresh_acc_dir, 'fresh', notes);
  [drift, notes] = read_drift (drift_json, notes);
  [stage_rec, notes] = read_summary (gate_summaries{1}, 'recorded', notes);
  [stage_fre, notes] = read_summary (gate_summaries{2}, 'fresh', notes);

  % Suites: the table first, then any other suite found in a log.
  names = suites(:, 1)';
  extra = setdiff (unique ([{rec.rows.suite}, {fre.rows.suite}]), names);
  for k = 1:numel (extra)
    suites(end+1, :) = {extra{k}, {}, ''}; %#ok<AGROW>
  end

  report = struct ();
  report.inputs = struct ('recorded_log', input_info (recorded_acc_dir, rec.available, numel (rec.files)), ...
                          'fresh_log', input_info (fresh_acc_dir, fre.available, numel (fre.files)), ...
                          'drift', input_info (drift_json, drift.available, double (drift.available)), ...
                          'recorded_summary', input_info (gate_summaries{1}, stage_rec.available, numel (stage_rec.names)), ...
                          'fresh_summary', input_info (gate_summaries{2}, stage_fre.available, numel (stage_fre.names)));
  rows = struct ('suite', {}, 'files', {}, 'stage', {}, 'recorded', {}, 'fresh', {}, ...
                 'stage_recorded', {}, 'stage_fresh', {}, 'aborted', {}, 'first_compared', {});
  for k = 1:size (suites, 1)
    r = suite_stats (rec, suites{k, 1}, kinds);
    f = suite_stats (fre, suites{k, 1}, kinds);
    aborted = r.available && f.available && r.cases >= 2 && f.cases < aborted_fraction * r.cases;
    rows(end+1) = struct ('suite', suites{k, 1}, 'files', {suites{k, 2}}, 'stage', suites{k, 3}, ...
                          'recorded', r, 'fresh', f, ...
                          'stage_recorded', stage_result (stage_rec, suites{k, 3}), ...
                          'stage_fresh', stage_result (stage_fre, suites{k, 3}), ...
                          'aborted', aborted, 'first_compared', 0); %#ok<AGROW>
  end
  aborted_suites = {rows([rows.aborted]).suite};
  report.totals = struct ('recorded', totals_of (rec, kinds), 'fresh', totals_of (fre, kinds));

  % Accuracy moved: per case, then per stage.
  moved = struct ('suite', {}, 'id', {}, 'recorded_ratio', {}, 'fresh_ratio', {}, 'reason', {});
  if rec.available && fre.available
    fresh_keys = strcat ({fre.rows.suite}, '|', {fre.rows.id});
    for k = 1:numel (rec.rows)
      r = rec.rows(k);
      j = find (strcmp (fresh_keys, [r.suite '|' r.id]), 1);
      if isempty (j)
        if ~any (strcmp (aborted_suites, r.suite))
          moved(end+1) = struct ('suite', r.suite, 'id', r.id, 'recorded_ratio', r.ratio, ...
                                 'fresh_ratio', NaN, 'reason', 'logged in the recorded run only'); %#ok<AGROW>
        end
        continue;
      end
      f = fre.rows(j);
      if strcmp (r.kind, 'pending') && isnan (r.err) && ~strcmp (f.kind, 'pending')
        % Nothing was measured in the recorded run: a first comparison.
        index = find (strcmp ({rows.suite}, r.suite), 1);
        rows(index).first_compared = rows(index).first_compared + 1;
        continue;
      end
      if strcmp (r.kind, 'match') && strcmp (f.kind, 'match') && ~(f.ratio <= moved_factor * r.ratio) ...
         && ~(f.ratio <= moved_floor)
        moved(end+1) = struct ('suite', r.suite, 'id', r.id, 'recorded_ratio', r.ratio, ...
                               'fresh_ratio', f.ratio, 'reason', sprintf ('err/tol grew more than %dx', moved_factor)); %#ok<AGROW>
      elseif strcmp (r.kind, 'documented') && strcmp (f.kind, 'documented') ...
             && ~isempty (documented_moved (r.err, f.err, moved_factor))
        moved(end+1) = struct ('suite', r.suite, 'id', r.id, 'recorded_ratio', NaN, 'fresh_ratio', NaN, ...
                               'reason', sprintf ('%s (gap %s recorded, %s fresh)', ...
                                                  documented_moved (r.err, f.err, moved_factor), ...
                                                  number (r.err), number (f.err))); %#ok<AGROW>
      elseif ~strcmp (r.kind, f.kind)
        moved(end+1) = struct ('suite', r.suite, 'id', r.id, 'recorded_ratio', r.ratio, ...
                               'fresh_ratio', f.ratio, 'reason', sprintf ('kind %s became %s', r.kind, f.kind)); %#ok<AGROW>
      end
    end
    recorded_keys = strcat ({rec.rows.suite}, '|', {rec.rows.id});
    for k = 1:numel (fre.rows)
      f = fre.rows(k);
      if ~any (strcmp (recorded_keys, [f.suite '|' f.id]))
        moved(end+1) = struct ('suite', f.suite, 'id', f.id, 'recorded_ratio', NaN, ...
                               'fresh_ratio', f.ratio, 'reason', 'logged in the fresh run only'); %#ok<AGROW>
      end
    end
    for k = find ([rows.aborted])
      moved(end+1) = struct ('suite', rows(k).suite, 'id', '', 'recorded_ratio', NaN, 'fresh_ratio', NaN, ...
                             'reason', sprintf (['aborted? %d of %d recorded cases logged in the fresh run ' ...
                                                 '(%s); read its log'], rows(k).fresh.cases, ...
                                                rows(k).recorded.cases, rows(k).stage_fresh)); %#ok<AGROW>
    end
  end
  report.suites = rows;
  for k = 1:numel (stage_rec.names)
    j = find (strcmp (stage_fre.names, stage_rec.names{k}), 1);
    if stage_rec.codes(k) == 0 && ~isempty (j) && stage_fre.codes(j) ~= 0
      moved(end+1) = struct ('suite', ['stage ' stage_rec.names{k}], 'id', '', 'recorded_ratio', NaN, ...
                             'fresh_ratio', NaN, 'reason', sprintf ('passes recorded, fails fresh (exit %d)', ...
                                                                    stage_fre.codes(j))); %#ok<AGROW>
    end
  end
  report.moved = moved;

  % Over tolerance (a failing match) in either run.
  over = struct ('run', {}, 'suite', {}, 'id', {}, 'err', {}, 'tol', {}, 'note', {});
  runs = {'recorded', rec; 'fresh', fre};
  for q = 1:2
    data = runs{q, 2};
    for k = 1:numel (data.rows)
      r = data.rows(k);
      if strcmp (r.kind, 'match') && ~(r.ratio <= 1)
        over(end+1) = struct ('run', runs{q, 1}, 'suite', r.suite, 'id', r.id, 'err', r.err, ...
                              'tol', r.tol, 'note', r.note); %#ok<AGROW>
      end
    end
  end
  report.over_tolerance = over;

  % Documented disagreements (and pending entries): the fresh run when
  % there is one, otherwise the recorded run.
  source = fre; source_name = 'fresh';
  if ~fre.available, source = rec; source_name = 'recorded'; end
  documented = struct ('suite', {}, 'id', {}, 'kind', {}, 'err', {}, 'note', {});
  for k = 1:numel (source.rows)
    r = source.rows(k);
    if any (strcmp (r.kind, {'documented', 'pending'}))
      documented(end+1) = struct ('suite', r.suite, 'id', r.id, 'kind', r.kind, 'err', r.err, 'note', r.note); %#ok<AGROW>
    end
  end
  report.documented = documented;
  report.documented_run = source_name;
  report.drift = rmfield (drift, 'data');
  report.notes = notes;
  report.ok_note = 'a report: it never fails; read moved, over_tolerance and the stage results';
  report.markdown = markdown (report);

  fprintf ('%s', report.markdown);
  if ~isempty (out_dir)
    try
      if ~exist (out_dir, 'dir'), mkdir (out_dir); end
      write_text (fullfile (out_dir, 'accuracy.md'), report.markdown);
      write_text (fullfile (out_dir, 'accuracy.json'), jsonencode (rmfield (report, 'markdown')));
    catch failure
      warning ('ob_accuracy_report:cannotWrite', 'ob_accuracy_report: %s', failure.message);
    end
  end
end

% ---- inputs ----------------------------------------------------------------

function reason = documented_moved (recorded, fresh, factor)
  % A documented difference (err = measured gap) that grew or shrank more
  % than factor times, or disappeared.
  reason = '';
  if isnan (recorded) || isnan (fresh), return; end
  if recorded > 0 && fresh == 0
    reason = 'documented gap disappeared (now 0)';
  elseif recorded == 0 && fresh > 0
    reason = 'documented gap appeared (was 0)';
  elseif recorded > 0 && fresh > factor * recorded
    reason = sprintf ('documented gap grew more than %dx', factor);
  elseif recorded > 0 && fresh < recorded / factor
    reason = sprintf ('documented gap shrank more than %dx', factor);
  end
end

function [data, notes] = read_log (folder, label, notes)
  data = struct ('available', false, 'files', {{}}, ...
                 'rows', struct ('suite', {}, 'id', {}, 'kind', {}, 'err', {}, 'tol', {}, 'ratio', {}, 'note', {}));
  if isempty (folder) || ~exist (folder, 'dir')
    notes{end+1} = sprintf ('%s accuracy log: not available (%s)', label, blank (folder));
    return;
  end
  listing = dir (fullfile (folder, '*.tsv'));
  names = sort ({listing.name});
  data.available = true;
  data.files = names;
  if isempty (names)
    notes{end+1} = sprintf ('%s accuracy log: no .tsv files in %s', label, folder);
  end
  rows = data.rows;
  for k = 1:numel (names)
    try
      text = fileread (fullfile (folder, names{k}));
    catch failure
      notes{end+1} = sprintf ('%s: cannot read %s: %s', label, names{k}, failure.message); %#ok<AGROW>
      continue;
    end
    lines = regexp (text, '\r?\n', 'split');
    for n = 1:numel (lines)
      if isempty (lines{n}), continue; end
      cells = regexp (lines{n}, '\t', 'split');
      if numel (cells) < 5
        notes{end+1} = sprintf ('%s: %s line %d has %d columns, expected 6', label, names{k}, n, numel (cells)); %#ok<AGROW>
        continue;
      end
      if numel (cells) < 6, cells{6} = ''; end
      err = str2double (cells{4}); tol = str2double (cells{5});
      rows(end+1) = struct ('suite', cells{1}, 'id', cells{2}, 'kind', cells{3}, 'err', err, 'tol', tol, ...
                            'ratio', ratio_of (cells{3}, err, tol), 'note', strjoin (cells(6:end), ' ')); %#ok<AGROW>
    end
  end
  % A case logged more than once in a suite (a repeated label) gets #2, #3
  % in log order, so the recorded and fresh runs pair them the same way.
  keys = strcat ({rows.suite}, '|', {rows.id});
  for k = 2:numel (rows)
    count = sum (strcmp (keys(1:k-1), keys{k}));
    if count > 0, rows(k).id = sprintf ('%s #%d', rows(k).id, count + 1); end
  end
  data.rows = rows;
end

function value = ratio_of (kind, err, tol)
  % err/tol of an asserted match (0/0 = 0; err > 0 with tol 0 = Inf).
  value = NaN;
  if ~strcmp (kind, 'match') || isnan (err), return; end
  if isnan (tol), return; end
  if tol == 0
    if err == 0, value = 0; else, value = Inf; end
  else
    value = err / tol;
  end
end

function [drift, notes] = read_drift (file, notes)
  drift = struct ('available', false, 'ok', [], 'mode', '', 'counts', struct (), 'files', ...
                  struct ('file', {}, 'producer', {}, 'status', {}, 'max_abs', {}, 'max_scaled', {}), 'data', []);
  if isempty (file) || ~exist (file, 'file')
    notes{end+1} = sprintf ('drift.json: not available (%s)', blank (file));
    return;
  end
  try
    data = jsondecode (fileread (file));
    drift.data = data;
    drift.ok = logical (data.ok);
    drift.mode = data.mode;
    if isfield (data, 'counts'), drift.counts = data.counts; end
    files = data.files;
    if iscell (files), files = [files{:}]; end
    for k = 1:numel (files)
      f = files(k);
      drift.files(end+1) = struct ('file', f.file, 'producer', f.producer, 'status', f.status, ...
                                   'max_abs', f.max_abs, 'max_scaled', f.max_scaled);
    end
    drift.available = true;
  catch failure
    notes{end+1} = sprintf ('drift.json: unreadable (%s)', failure.message);
  end
end

function [stages, notes] = read_summary (file, label, notes)
  % summary.txt of tests/run-tests-linux.sh: "<stage> exit=<code> seconds=<s>".
  stages = struct ('available', false, 'names', {{}}, 'codes', [], 'seconds', []);
  if isempty (file) || ~exist (file, 'file')
    notes{end+1} = sprintf ('%s gate summary: not available (%s)', label, blank (file));
    return;
  end
  try
    lines = regexp (fileread (file), '\r?\n', 'split');
    for n = 1:numel (lines)
      t = regexp (lines{n}, '^(\S+)\s+exit=(\d+)(?:\s+seconds=(\d+))?', 'tokens', 'once');
      if isempty (t), continue; end
      stages.names{end+1} = t{1};
      stages.codes(end+1) = str2double (t{2});
      if numel (t) > 2 && ~isempty (t{3}), stages.seconds(end+1) = str2double (t{3});
      else, stages.seconds(end+1) = NaN; end
    end
    stages.available = true;
  catch failure
    notes{end+1} = sprintf ('%s gate summary: unreadable (%s)', label, failure.message);
  end
end

function info = input_info (path, available, count)
  info = struct ('path', path, 'available', logical (available), 'count', count);
end

% ---- statistics ------------------------------------------------------------

function s = suite_stats (data, suite, kinds)
  s = struct ('available', data.available, 'cases', 0, 'match', 0, 'documented', 0, 'error_parity', 0, ...
              'pending', 0, 'info', 0, 'over_tolerance', 0, 'max_err', NaN, 'max_ratio', NaN, 'worst_id', '');
  if ~data.available, return; end
  rows = data.rows(strcmp ({data.rows.suite}, suite));
  s.cases = numel (rows);
  for k = 1:numel (kinds)
    s.(strrep (kinds{k}, '-', '_')) = sum (strcmp ({rows.kind}, kinds{k}));
  end
  matches = rows(strcmp ({rows.kind}, 'match'));
  if ~isempty (matches)
    errs = [matches.err];
    if any (~isnan (errs)), s.max_err = max (errs(~isnan (errs))); end
    ratios = [matches.ratio];
    s.over_tolerance = sum (~(ratios <= 1) & ~isnan (ratios));
    if any (~isnan (ratios))
      [s.max_ratio, at] = max (ratios(~isnan (ratios)));
      ids = {matches(~isnan (ratios)).id};
      s.worst_id = ids{at};
    end
  end
end

function t = totals_of (data, kinds)
  t = struct ('available', data.available, 'cases', numel (data.rows));
  for k = 1:numel (kinds)
    t.(strrep (kinds{k}, '-', '_')) = sum (strcmp ({data.rows.kind}, kinds{k}));
  end
  ratios = [data.rows(strcmp ({data.rows.kind}, 'match')).ratio];
  t.over_tolerance = sum (~(ratios <= 1) & ~isnan (ratios));
end

function text = stage_result (stages, name)
  if ~stages.available, text = 'not available'; return; end
  if isempty (name), text = '-'; return; end
  j = find (strcmp (stages.names, name), 1);
  if isempty (j), text = 'not run'; return; end
  if stages.codes(j) == 0, text = 'pass'; else, text = sprintf ('FAIL (exit %d)', stages.codes(j)); end
  if ~isnan (stages.seconds(j)), text = sprintf ('%s, %d s', text, stages.seconds(j)); end
  % The result is the stage's (every suite in it shares it).
  text = [name ': ' text];
end

% ---- Markdown --------------------------------------------------------------

function text = markdown (report)
  L = {'## Simulink accuracy report', ''};
  in = report.inputs;
  L{end+1} = sprintf ('Inputs: recorded log %s; fresh log %s; drift.json %s; gate summaries: recorded %s, fresh %s.', ...
                      available (in.recorded_log, 'file'), available (in.fresh_log, 'file'), ...
                      available (in.drift, ''), available (in.recorded_summary, 'stage'), ...
                      available (in.fresh_summary, 'stage'));
  L{end+1} = '';
  if report.drift.available
    if report.drift.ok, d = 'PASS'; else, d = 'FAIL'; end
    d = sprintf ('%s (%s)', d, report.drift.mode);
  else
    d = 'not available';
  end
  L{end+1} = sprintf ('Summary: **%d accuracy moved**, %d over tolerance; drift %s.', ...
                      numel (report.moved), numel (report.over_tolerance), d);
  L{end+1} = '';
  L{end+1} = ['Cells show one value when the two runs agree, otherwise recorded / fresh. ' ...
              'Max err and err/tol are over the asserted (match) cases, in the measure each suite asserts ' ...
              '(absolute or scaled). The stage columns give the result of the whole stage, which runs ' ...
              'several suites; "aborted?" marks a suite that logged under half of its recorded cases in ' ...
              'the fresh run (it probably stopped at a failed assertion: read the stage log).'];
  L{end+1} = '';
  L{end+1} = ['| Suite | Reference file(s) | Cases | Match | Documented | Error parity | Pending | ' ...
              'Max abs err | Max err/tol (worst case id) | Stage result recorded | Stage result fresh |'];
  L{end+1} = '| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |';
  for k = 1:numel (report.suites)
    s = report.suites(k);
    r = s.recorded; f = s.fresh;
    files = strjoin (regexprep (s.files, '-reference\.json$|\.json$', ''), '<br>');
    if isempty (files), files = '-'; end
    worst = pair (ratio_text (r.max_ratio, r.worst_id), ratio_text (f.max_ratio, f.worst_id), r, f);
    cases = pair (r.cases, f.cases, r, f);
    if s.aborted, cases = [cases ' (aborted?)']; end
    if s.first_compared > 0, cases = sprintf ('%s (%d first compared)', cases, s.first_compared); end
    L{end+1} = sprintf ('| %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |', s.suite, files, ...
                        cases, pair (r.match, f.match, r, f), ...
                        pair (r.documented, f.documented, r, f), pair (r.error_parity, f.error_parity, r, f), ...
                        pair (r.pending, f.pending, r, f), pair (number (r.max_err), number (f.max_err), r, f), ...
                        worst, s.stage_recorded, s.stage_fresh); %#ok<AGROW>
  end
  L{end+1} = '';

  L{end+1} = '### Accuracy moved';
  L{end+1} = '';
  if isempty (report.moved)
    L{end+1} = 'None.';
  else
    L{end+1} = '| Suite | Case | err/tol recorded | err/tol fresh | Reason |';
    L{end+1} = '| --- | --- | --- | --- | --- |';
    for k = 1:numel (report.moved)
      m = report.moved(k);
      L{end+1} = sprintf ('| %s | %s | %s | %s | %s |', m.suite, cell_text (m.id), number (m.recorded_ratio), ...
                          number (m.fresh_ratio), m.reason); %#ok<AGROW>
    end
  end
  L{end+1} = '';
  if ~isempty (report.over_tolerance)
    L{end+1} = '### Over tolerance (failing asserted cases)';
    L{end+1} = '';
    L{end+1} = '| Run | Suite | Case | Error | Tolerance | Note |';
    L{end+1} = '| --- | --- | --- | --- | --- | --- |';
    for k = 1:numel (report.over_tolerance)
      o = report.over_tolerance(k);
      L{end+1} = sprintf ('| %s | %s | %s | %s | %s | %s |', o.run, o.suite, cell_text (o.id), number (o.err), ...
                          number (o.tol), cell_text (clip (o.note))); %#ok<AGROW>
    end
    L{end+1} = '';
  end

  L{end+1} = '### Reference drift';
  L{end+1} = '';
  if ~report.drift.available
    L{end+1} = 'drift.json: not available.';
  else
    c = report.drift.counts;
    L{end+1} = sprintf ('Mode %s: %s.', report.drift.mode, counts_text (c));
    L{end+1} = '';
    L{end+1} = '| File | Producer | Status | Max abs | Max scaled |';
    L{end+1} = '| --- | --- | --- | --- | --- |';
    for k = 1:numel (report.drift.files)
      f = report.drift.files(k);
      L{end+1} = sprintf ('| %s | %s | %s | %s | %s |', f.file, f.producer, f.status, ...
                          number (f.max_abs), number (f.max_scaled)); %#ok<AGROW>
    end
  end
  L{end+1} = '';

  L{end+1} = sprintf ('### Documented disagreements (%s run)', report.documented_run);
  L{end+1} = '';
  if isempty (report.documented)
    L{end+1} = 'None logged.';
  else
    L{end+1} = '| Suite | Case | Kind | Measured gap | Note |';
    L{end+1} = '| --- | --- | --- | --- | --- |';
    for k = 1:numel (report.documented)
      d = report.documented(k);
      L{end+1} = sprintf ('| %s | %s | %s | %s | %s |', d.suite, cell_text (d.id), d.kind, number (d.err), ...
                          cell_text (clip (d.note))); %#ok<AGROW>
    end
  end
  L{end+1} = '';

  L{end+1} = '### Totals';
  L{end+1} = '';
  L{end+1} = '| Run | Cases | Match | Documented | Error parity | Pending | Info | Over tolerance |';
  L{end+1} = '| --- | --- | --- | --- | --- | --- | --- | --- |';
  for name = {'recorded', 'fresh'}
    t = report.totals.(name{1});
    if t.available
      L{end+1} = sprintf ('| %s | %d | %d | %d | %d | %d | %d | %d |', name{1}, t.cases, t.match, t.documented, ...
                          t.error_parity, t.pending, t.info, t.over_tolerance); %#ok<AGROW>
    else
      L{end+1} = sprintf ('| %s | not available | | | | | | |', name{1}); %#ok<AGROW>
    end
  end
  if ~isempty (report.notes)
    L{end+1} = '';
    L{end+1} = '### Notes';
    L{end+1} = '';
    for k = 1:numel (report.notes), L{end+1} = ['- ' cell_text(report.notes{k})]; end %#ok<AGROW>
  end
  L{end+1} = '';
  text = sprintf ('%s\n', L{:});
end

function text = pair (a, b, ra, rb)
  % One value when both runs agree (or only one is available).
  if isnumeric (a), a = sprintf ('%d', a); end
  if isnumeric (b), b = sprintf ('%d', b); end
  if ~ra.available && ~rb.available, text = 'not available';
  elseif ~rb.available || strcmp (a, b), text = a;
  elseif ~ra.available, text = b;
  else, text = [a ' / ' b];
  end
end

function text = ratio_text (value, id)
  if isnan (value), text = '-'; return; end
  text = sprintf ('%s (%s)', number (value), cell_text (id));
end

function text = available (info, unit)
  if ~info.available
    text = 'not available';
  elseif isempty (unit)
    text = 'read';
  else
    text = sprintf ('%d %s(s)', info.count, unit);
  end
end

function text = counts_text (c)
  names = fieldnames (c);
  parts = {};
  for k = 1:numel (names)
    parts{end+1} = sprintf ('%d %s', c.(names{k}), strrep (names{k}, '_', ' ')); %#ok<AGROW>
  end
  text = strjoin (parts, ', ');
end

function text = number (x)
  if isempty (x) || isnan (x), text = '-';
  elseif x == 0, text = '0';
  else, text = sprintf ('%.3g', x);
  end
end

function text = cell_text (text)
  text = strrep (strrep (text, '|', '\|'), sprintf ('\n'), ' ');
end

function text = clip (text)
  text = regexprep (text, '\s+', ' ');
  if numel (text) > 160, text = [text(1:157) '...']; end
end

function text = blank (text)
  if isempty (text), text = 'not given'; end
end

function write_text (file, text)
  fid = fopen (file, 'w');
  if fid < 0
    error ('ob_accuracy_report:cannotWrite', 'ob_accuracy_report: cannot write %s', file);
  end
  fprintf (fid, '%s', text);
  fclose (fid);
end
