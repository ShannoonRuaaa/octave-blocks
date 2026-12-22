function test_ob_reference_tools ()
  % Self-test of the reference tooling used by the Simulink accuracy workflow
  % (doc/REFERENCE_EVIDENCE.md#live-simulink-ci), without MATLAB:
  % - ob_test_reference honours the opt-in OB_REFERENCE_DIR override;
  % - ob_reference_drift classifies identical files, volatile timing fields,
  %   numeric drift, tolerance-sized changes (tolerant vs exact, with the
  %   worst path listed), flipped ok flags, missing, not-run, extra, FAILED
  %   (a producer that threw, from run-manifest.json) and UNREADABLE files
  %   on copies of small recorded references, and applies the solver rule
  %   (also through the solver a run reports) on synthetic files;
  % - ob_test_accuracy writes nothing unless OB_ACCURACY_LOG is set, then
  %   one well-formed line per call;
  % - ob_accuracy_report counts a small synthetic log pair, flags accuracy
  %   moved (asserted and documented cases, an aborted suite) and a stage
  %   that fails only against the fresh references, counts first
  %   comparisons, labels stage results, reads drift.json, and tolerates
  %   missing inputs and malformed lines.
  test_path_cleanup = ob_test_setup ();
  root = fileparts (fileparts (mfilename ('fullpath')));
  recorded_root = fullfile (root, 'tests', 'reference');
  saved = getenv ('OB_REFERENCE_DIR');
  saved_log = getenv ('OB_ACCURACY_LOG');
  folder_before = pwd ();
  work = tempname ();
  mkdir (work);
  restore = onCleanup (@() restore_state (saved, saved_log, folder_before, work));

  % (a) The loader.
  unsetenv ('OB_REFERENCE_DIR');
  assert (strcmp (ob_test_reference (), recorded_root));
  assert (strcmp (ob_test_reference ('matlab-dde-reference.json'), ...
                  fullfile (recorded_root, 'matlab-dde-reference.json')));
  setenv ('OB_REFERENCE_DIR', '');
  assert (strcmp (ob_test_reference (), recorded_root));
  override = fullfile (work, 'override');
  mkdir (override);
  setenv ('OB_REFERENCE_DIR', override);
  assert (strcmp (ob_test_reference (), make_absolute_filename (override)));
  assert (strcmp (ob_test_reference ('x.json'), fullfile (make_absolute_filename (override), 'x.json')));
  cd (work);
  setenv ('OB_REFERENCE_DIR', 'override');            % relative: made absolute
  assert (strcmp (ob_test_reference (), make_absolute_filename (fullfile (work, 'override'))));
  cd (folder_before);
  unsetenv ('OB_REFERENCE_DIR');
  assert (strcmp (ob_test_reference (), recorded_root));

  % (b) The drift tool, on copies of small references.
  names = {'matlab-environment.json', 'matlab-dde-reference.json', 'simulink-conditional-reference.json', ...
           'simulink-combined-reference.json', 'simulink-multioutput-reference.json'};
  recorded = fullfile (work, 'recorded');
  copy_files (recorded_root, recorded, names);

  % Identical copy: every file identical, the environment only reported.
  % 'auto' needs the computer type of both folders; these copies leave out
  % the benchmark file that records it, so a run manifest supplies it.
  manifest = ['{"matlab_version":"26.2.0.3433840 (R2026b) Update 1","computer":"PCWIN64",' ...
              '"producers":[],"complete":true}'];
  write_text (fullfile (recorded, 'run-manifest.json'), manifest);
  fresh = copy_files (recorded_root, fullfile (work, 'f1'), names);
  write_text (fullfile (fresh, 'run-manifest.json'), strrep (manifest, '"producers":[],', ''));
  out = fullfile (work, 'drift1');
  r = drift (recorded, fresh, out, 'auto');
  assert (r.ok && strcmp (r.mode, 'exact'));
  expect_status (r, 'matlab-environment.json', 'environment-only');
  for k = 2:numel (names)
    expect_status (r, names{k}, 'identical');
  end
  assert (exist (fullfile (out, 'drift.md'), 'file') == 2);
  report = jsondecode (fileread (fullfile (out, 'drift.json')));
  assert (report.ok == true && report.counts.identical == 4);
  assert (! isempty (strfind (fileread (fullfile (out, 'drift.md')), ...
                              '| File | Producer | Status | Max abs | Max scaled | First differences |')));

  % A changed timing field (volatile) leaves the file identical.
  fresh = copy_files (recorded_root, fullfile (work, 'f2'), names);
  edit_file (fresh, 'matlab-dde-reference.json', '"linear_seconds":[^,}]+', '"linear_seconds":123.5');
  r = drift (recorded, fresh, '', 'tolerant');
  assert (r.ok);
  expect_status (r, 'matlab-dde-reference.json', 'identical');

  % A value changed by 1e-3 drifts, in tolerant mode too.
  fresh = copy_files (recorded_root, fullfile (work, 'f3'), names);
  edit_file (fresh, 'simulink-conditional-reference.json', '"y":\[-1,', '"y":[-0.999,');
  r = drift (recorded, fresh, '', 'tolerant');
  assert (! r.ok);
  f = expect_status (r, 'simulink-conditional-reference.json', 'DRIFT');
  assert (abs (f.max_abs - 1e-3) < 1e-12);
  assert (! isempty (strfind (f.differences{1}, 'records(1).y(1)')));

  % A change of 1e-14 is within tolerance when tolerant, drift when exact.
  fresh = copy_files (recorded_root, fullfile (work, 'f4'), names);
  edit_file (fresh, 'simulink-conditional-reference.json', '"y":\[-1,', '"y":[-0.99999999999999,');
  r = drift (recorded, fresh, '', 'tolerant');
  assert (r.ok);
  f = expect_status (r, 'simulink-conditional-reference.json', 'within-tolerance');
  % ... and names the changed value.
  assert (f.within_count == 4 && ! isempty (strfind (f.within{1}, 'records(1).y(1): recorded -1, fresh')));
  assert (! isempty (strfind (f.worst, '.y(1): recorded -1')));
  r = drift (recorded, fresh, '', 'exact');
  assert (! r.ok);
  expect_status (r, 'simulink-conditional-reference.json', 'DRIFT');

  % A flipped ok flag drifts.
  fresh = copy_files (recorded_root, fullfile (work, 'f5'), names);
  edit_file (fresh, 'simulink-multioutput-reference.json', '"ok":true', '"ok":false', 'once');
  r = drift (recorded, fresh, '', 'tolerant');
  assert (! r.ok);
  f = expect_status (r, 'simulink-multioutput-reference.json', 'DRIFT');
  assert (! isempty (strfind (f.differences{1}, '.ok')));

  % A deleted file is MISSING; an extra file is reported, not failing.
  fresh = copy_files (recorded_root, fullfile (work, 'f6'), names);
  delete (fullfile (fresh, 'simulink-combined-reference.json'));
  copyfile (fullfile (fresh, 'simulink-conditional-reference.json'), ...
            fullfile (fresh, 'simulink-extra-reference.json'));
  r = drift (recorded, fresh, '', 'tolerant');
  assert (! r.ok);
  expect_status (r, 'simulink-combined-reference.json', 'MISSING');
  expect_status (r, 'simulink-extra-reference.json', 'extra');

  % With a run manifest that did not select the producer, the absent file
  % is not-run (not failing); a different computer makes 'auto' tolerant.
  delete (fullfile (fresh, 'simulink-extra-reference.json'));
  write_text (fullfile (fresh, 'run-manifest.json'), ...
              ['{"matlab_version":"26.2.0.3433840 (R2026b) Update 1","computer":"GLNXA64",' ...
               '"producers":[{"name":"reference_ob_dde","file":"matlab-dde-reference.json","ok":true}],' ...
               '"complete":true}']);
  delete (fullfile (fresh, 'matlab-environment.json'));
  r = drift (recorded, fresh, '', 'auto');
  assert (strcmp (r.mode, 'tolerant'));
  assert (r.ok);
  expect_status (r, 'simulink-combined-reference.json', 'not-run');
  expect_status (r, 'matlab-dde-reference.json', 'identical');

  % A producer that threw (run-manifest.json): its absent file is FAILED,
  % not MISSING; a selected file whose producer never ran (the run stopped)
  % is MISSING; a failed producer of a file not recorded yet is listed too.
  delete (fullfile (fresh, 'simulink-conditional-reference.json'));
  write_text (fullfile (fresh, 'run-manifest.json'), ...
              ['{"matlab_version":"x","computer":"GLNXA64","complete":false,' ...
               '"selected":["matlab-dde-reference.json","simulink-combined-reference.json",' ...
               '"simulink-conditional-reference.json","simulink-new-reference.json"],' ...
               '"producers":[{"name":"reference_ob_dde","file":"matlab-dde-reference.json","ok":true},' ...
               '{"name":"reference_ob_combined","file":"simulink-combined-reference.json","ok":false,' ...
               '"message":"boom"},{"name":"reference_ob_new","file":"simulink-new-reference.json",' ...
               '"ok":false,"message":"no license"}]}']);
  out = fullfile (work, 'drift-failed');
  r = drift (recorded, fresh, out, 'tolerant');
  assert (! r.ok && r.counts.FAILED == 2);
  f = expect_status (r, 'simulink-combined-reference.json', 'FAILED');
  assert (! isempty (strfind (f.notes{1}, 'boom')));
  expect_status (r, 'simulink-new-reference.json', 'FAILED');
  expect_status (r, 'simulink-conditional-reference.json', 'MISSING');
  expect_status (r, 'simulink-multioutput-reference.json', 'identical');
  assert (! isempty (strfind (r.manifest_note, 'did not complete')));
  text = fileread (fullfile (out, 'drift.md'));
  assert (! isempty (regexp (text, '\| simulink-combined-reference\.json \| [^|]* \| FAILED \|', 'once')));
  % An unreadable fresh file is reported, the others still compared, and
  % drift.md and drift.json written.
  fresh = copy_files (recorded_root, fullfile (work, 'f7'), names);
  edit_file (fresh, 'simulink-multioutput-reference.json', '"cases".*$', '"cases":{"x":[1,');
  out = fullfile (work, 'drift-unreadable');
  r = drift (recorded, fresh, out, 'tolerant');
  assert (! r.ok && r.counts.UNREADABLE == 1 && r.counts.identical == 3);
  f = expect_status (r, 'simulink-multioutput-reference.json', 'UNREADABLE');
  assert (! isempty (strfind (f.notes{1}, 'fresh file')));
  assert (exist (fullfile (out, 'drift.md'), 'file') == 2 && exist (fullfile (out, 'drift.json'), 'file') == 2);
  % The solver rule: a variable-step case (named, or reported by the run
  % when the case names none) gets 1e-6; fixed-step solvers, including
  % VariableStepDiscrete, keep 1e-12.
  synthetic = fullfile (work, 'syn-rec');
  mkdir (synthetic);
  write_text (fullfile (synthetic, 'simulink-syn-reference.json'), ...
              ['{"cases":{"named":{"solver":"ode45","y":[1,2]},' ...
               '"reported":{"solver":"","extra":{"solver_used":"ode45"},"y":[1,2]},' ...
               '"discrete":{"solver":"VariableStepDiscrete","y":[1,2]}}}']);
  fresh = fullfile (work, 'syn-fresh');
  mkdir (fresh);
  write_text (fullfile (fresh, 'simulink-syn-reference.json'), ...
              ['{"cases":{"named":{"solver":"ode45","y":[1,2.0000001]},' ...
               '"reported":{"solver":"","extra":{"solver_used":"ode45"},"y":[1,2.0000001]},' ...
               '"discrete":{"solver":"VariableStepDiscrete","y":[1,2]}}}']);
  r = drift (synthetic, fresh, '', 'tolerant');
  assert (r.ok);
  expect_status (r, 'simulink-syn-reference.json', 'within-tolerance');
  edit_file (fresh, 'simulink-syn-reference.json', '"discrete":\{"solver":"VariableStepDiscrete","y":\[1,2\]', ...
             '"discrete":{"solver":"VariableStepDiscrete","y":[1,2.0000001]');
  r = drift (synthetic, fresh, '', 'tolerant');
  assert (! r.ok);
  f = expect_status (r, 'simulink-syn-reference.json', 'DRIFT');
  assert (! isempty (strfind (f.differences{1}, 'cases.discrete.y(2)')));

  % (c) The accuracy log: nothing without OB_ACCURACY_LOG, one line with it.
  quiet = fullfile (work, 'quiet');
  mkdir (quiet);
  cd (quiet);
  unsetenv ('OB_ACCURACY_LOG');
  ob_test_accuracy ('suite_a', 'case 1', 'match', 1e-3, 1e-2, 'note');
  setenv ('OB_ACCURACY_LOG', '');
  ob_test_accuracy ('suite_a', 'case 1', 'match', 1e-3, 1e-2, 'note');
  cd (folder_before);
  assert (numel (dir (quiet)) == 2);                   % only . and ..
  logs = fullfile (work, 'acc-log');                    % created by the call
  setenv ('OB_ACCURACY_LOG', logs);
  ob_test_accuracy ('suite_a', 'case 1', 'documented', [0.5 NaN 0.25], NaN, sprintf ('a\tb\nc'));
  unsetenv ('OB_ACCURACY_LOG');
  file = fullfile (logs, sprintf ('suite_a-%d.tsv', getpid ()));
  assert (exist (file, 'file') == 2 && numel (dir (fullfile (logs, '*.tsv'))) == 1);
  assert (strcmp (fileread (file), sprintf ('suite_a\tcase 1\tdocumented\t0.5\tNaN\ta b c\n')));

  % (d) The accuracy report on a synthetic pair of logs, a drift.json from
  % (b) and two gate summaries.
  rec = fullfile (work, 'acc-rec'); fre = fullfile (work, 'acc-fresh');
  mkdir (rec); mkdir (fre);
  lines = {'test_ob_delay_matlab', 'linear rk4', 'match', '2e-05', '5e-05', ''; ...
           'test_ob_delay_matlab', 'linear ode45', 'match', '1e-09', '1e-06', ''; ...
           'test_ob_delay_matlab', 'mackey rk4', 'documented', '0.5', 'NaN', 'documented gap'; ...
           'test_ob_routing_builders', 'pg_width_0', 'error-parity', 'NaN', 'NaN', ''; ...
           'test_ob_routing_builders', 'mps', 'match', '0', '0', ''; ...
           'test_ob_routing_builders', 'mps', 'match', '0', '0', 'repeated label'; ...
           'test_ob_simulink_extended', 'x', 'pending', '0.1', '1e-09', 'diagnosed'; ...
           'test_ob_simulink_extended', 'y', 'info', '3', 'NaN', ''; ...
           'test_ob_new_suite', 'z', 'match', '1', '1e-03', 'over tolerance'; ...
           'test_ob_delay_matlab', 'new ref', 'pending', 'NaN', 'NaN', 'no reference recorded'};
  write_tsv (fullfile (rec, 'test_ob_delay_matlab-1.tsv'), lines([1:3 10], :));
  write_tsv (fullfile (rec, 'test_ob_routing_builders-1.tsv'), lines(4:6, :));
  write_tsv (fullfile (rec, 'test_ob_simulink_extended-1.tsv'), lines(7:8, :));
  write_tsv (fullfile (rec, 'test_ob_new_suite-1.tsv'), lines(9, :));
  moved = lines; moved{2, 4} = '1e-07';                % err/tol 1e-3 -> 0.1: moved
  moved{3, 4} = '0.001';                               % documented gap 0.5 -> 1e-3: moved
  moved(10, 3:5) = {'match', '0', '1e-06'};            % first compared: not moved
  write_tsv (fullfile (fre, 'test_ob_delay_matlab-2.tsv'), moved([1:3 10], :));
  write_tsv (fullfile (fre, 'test_ob_routing_builders-2.tsv'), ...               % one 'mps' only
             [moved(4:5, :); {'test_ob_routing_builders', 'mps_new', 'match', '0', '0', ''}]);
  write_text (fullfile (fre, 'test_ob_broken-2.tsv'), sprintf ('only\ttwo columns\n'));
  write_text (fullfile (work, 'summary-rec.txt'), sprintf ('systems exit=0 seconds=10\nbuilders exit=0 seconds=5\n'));
  write_text (fullfile (work, 'summary-fresh.txt'), sprintf ('systems exit=0 seconds=11\nbuilders exit=1 seconds=6\n'));
  out = fullfile (work, 'report');
  evalc (['report = ob_accuracy_report (out, rec, fre, fullfile (work, ''drift1'', ''drift.json''), ' ...
          '{fullfile(work, ''summary-rec.txt''), fullfile(work, ''summary-fresh.txt'')});']);
  assert (exist (fullfile (out, 'accuracy.md'), 'file') == 2);
  a = jsondecode (fileread (fullfile (out, 'accuracy.json')));
  s = suite_row (a, 'test_ob_delay_matlab');
  assert (s.recorded.cases == 4 && s.recorded.match == 2 && s.recorded.documented == 1 && s.recorded.pending == 1);
  assert (abs (s.recorded.max_ratio - 0.4) < 1e-12 && strcmp (s.recorded.worst_id, 'linear rk4'));
  assert (strcmp (s.stage_recorded, 'systems: pass, 10 s') && strcmp (s.stage_fresh, 'systems: pass, 11 s'));
  assert (s.first_compared == 1 && ! s.aborted);
  s = suite_row (a, 'test_ob_routing_builders');
  assert (s.recorded.cases == 3 && s.recorded.error_parity == 1 && s.fresh.cases == 3);
  assert (strcmp (s.stage_recorded, 'builders: pass, 5 s') && strcmp (s.stage_fresh, 'builders: FAIL (exit 1), 6 s'));
  s = suite_row (a, 'test_ob_simulink_extended');
  assert (s.recorded.pending == 1 && s.recorded.info == 1 && s.fresh.cases == 0 && s.aborted);
  s = suite_row (a, 'test_ob_new_suite');                % not in the table: still listed
  assert (s.recorded.over_tolerance == 1 && isinf (s.recorded.max_ratio) == 0 && s.recorded.max_ratio == 1000);
  assert (a.totals.recorded.cases == 10 && a.totals.fresh.cases == 7 && a.totals.recorded.over_tolerance == 1);
  reasons = moved_reasons (a);
  assert (numel (reasons) == 7);
  assert (any (strcmp (reasons, 'test_ob_delay_matlab|linear ode45|err/tol grew more than 10x')));
  assert (any (strcmp (reasons, ['test_ob_delay_matlab|mackey rk4|documented gap shrank more than 10x ' ...
                                 '(gap 0.5 recorded, 0.001 fresh)'])));
  assert (any (strcmp (reasons, 'test_ob_routing_builders|mps #2|logged in the recorded run only')));
  prefix = 'test_ob_simulink_extended||aborted? 0 of 2 recorded cases logged in the fresh run';
  assert (any (strncmp (reasons, prefix, numel (prefix))));
  assert (any (strcmp (reasons, 'test_ob_new_suite|z|logged in the recorded run only')));
  assert (any (strcmp (reasons, 'test_ob_routing_builders|mps_new|logged in the fresh run only')));
  assert (any (strcmp (reasons, 'stage builders||passes recorded, fails fresh (exit 1)')));
  assert (a.drift.available && a.drift.ok && strcmp (a.drift.mode, 'exact'));
  assert (numel (a.documented) == 1 && strcmp (a.documented_run, 'fresh'));
  assert (any (! cellfun (@isempty, strfind (a.notes, 'test_ob_broken-2.tsv line 1 has 2 columns'))));
  % Every input missing: a report of 'not available', no error.
  evalc ('report = ob_accuracy_report (fullfile (work, ''empty''), '''', fullfile (work, ''nowhere''), '''', {});');
  text = fileread (fullfile (work, 'empty', 'accuracy.md'));
  assert (! isempty (strfind (text, 'drift.json: not available')) && numel (report.moved) == 0);
  printf (['reference tools: OB_REFERENCE_DIR override; drift statuses identical, volatile, ' ...
          'DRIFT, within-tolerance (worst path) vs exact, ok flag, MISSING, extra, not-run, FAILED, ' ...
          'UNREADABLE, solver rule; accuracy log opt-in and format; accuracy report counts, moved ' ...
          'cases (asserted, documented, aborted suite) and stages, first comparisons, stage labels, ' ...
          'missing inputs verified\n']);
endfunction

function s = suite_row (a, name)
  rows = a.suites;
  if (iscell (rows)), rows = [rows{:}]; endif
  s = rows(strcmp ({rows.suite}, name));
  assert (numel (s) == 1, 'ob_accuracy_report: no row for %s', name);
endfunction

function reasons = moved_reasons (a)
  moved = a.moved;
  if (iscell (moved)), moved = [moved{:}]; endif
  reasons = arrayfun (@(m) sprintf ('%s|%s|%s', m.suite, m.id, m.reason), moved, 'UniformOutput', false);
endfunction

function write_tsv (file, cells)
  text = '';
  for k = 1:rows (cells)
    text = [text strjoin(cells(k, :), sprintf ('\t')) sprintf('\n')];
  endfor
  write_text (file, text);
endfunction

function r = drift (recorded, fresh, out, mode)
  % Quiet call: the Markdown table goes to drift.md, not the test log.
  evalc ('r = ob_reference_drift (recorded, fresh, out, mode);');
endfunction

function f = expect_status (r, name, status)
  index = find (strcmp ({r.files.file}, name));
  assert (numel (index) == 1, 'ob_reference_drift: no entry for %s', name);
  f = r.files(index);
  if (! strcmp (f.status, status))
    error ('test_ob_reference_tools: %s is %s, expected %s (%s)', name, f.status, status, ...
           strjoin (f.differences, '; '));
  endif
endfunction

function folder = copy_files (from, folder, names)
  mkdir (folder);
  for k = 1:numel (names)
    copyfile (fullfile (from, names{k}), fullfile (folder, names{k}));
  endfor
endfunction

function edit_file (folder, name, pattern, replacement, varargin)
  file = fullfile (folder, name);
  text = fileread (file);
  changed = regexprep (text, pattern, replacement, varargin{:});
  assert (! strcmp (changed, text), 'pattern %s not found in %s', pattern, name);
  fid = fopen (file, 'w');
  fprintf (fid, '%s', changed);
  fclose (fid);
endfunction

function restore_state (saved, saved_log, folder, work)
  % Restore OB_REFERENCE_DIR, OB_ACCURACY_LOG and the current folder, then
  % remove the work folder (after leaving it, which Windows requires).
  if (isempty (saved)), unsetenv ('OB_REFERENCE_DIR'); else, setenv ('OB_REFERENCE_DIR', saved); endif
  if (isempty (saved_log)), unsetenv ('OB_ACCURACY_LOG'); else, setenv ('OB_ACCURACY_LOG', saved_log); endif
  cd (folder);
  if (exist (work, 'dir'))
    confirm_recursive_rmdir (false, 'local');
    rmdir (work, 's');
  endif
endfunction

function write_text (file, text)
  fid = fopen (file, 'w');
  fprintf (fid, '%s', text);
  fclose (fid);
endfunction
