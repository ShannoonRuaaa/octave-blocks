function test_ob_reference_tools ()
  % Self-test of the reference tooling used by the Simulink accuracy workflow
  % (doc/REFERENCE_EVIDENCE.md#live-simulink-ci), without MATLAB:
  % - ob_test_reference honours the opt-in OB_REFERENCE_DIR override;
  % - ob_reference_drift classifies identical files, volatile timing fields,
  %   numeric drift, tolerance-sized changes (tolerant vs exact), flipped ok
  %   flags, missing, not-run and extra files on copies of small recorded
  %   references.
  test_path_cleanup = ob_test_setup ();
  root = fileparts (fileparts (mfilename ('fullpath')));
  recorded_root = fullfile (root, 'tests', 'reference');
  saved = getenv ('OB_REFERENCE_DIR');
  folder_before = pwd ();
  work = tempname ();
  mkdir (work);
  restore = onCleanup (@() restore_state (saved, folder_before, work));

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
  expect_status (r, 'simulink-conditional-reference.json', 'within-tolerance');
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
  printf (['reference tools: OB_REFERENCE_DIR override; drift statuses identical, volatile, ' ...
          'DRIFT, within-tolerance vs exact, ok flag, MISSING, extra, not-run verified\n']);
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

function restore_state (saved, folder, work)
  % Restore OB_REFERENCE_DIR and the current folder, then remove the work
  % folder (after leaving it, which Windows requires).
  if (isempty (saved)), unsetenv ('OB_REFERENCE_DIR'); else, setenv ('OB_REFERENCE_DIR', saved); endif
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
