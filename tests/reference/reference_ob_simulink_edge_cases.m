function reference_ob_simulink_edge_cases (file)
  % Record live Simulink results for the edge-case models of
  % ob_edge_case_models.m (saturation and switch limits, signed zeros,
  % non-finite signals, time grids, Transport Delay, matrix states, solvers,
  % external inputs, multirate, math domains, data types, algebraic loops,
  % conditional subsystems and linearization).  Run in MATLAB with Simulink:
  %   reference_ob_simulink_edge_cases ('simulink-edge-cases-reference.json')
  % or through run_reference_producers.  Every model is built unsaved
  % under its fixed name obedge_<id> by the same code Octave Blocks runs in
  % test_ob_simulink_edge_cases.m, simulated, and closed again
  % (close_system (name, 0)).  A case that Simulink rejects is recorded
  % with ok false and its error message and identifier; the producer only
  % fails when it cannot write the file.
  %
  % Per case: group, description, hint, action, model, solver,
  % output_times, timespan, ok, error, identifier, causes, warnings,
  % warning_ids, t, y (one column per output element), y_size,
  % y_nonfinite (positions and %.17g text of the NaN and Inf elements,
  % which jsonencode writes as null), y_signbit (restores -0), y_class,
  % ports, extra (linmod A/B/C/D; the solver and fixed step Simulink
  % reports), octave ('skip' marks the Simulink-only cases) and seconds
  % (timing, not compared).  The library section records the dialog parameter values of
  % Discrete/Delay, Commonly Used Blocks/Delay, Discrete/Memory, Sources/From
  % Workspace and Discrete/Discrete FIR Filter.
  if exist ('OCTAVE_VERSION', 'builtin')
    error ('reference_ob_simulink_edge_cases:matlabOnly', ...
           'reference_ob_simulink_edge_cases: run this producer in MATLAB with Simulink');
  end
  if nargin < 1, file = 'simulink-edge-cases-reference.json'; end
  here = fileparts (mfilename ('fullpath'));
  saved_path = path ();
  restore_path = onCleanup (@() path (saved_path)); %#ok<NASGU>
  addpath (here);
  load_system ('simulink');
  details = ver ('simulink');
  record = struct ('producer', 'reference_ob_simulink_edge_cases.m', ...
                   'matlab_version', version, ...
                   'simulink_version', [details(1).Version ' ' details(1).Release], ...
                   'note', ['Recorded by the producer in one MATLAB session from the models of ' ...
                            'ob_edge_case_models.m.']);
  cases = ob_edge_case_models ();
  record.case_count = numel (cases);
  record.cases = struct ();
  failed = 0;
  for k = 1:numel (cases)
    r = ob_edge_case_models ('run', cases(k).id);
    r.octave = cases(k).octave;
    record.cases.(cases(k).id) = r;
    status = 'ok';
    if ~r.ok
      failed = failed + 1;
      status = ['rejected: ' first_line(r.error)];
    end
    fprintf ('[%3d/%3d] %-32s %-3s n=%-4d %6.2fs %s\n', k, numel (cases), cases(k).id, cases(k).group, ...
             numel (r.t), r.seconds, status);
  end
  record.rejected_count = failed;
  record.library = ob_edge_case_models ('defaults', 'obedge_library');
  fid = fopen (file, 'w');
  if fid < 0
    error ('reference_ob_simulink_edge_cases:cannotWrite', 'reference_ob_simulink_edge_cases: cannot write %s', file);
  end
  fprintf (fid, '%s', jsonencode (record));
  fclose (fid);
  fprintf ('reference_ob_simulink_edge_cases: %d cases (%d rejected by Simulink) written to %s\n', ...
           numel (cases), failed, file);
end

function text = first_line (text)
  index = find (text == sprintf ('\n'), 1);
  if ~isempty (index)
    text = text(1:index - 1);
  end
end
