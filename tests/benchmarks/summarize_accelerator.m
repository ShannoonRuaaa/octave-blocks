function summary = summarize_accelerator (runs, environment_file, output)
  % Combine benchmark_ob_accelerator reports from separate Octave processes.
  %
  %   summary = summarize_accelerator ({'run1.json', ...}, 'environment.json', 'summary.json')
  %
  % Each run compiles every case once into a fresh cache (the first-call
  % export and compile times), times two interpreted and 2 + repeats warm
  % accelerated calls. The summary reports, per case, the median over all
  % runs of each quantity (first-call times: one sample per run; interpreted
  % and warm accelerated: every sample) with the sample counts, the speedup
  % as the ratio of those medians, and Simulink's recorded times. The
  % environment file (CPU, OS, compiler) is copied in. Use at least five
  % runs (doc/ROADMAP.md, "Performance claims").
  reports = cellfun (@(file) jsondecode (fileread (file)), runs, 'UniformOutput', false);
  % Simulink's recorded sim() times (tests/reference), when a run lacks them.
  recorded = struct ();
  reference = fullfile (fileparts (fileparts (fileparts (mfilename ('fullpath')))), ...
                        'tests', 'reference', 'simulink-benchmark-reference.json');
  if (exist (reference, 'file')), recorded = jsondecode (fileread (reference)).cases; endif
  environment = jsondecode (fileread (environment_file));
  names = {reports{1}.cases.name};
  cases = struct ('name', {}, 'supported', {}, 'samples', {}, 'runs', {}, ...
                  'export_seconds', {}, 'compile_seconds', {}, 'interpreted_seconds', {}, ...
                  'interpreted_count', {}, 'accelerated_seconds', {}, 'accelerated_count', {}, ...
                  'simulation_seconds', {}, 'speedup', {}, 'max_scaled_error', {}, ...
                  'simulink_seconds', {}, 'simulink_fast_restart_seconds', {}, 'reason', {});
  for k = 1:numel (names)
    rows = cellfun (@(r) r.cases(k), reports, 'UniformOutput', false);
    rows = [rows{:}];
    assert (all (strcmp ({rows.name}, names{k})), 'summarize_accelerator: runs list different cases');
    item = struct ('name', names{k}, 'supported', rows(1).supported, 'samples', rows(1).samples, ...
                   'runs', numel (rows), 'export_seconds', NaN, 'compile_seconds', NaN, ...
                   'interpreted_seconds', NaN, 'interpreted_count', 0, 'accelerated_seconds', NaN, ...
                   'accelerated_count', 0, 'simulation_seconds', NaN, 'speedup', NaN, ...
                   'max_scaled_error', NaN, 'simulink_seconds', rows(1).simulink_seconds, ...
                   'simulink_fast_restart_seconds', rows(1).simulink_fast_restart_seconds, ...
                   'reason', rows(1).reason);
    if (isfield (recorded, names{k}) && (isempty (item.simulink_seconds) || isnan (item.simulink_seconds)))
      item.simulink_seconds = recorded.(names{k}).median_seconds;
      item.simulink_fast_restart_seconds = recorded.(names{k}).fast_restart_median_seconds;
    endif
    if (item.supported)
      interpreted = cellfun (@(x) x(:), {rows.interpreted_samples}, 'UniformOutput', false);
      accelerated = cellfun (@(x) x(:), {rows.accelerated_samples}, 'UniformOutput', false);
      interpreted = vertcat (interpreted{:}); accelerated = vertcat (accelerated{:});
      item.export_seconds = median ([rows.export_seconds]);
      item.compile_seconds = median ([rows.compile_seconds]);
      item.interpreted_seconds = median (interpreted); item.interpreted_count = numel (interpreted);
      item.accelerated_seconds = median (accelerated); item.accelerated_count = numel (accelerated);
      item.simulation_seconds = median ([rows.simulation_seconds]);
      item.speedup = item.interpreted_seconds / item.accelerated_seconds;
      item.max_scaled_error = max ([rows.max_scaled_error]);
    endif
    cases(end+1) = item;
  endfor
  summary = struct ('date', reports{1}.date, 'octave_version', reports{1}.octave_version, ...
                    'computer', reports{1}.computer, 'environment', environment, ...
                    'runs', numel (reports), 'repeats', reports{1}.repeats, 'cases', cases);
  fid = fopen (output, 'w');
  if (fid < 0), error ('summarize_accelerator: cannot write %s', output); endif
  fputs (fid, jsonencode (summary));
  fclose (fid);
  printf ('%-17s %5s %9s %9s %12s %11s %9s %10s %10s\n', 'case', 'runs', 'export', 'compile', ...
          'interpreted', 'warm accel', 'speedup', 'Simulink', 'fast rest.');
  for item = cases
    if (! item.supported), printf ('%-17s not accelerated: %s\n', item.name, item.reason); continue; endif
    printf ('%-17s %5d %8.3fs %8.3fs %11.3fs %10.4fs %8.0fx %9.3fs %9.3fs\n', item.name, item.runs, ...
            item.export_seconds, item.compile_seconds, item.interpreted_seconds, ...
            item.accelerated_seconds, item.speedup, item.simulink_seconds, ...
            item.simulink_fast_restart_seconds);
  endfor
endfunction
