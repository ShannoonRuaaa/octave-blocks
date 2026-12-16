function test_ob_simulink_edge_cases (file, strict)
  test_path_cleanup = ob_test_setup ();
  % Edge cases of the live Simulink accuracy check: every model of
  % tests/reference/ob_edge_case_models.m (saturation, dead zone and switch
  % limits and edges, signed zeros, non-finite signals, zero crossings at
  % sample instants, time grids, Transport Delay, matrix states, delays,
  % solvers, external inputs, multirate, math domains, data types,
  % algebraic loops, conditional subsystems and linearization) is built in
  % Octave Blocks by the same construction code that
  % reference_ob_simulink_edge_cases.m runs in MATLAB/Simulink.
  %
  % Each case id has exactly one expectation below (expectations ()), and
  % the suite fails when a case of the table has none or an expectation
  % names no case.  Two checks per case:
  % 1. Octave Blocks against its expectation, always (no MATLAB needed):
  %    an analytic value within a tolerance (tolerance 0: exact, with
  %    NaN-equality and the sign of zero), a pinned Octave result where
  %    there is no analytic one (complex outputs, integer saturation, the
  %    RK4 stage at a switch instant), or the expected rejection (message
  %    pattern and, where Octave Blocks has one, identifier).
  % 2. Octave Blocks against Simulink, when simulink-edge-cases-reference.json
  %    is found (ob_test_reference, so OB_REFERENCE_DIR applies).  Per case
  %    the class is 'N' (agree within 'stol', set from the measured gap
  %    rather than the analytic tolerance), 'E' (Simulink rejects the case
  %    too, with the identifier 'sreject' and, where Simulink gives one, a
  %    cause matching 'scause'), 'D' (a documented difference: the
  %    expectation names the doc entry, {file under doc/, phrase it
  %    contains}, or several such entries, and pins Simulink's recorded
  %    outcome, a value 'sy' at the times 'st' within 'stol', a rejection
  %    matching 'sreject' (and 'scause'), or linmod matrices 'slinmod', so
  %    a change on either side fails; the measured gap is logged),
  %    'default' (default solver settings: Octave interpolated
  %    onto Simulink's tout, 1e-3 relative), 'exact' (Simulink-only case
  %    against the analytic value), 'vdp45' (Simulink ode45 against
  %    Simulink ode15s) or 'pending' (not yet classified: the measured gap
  %    is logged, never asserted; not allowed in strict mode).
  %    The comparison is strict (a disagreement or an unclassified case
  %    fails) when the file is recorded in tests/reference, which it is
  %    (GitHub run 49829098467, doc/REFERENCE_EVIDENCE.md#edge-case-producer).
  %    Without the recorded file it is provisional: a disagreement is
  %    printed and logged as 'pending'.  The library defaults of five
  %    blocks are compared too: every dialog value both products report
  %    must be equal (strict mode); Simulink-only values are listed as not
  %    modelled and Octave-only ones as Octave extensions.
  % Every comparison is logged through ob_test_accuracy (suite
  % test_ob_simulink_edge_cases for Simulink, and
  % test_ob_simulink_edge_cases:analytic for check 1).
  %   test_ob_simulink_edge_cases ()              the reference file of
  %                                               ob_test_reference
  %   test_ob_simulink_edge_cases (file)          another reference file
  %   test_ob_simulink_edge_cases (file, strict)  force the strict (true) or
  %                                               provisional (false) mode
  here = fileparts (mfilename ('fullpath'));
  addpath (fullfile (fileparts (here), 'inst', 'simulink'));
  addpath (fullfile (here, 'reference'));
  name = 'simulink-edge-cases-reference.json';
  if (nargin < 1), file = ob_test_reference (name); endif
  if (nargin < 2), strict = exist (fullfile (here, 'reference', name), 'file') == 2; endif
  % Close the edge-case models before the outer scope restores the path.
  run_edge_cases (file, strict);
endfunction

function run_edge_cases (file, strict)
  ob_simulink ('bdclose', 'all');
  cleanup = onCleanup (@() ob_simulink ('bdclose', 'all'));
  suite = 'test_ob_simulink_edge_cases';
  analytic = [suite ':analytic'];
  cases = ob_edge_case_models ();
  expected = expectations ();
  ids = {cases.id};
  failures = {};
  missing = setdiff (ids, {expected.id});
  orphans = setdiff ({expected.id}, ids);
  if (! isempty (missing) || ! isempty (orphans))
    error ('test_ob_simulink_edge_cases:table', ...
           'test_ob_simulink_edge_cases: cases without an expectation: {%s}; expectations without a case: {%s}', ...
           strjoin (missing, ', '), strjoin (orphans, ', '));
  endif

  ref = [];
  if (exist (file, 'file'))
    ref = jsondecode (fileread (file));
    recorded_ids = fieldnames (ref.cases)';
    missing = setdiff (ids, recorded_ids);
    orphans = setdiff (recorded_ids, ids);
    if (! isempty (missing) || ! isempty (orphans))
      error ('test_ob_simulink_edge_cases:reference', ...
             ['test_ob_simulink_edge_cases: %s does not match the case table: missing {%s}; ' ...
              'without an expectation {%s} (rerun reference_ob_simulink_edge_cases)'], ...
             file, strjoin (missing, ', '), strjoin (orphans, ', '));
    endif
    mode = 'strict';
    if (! strict), mode = 'provisional (not recorded in tests/reference)'; endif
    printf ('Simulink edge-case reference %s (%s), comparison %s\n', file, ref.simulink_version, mode);
  else
    printf ('Simulink edge-case reference: not recorded (%s); checking Octave Blocks against the expectations only\n', ...
            file);
  endif

  require_ida = ! any (strcmp (getenv ('OB_REQUIRE_IDA'), {'', '0'}));
  have_ida = ob_ode15s_available ();
  counts = struct ('ran', 0, 'rejected', 0, 'skipped', 0, 'simulink_only', 0, ...
                   'agree', 0, 'parity', 0, 'documented', 0, 'pending', 0, 'disagree', 0);
  disagreements = {};
  for k = 1:numel (cases)
    c = cases(k);
    x = expected(strcmp ({expected.id}, c.id));
    r = [];
    % ---- 1. Octave Blocks against the expectation.
    if (strcmp (x.octave, 'skip'))
      counts.simulink_only += 1;
    elseif (x.ida && ! have_ida)
      if (require_ida)
        error ('test_ob_simulink_edge_cases:NoIDA', ...
               '%s: OB_REQUIRE_IDA is set, but this Octave lacks SUNDIALS IDA for ode15s', c.id);
      endif
      printf ('SKIPPED: %s did not run (this Octave lacks SUNDIALS IDA for ode15s)\n', c.id);
      counts.skipped += 1;
    else
      r = ob_edge_case_models ('run', c.id);
      [problem, err, tol, note] = check_octave (x, r);
      if (! isempty (problem))
        failures{end+1} = sprintf ('%s: %s', c.id, problem); %#ok<AGROW>
        ob_test_accuracy (analytic, c.id, 'match', Inf, tol, ['FAILED: ' problem]);
      else
        ob_test_accuracy (analytic, c.id, 'match', err, tol, note);
      endif
      if (r.ok), counts.ran += 1; else counts.rejected += 1; endif
    endif

    % ---- 2. Octave Blocks against Simulink.
    if (isempty (ref))
      ob_test_accuracy (suite, c.id, 'pending', NaN, NaN, 'no Simulink reference recorded');
      continue;
    endif
    if (isempty (r) && ! strcmp (x.octave, 'skip'))
      ob_test_accuracy (suite, c.id, 'pending', NaN, NaN, 'not run in Octave (no SUNDIALS IDA)');
      continue;
    endif
    s = ref.cases.(c.id);
    [verdict, gap, detail] = compare_simulink (x, r, s, ref);
    switch (verdict)
      case 'agree'
        counts.agree += 1;
        ob_test_accuracy (suite, c.id, 'match', gap, x.stol, [x.sim ': ' detail]);
      case 'parity'
        counts.parity += 1;
        ob_test_accuracy (suite, c.id, 'error-parity', NaN, NaN, detail);
      case 'documented'
        counts.documented += 1;
        ob_test_accuracy (suite, c.id, 'documented', gap, x.stol, detail);
      case 'pending'
        counts.pending += 1;
        if (strict)
          failures{end+1} = sprintf ('%s: not classified against the recorded Simulink file', c.id); %#ok<AGROW>
        endif
        ob_test_accuracy (suite, c.id, 'pending', gap, x.stol, ['not classified (' c.hint '): ' detail]);
      otherwise
        counts.disagree += 1;
        disagreements{end+1} = sprintf ('%s [%s]: %s', c.id, x.sim, detail); %#ok<AGROW>
        if (strict)
          failures{end+1} = sprintf ('%s: Simulink %s: %s', c.id, x.sim, detail); %#ok<AGROW>
          ob_test_accuracy (suite, c.id, 'match', Inf, x.stol, ['FAILED: ' detail]);
        else
          ob_test_accuracy (suite, c.id, 'pending', gap, x.stol, ['provisional, disagrees with ' x.sim ': ' detail]);
        endif
    endswitch
  endfor

  library_line = '';
  if (! isempty (ref) && isfield (ref, 'library'))
    [problems, library_line] = check_library (ref.library, suite, strict);
    failures = [failures, problems];
  endif

  printf (['Edge cases: %d in the table; Octave Blocks: %d ran, %d rejected as expected, %d Simulink-only, ' ...
           '%d skipped\n'], numel (cases), counts.ran, counts.rejected, counts.simulink_only, counts.skipped);
  if (! isempty (ref))
    printf (['Against Simulink: %d agree, %d error parity, %d documented differences, ' ...
             '%d pending classification, %d disagree\n'], ...
            counts.agree, counts.parity, counts.documented, counts.pending, counts.disagree);
    if (! isempty (library_line)), printf ('%s\n', library_line); endif
    if (! isempty (disagreements) && ! strict)
      printf ('PROVISIONAL disagreements (not failing until the reference is recorded):\n');
      printf ('  %s\n', disagreements{:});
    endif
  endif
  if (! isempty (failures))
    shown = failures(1:min (end, 60));
    error ('test_ob_simulink_edge_cases:failed', 'test_ob_simulink_edge_cases: %d failure(s):\n  %s', ...
           numel (failures), strjoin (shown, "\n  "));
  endif
endfunction

% ---- 1. Octave Blocks against the expectation ----------------------------

function [problem, err, tol, note] = check_octave (x, r)
  problem = ''; err = 0; tol = x.tol; note = '';
  if (strcmp (x.octave, 'error'))
    tol = 0;
    note = ['rejected as expected: ' x.pattern];
    if (r.ok)
      problem = sprintf ('expected the rejection /%s/, but the case ran', x.pattern);
    elseif (isempty (regexp (r.error, x.pattern, 'once')))
      problem = sprintf ('rejected with "%s", expected /%s/', r.error, x.pattern);
    elseif (! isempty (x.identifier) && ! strcmp (r.identifier, x.identifier))
      problem = sprintf ('identifier "%s", expected "%s"', r.identifier, x.identifier);
    endif
    return;
  endif
  if (! r.ok)
    problem = sprintf ('rejected: %s', r.error);
    return;
  endif
  if (! isempty (x.linmod))
    note = 'linearization';
    err = 0;
    for m = {'A', 'B', 'C', 'D'}
      a = r.extra.(m{1}); b = x.linmod.(m{1});
      if (! isequal (size (a), size (b)))
        problem = sprintf ('%s is %s, expected %s', m{1}, mat2str (size (a)), mat2str (size (b)));
        return;
      endif
      err = max ([err; abs(a(:) - b(:))]);
    endfor
    if (! (err <= x.tol)), problem = sprintf ('linmod differs by %.3g (tolerance %.3g)', err, x.tol); endif
    return;
  endif
  y_expected = x.y;
  if (is_function_handle (y_expected)), y_expected = y_expected (); endif
  if (! isempty (x.t))
    if (numel (r.t) != numel (x.t))
      problem = sprintf ('%d output times, expected %d', numel (r.t), numel (x.t));
      return;
    endif
    terr = max (abs (r.t(:) - x.t(:)));
    if (! (terr <= x.ttol))
      problem = sprintf ('output times differ by %.3g (tolerance %.3g)', terr, x.ttol);
      return;
    endif
  endif
  if (! isequal (size (r.y), size (y_expected)))
    problem = sprintf ('output size %s, expected %s', mat2str (size (r.y)), mat2str (size (y_expected)));
    return;
  endif
  [err, problem] = value_gap (r.y, r.y_signbit, y_expected, x.tol, x.rel);
  if (! isempty (problem)), return; endif
  if (! isempty (x.imag))
    if (! isfield (r.extra, 'y_imag_text'))
      problem = 'expected a complex output (pinned Octave Blocks behaviour), got a real one';
      return;
    endif
    im = reshape (str2num (r.extra.y_imag_text), size (r.y)); %#ok<ST2NM>
    gap = max (abs (im(:) - x.imag));
    if (! (gap <= max (x.tol, 1e-15)))
      problem = sprintf ('imaginary part differs by %.3g', gap);
      return;
    endif
    note = 'pinned complex output';
  elseif (isfield (r.extra, 'y_imag_text'))
    problem = 'unexpected complex output';
    return;
  endif
  if (! isempty (x.class) && ! strcmp (r.y_class, x.class))
    problem = sprintf ('output class %s, expected %s', r.y_class, x.class);
    return;
  endif
  text = strjoin (r.warnings, ' | ');
  if (! isempty (x.warn))
    if (isempty (regexp (text, x.warn, 'once')))
      problem = sprintf ('expected the warning /%s/; warnings: "%s"', x.warn, text);
      return;
    endif
    if (! isempty (x.warn_id))
      % The identifier: rerun the case with that warning raised as an error.
      saved = warning ('query', x.warn_id);
      warning ('error', x.warn_id);
      unwind_protect
        again = ob_edge_case_models ('run', x.id);
      unwind_protect_cleanup
        warning (saved.state, x.warn_id);
      end_unwind_protect
      if (again.ok || ! strcmp (again.identifier, x.warn_id))
        problem = sprintf ('the warning does not carry the identifier %s (got "%s")', x.warn_id, again.identifier);
        return;
      endif
    endif
  endif
  if (! isempty (x.nowarn) && ! isempty (regexp (text, x.nowarn, 'once')))
    problem = sprintf ('unexpected warning /%s/: "%s"', x.nowarn, text);
    return;
  endif
  if (isempty (note))
    if (x.tol == 0), note = 'exact, NaN-equal, sign of zero';
    else, note = sprintf ('within %.3g%s', x.tol, ifelse_text (x.rel, ' (relative)', '')); endif
  endif
  if (! isempty (x.note)), note = [note '; ' x.note]; endif
endfunction

function [err, problem] = value_gap (y, signbit_y, y_expected, tol, rel)
  % Elementwise gap with NaN equal to NaN and Inf equal to Inf of the same
  % sign; tolerance 0 also compares the sign of zero.  rel scales the
  % tolerance per column by max (1, max |column|).
  problem = '';
  a = double (y); b = double (y_expected);
  same = (a == b) | (isnan (a) & isnan (b));
  d = abs (a - b);
  d(same) = 0;
  d(! same & ! (isfinite (a) & isfinite (b))) = Inf;
  allowed = tol * ones (size (b));
  if (rel)
    allowed = tol * repmat (max (1, max (abs (b(:, :)), [], 1)), size (b, 1), 1);
  endif
  err = 0;
  if (! isempty (d)), err = max (d(:)); endif
  bad = find (! (d <= allowed), 1);
  if (! isempty (bad))
    problem = sprintf ('output element %d is %.17g, expected %.17g (gap %.3g, tolerance %.3g)', ...
                       bad, a(bad), b(bad), d(bad), allowed(bad));
    return;
  endif
  if (tol == 0)
    expected_sign = signbit (b) & b == 0;
    actual_sign = (a == 0) & logical (signbit_y);
    zeros_ = (a == 0);
    if (any (actual_sign(zeros_) != expected_sign(zeros_)))
      bad = find (zeros_ & actual_sign != expected_sign, 1);
      problem = sprintf ('output element %d is %s0, expected %s0', bad, ifelse_text (actual_sign(bad), '-', '+'), ...
                         ifelse_text (expected_sign(bad), '-', '+'));
    endif
  endif
endfunction

% ---- 2. Octave Blocks against Simulink ------------------------------------

function [verdict, gap, detail] = compare_simulink (x, r, s, ref)
  % verdict: 'agree', 'parity', 'documented', 'pending' or 'disagree'.
  gap = NaN;
  [same, gap, detail] = measure (x, r, s, ref);
  switch (x.sim)
    case 'pending'
      verdict = 'pending';
    case 'D'
      % A documented difference: the doc entry exists, Simulink's recorded
      % outcome equals its pin (the Octave side was checked against its
      % own pin above), and the measured gap stays within dmax if given.
      verdict = 'disagree';
      problem = documented_in (x.doc);
      [pinned, pin_detail] = simulink_pin (x, s);
      if (! isempty (problem))
        detail = problem;
      elseif (! pinned)
        detail = ['the documented difference changed: ' pin_detail];
      elseif (! isempty (x.dmax) && ! (gap <= x.dmax))
        detail = sprintf ('Octave vs Simulink gap %.3g exceeds the documented %.3g', gap, x.dmax);
      else
        verdict = 'documented';
        detail = sprintf ('%s; %s; measured: %s', doc_label (x.doc), pin_detail, detail);
      endif
    case 'E'
      % Error parity: Simulink rejects the case for the pinned reason
      % (identifier, and cause where recorded), not for any reason.
      verdict = 'disagree';
      if (s.ok)
        detail = 'Simulink runs the case (expected a rejection)';
      elseif (isempty (x.sreject))
        detail = 'an error-parity case needs the pinned Simulink rejection (sreject)';
      else
        [pinned, pin_detail] = simulink_pin (x, s);
        if (pinned)
          verdict = 'parity';
          detail = ['both reject; ' pin_detail ': ' first_line(s.error)];
        else
          detail = ['the Simulink rejection changed: ' pin_detail];
        endif
      endif
    otherwise
      if (same), verdict = 'agree'; else verdict = 'disagree'; endif
  endswitch
endfunction

function [same, gap, detail] = measure (x, r, s, ref)
  same = false; gap = NaN;
  octave_ok = ! isempty (r) && r.ok;
  if (! s.ok)
    detail = sprintf ('Simulink rejects: %s', first_line (s.error));
    if (! isempty (r) && ! r.ok), detail = [detail '; Octave rejects: ' first_line(r.error)]; endif
    return;
  endif
  switch (x.sim)
    case 'exact'
      [ts, ys] = simulink_trace (s);
      [same, gap, detail] = trace_gap (ts, ys, [], x.t, x.y, x.stol, false, 'analytic');
      return;
    case 'vdp45'
      [ts, ys] = simulink_trace (s);
      [tr, yr] = simulink_trace (ref.cases.vdp_ode15s);
      [same, gap, detail] = trace_gap (ts, ys, [], tr, yr, x.stol, false, 'Simulink vdp_ode15s');
      return;
  endswitch
  if (isempty (r))
    detail = 'Simulink runs the case; Octave Blocks did not run it';
    return;
  endif
  if (! octave_ok)
    detail = sprintf ('Simulink runs the case; Octave rejects: %s', first_line (r.error));
    return;
  endif
  if (strcmp (s.action, 'linmod'))
    gap = 0;
    for m = {'A', 'B', 'C', 'D'}
      a = double (s.extra.(m{1})); b = double (r.extra.(m{1}));
      if (numel (a) != numel (b))
        gap = Inf; detail = sprintf ('%s has %d elements in Simulink, %d in Octave', m{1}, numel (a), numel (b));
        return;
      endif
      gap = max ([gap; abs(a(:) - b(:))]);
    endfor
    same = gap <= x.stol;
    detail = sprintf ('linmod gap %.3g', gap);
    return;
  endif
  if (strcmp (s.action, 'add_block'))
    same = true; gap = 0; detail = 'both add the block';
    return;
  endif
  [ts, ys, sb] = simulink_trace (s);
  if (! strcmp (s.y_class, r.y_class))
    detail = sprintf ('output class %s in Simulink, %s in Octave', s.y_class, r.y_class);
    return;
  endif
  if (strcmp (x.sim, 'default'))
    if (columns (ys) != columns (r.y) || numel (r.t) < 2)
      gap = Inf; detail = 'output widths differ';
      return;
    endif
    yo = interp1 (r.t, r.y, ts, 'spline');
    scale = max (1, max (abs (ys(:))));
    gap = max (abs (yo(:) - ys(:))) / scale;
    same = gap <= x.stol;
    detail = sprintf ('Octave interpolated onto %d Simulink output times: relative gap %.3g', numel (ts), gap);
    return;
  endif
  [same, gap, detail] = trace_gap (ts, ys, sb, r.t, r.y, x.stol, x.rel, 'Octave', r.y_signbit);
  if (isfield (r.extra, 'y_imag_text'))
    % Simulink logs real signals; a complex Octave output never agrees,
    % whatever its real part.
    same = false;
    detail = ['Octave output is complex (Simulink real); real parts: ' detail];
  endif
endfunction

function [ok, detail] = simulink_pin (x, s)
  % Simulink's recorded outcome of a documented difference against its pin
  % (exact, with NaN, Inf and the sign of zero, unless stol is given).
  ok = false;
  if (isnan (x.stol)), x.stol = 0; endif
  if (! isempty (x.sreject))
    if (s.ok)
      detail = 'Simulink runs the case (pinned: a rejection)';
    elseif (isempty (regexp (s.identifier, x.sreject, 'once')) && isempty (regexp (s.error, x.sreject, 'once')))
      detail = sprintf ('Simulink rejects with %s "%s", pinned /%s/', s.identifier, first_line (s.error), x.sreject);
    elseif (! isempty (x.scause) && ! any (! cellfun (@isempty, regexp (causes_of (s), x.scause, 'once'))))
      detail = sprintf ('Simulink rejects with %s, causes {%s}, pinned cause /%s/', s.identifier, ...
                        strjoin (causes_of (s), ' | '), x.scause);
    else
      ok = true;
      detail = sprintf ('Simulink rejects (%s)', s.identifier);
      if (! isempty (x.scause)), detail = sprintf ('Simulink rejects (%s; cause /%s/)', s.identifier, x.scause); endif
    endif
    return;
  endif
  if (! s.ok)
    detail = ['Simulink rejects the case (pinned: it runs): ' first_line(s.error)];
    return;
  endif
  switch (s.action)
    case 'add_block'
      ok = true; detail = 'Simulink adds the block';
      return;
    case 'linmod'
      for m = {'A', 'B', 'C', 'D'}
        a = double (s.extra.(m{1})); b = x.slinmod.(m{1});
        if (! isequal (size (a), size (b)) || ! (max (abs (a(:) - b(:))) <= x.stol))
          detail = sprintf ('Simulink linmod %s is %s, pinned %s', m{1}, mat2str (a), mat2str (b));
          return;
        endif
      endfor
      ok = true; detail = 'Simulink linmod as pinned';
      return;
  endswitch
  if (! isempty (x.sclass) && ! strcmp (s.y_class, x.sclass))
    detail = sprintf ('Simulink output class %s, pinned %s', s.y_class, x.sclass);
    return;
  endif
  [ts, ys, sb] = simulink_trace (s);
  st = x.st;
  if (isempty (st)), st = x.t; endif
  [ok, unused, detail] = trace_gap (ts, ys, sb, st, x.sy, x.stol, false, 'pinned Simulink value');
  if (ok), detail = ['Simulink as pinned (' detail ')']; endif
endfunction

function problem = documented_in (doc)
  % doc = {file under doc/, phrase}, or a cell of such pairs: the entries
  % that document a difference; every one must exist.
  problem = '';
  entries = doc_entries (doc);
  if (isempty (entries))
    problem = 'a documented difference needs its doc entry {file, phrase}';
    return;
  endif
  for k = 1:numel (entries)
    e = entries{k};
    file = fullfile (fileparts (fileparts (mfilename ('fullpath'))), 'doc', e{1});
    if (! exist (file, 'file'))
      problem = sprintf ('doc/%s does not exist', e{1});
    elseif (isempty (strfind (fileread (file), e{2})))
      problem = sprintf ('doc/%s does not mention "%s"', e{1}, e{2});
    endif
    if (! isempty (problem)), return; endif
  endfor
endfunction

function entries = doc_entries (doc)
  % {file, phrase} or {{file, phrase}, ...} as a cell of pairs ({} if neither).
  entries = {};
  if (! iscell (doc) || isempty (doc))
    return;
  elseif (numel (doc) == 2 && ischar (doc{1}) && ischar (doc{2}))
    entries = {doc};
  elseif (all (cellfun (@(e) iscell (e) && numel (e) == 2 && ischar (e{1}) && ischar (e{2}), doc)))
    entries = doc(:)';
  endif
endfunction

function text = doc_label (doc)
  entries = doc_entries (doc);
  text = strjoin (cellfun (@(e) sprintf ('%s "%s"', e{1}, e{2}), entries, 'UniformOutput', false), ' + ');
endfunction

function c = causes_of (s)
  % The recorded causes of a Simulink rejection as a cell of strings.
  c = {};
  if (isfield (s, 'causes') && ! isempty (s.causes))
    c = s.causes;
    if (ischar (c)), c = {c}; endif
    c = c(:)';
  endif
endfunction

function [same, gap, detail] = trace_gap (ts, ys, sb, to, yo, tol, rel, label, sbo)
  same = false; gap = Inf;
  if (is_function_handle (yo)), yo = yo (); endif
  if (numel (ts) != numel (to))
    detail = sprintf ('%d Simulink output times, %d %s', numel (ts), numel (to), label);
    return;
  endif
  tgap = max ([0; abs(ts(:) - to(:))]);
  if (tgap > 1e-9 * max (1, max (abs (ts(:)))))
    detail = sprintf ('output times differ by %.3g', tgap);
    return;
  endif
  if (! isequal (size (ys), size (yo)))
    detail = sprintf ('output size %s in Simulink, %s %s', mat2str (size (ys)), mat2str (size (yo)), label);
    return;
  endif
  if (nargin < 9), sbo = signbit (yo) & yo == 0; endif
  [gap, problem] = value_gap (yo, sbo, ys, tol, rel);
  if (! isempty (problem))
    detail = sprintf ('%s vs Simulink: %s', label, problem);
    return;
  endif
  same = true;
  detail = sprintf ('max gap %.3g (tolerance %.3g)', gap, tol);
  if (! isempty (sb) && tol == 0), detail = [detail ', sign of zero equal']; endif
endfunction

function [t, y, sb] = simulink_trace (s)
  % tout and y of a recorded case, with NaN/Inf (written as null) and -0
  % restored from y_nonfinite and y_signbit.
  t = double (s.t(:));
  sz = double (s.y_size(:)');
  y = s.y;
  if (prod (sz) == 0)
    y = zeros (sz);
  elseif (! isnumeric (y) || numel (y) != prod (sz))
    % Every element non-finite: jsonencode wrote only nulls.
    y = NaN (sz);
  else
    y = reshape (double (y), sz);
  endif
  if (! isempty (s.y_nonfinite.index))
    values = str2double (strsplit (strtrim (s.y_nonfinite.text), ' '));
    y(double (s.y_nonfinite.index)) = values;
  endif
  sb = false (sz);
  if (prod (sz) > 0 && ! isempty (s.y_signbit)), sb = reshape (logical (s.y_signbit), sz); endif
  y(sb & y == 0) = -0;
endfunction

function [failures, summary] = check_library (library, suite, strict)
  % Library defaults audit: Simulink's dialog values of five blocks against
  % what Octave Blocks reports for the same blocks.  The BlockType and
  % every dialog value that both report must be equal (a failure in strict
  % mode); Simulink values Octave Blocks does not expose (data types,
  % state storage, code generation, reset and enable options) are listed
  % as not modelled, and Octave-only values (FIR FrameSize) as Octave
  % extensions.
  failures = {};
  names = fieldnames (library)';
  octave = struct ();
  try
    octave = ob_edge_case_models ('defaults', 'obedge_library');
  catch failure
    octave = struct ('failure', failure.message);
  end_try_catch
  equal_blocks = 0;
  for k = 1:numel (names)
    s = library.(names{k});
    problem = ''; note = ''; shared = {};
    if (! s.ok)
      problem = ['Simulink: ' first_line(s.error)];
    elseif (isfield (octave, 'failure'))
      problem = ['Octave: ' first_line(octave.failure)];
    elseif (! isfield (octave, names{k}) || ! octave.(names{k}).ok)
      problem = 'Octave Blocks does not add the block';
      if (isfield (octave, names{k})), problem = [problem ': ' first_line(octave.(names{k}).error)]; endif
    else
      o = octave.(names{k});
      sp = s.parameters; op = o.parameters;
      skeys = fieldnames (sp)'; okeys = fieldnames (op)';
      shared = intersect (skeys, okeys);
      differ = {};
      for j = 1:numel (shared)
        if (! strcmp (op.(shared{j}), sp.(shared{j})))
          differ{end+1} = sprintf ('%s (Simulink ''%s'', Octave ''%s'')', shared{j}, sp.(shared{j}), op.(shared{j})); %#ok<AGROW>
        endif
      endfor
      if (! strcmp (o.block_type, s.block_type))
        differ{end+1} = sprintf ('BlockType (Simulink %s, Octave %s)', s.block_type, o.block_type);
      endif
      if (isempty (shared))
        problem = 'no dialog value in common';
      elseif (! isempty (differ))
        problem = sprintf ('%d dialog value(s) differ: %s', numel (differ), strjoin (differ, '; '));
      endif
      note = sprintf ('BlockType %s and %d shared dialog values equal (%s); not modelled: %d (%s)', ...
                      s.block_type, numel (shared), strjoin (shared, ', '), numel (setdiff (skeys, okeys)), ...
                      strjoin (setdiff (skeys, okeys), ', '));
      extensions = setdiff (okeys, skeys);
      if (! isempty (extensions)), note = [note '; Octave extensions: ' strjoin(extensions, ', ')]; endif
    endif
    id = ['library ' names{k}];
    if (isempty (problem))
      equal_blocks += 1;
      ob_test_accuracy (suite, id, 'match', 0, 0, note);
    elseif (strict)
      failures{end+1} = sprintf ('%s: %s', id, problem); %#ok<AGROW>
      ob_test_accuracy (suite, id, 'match', Inf, 0, ['FAILED: ' problem]);
    else
      ob_test_accuracy (suite, id, 'pending', NaN, NaN, ['provisional: ' problem]);
    endif
  endfor
  summary = sprintf ('Library defaults: %d of %d blocks equal on every shared dialog value', equal_blocks, numel (names));
endfunction

% ---- Expectations -----------------------------------------------------------

function x = expectations ()
  % One entry per case id of ob_edge_case_models.  V: Octave runs and gives
  % y at the times t within tol (0: exact with the sign of zero; 'rel': per
  % column relative); R: Octave rejects with a message matching the pattern
  % (and the identifier, when given); S: Simulink-only case.  The fifth
  % argument is the Simulink class (see the header).
  % Simulink's outcomes pinned below ('sy', 'sreject', 'scause', 'slinmod')
  % are those of simulink-edge-cases-reference.json (GitHub run
  % 49829098467).  'stol' (Octave Blocks against Simulink, and a D pin) is
  % 0 where the gap measured on Windows and Linux Octave 11.3.0 is 0, and
  % otherwise no looser than the power of ten at or above 100 times that
  % gap (nor than the analytic tol), so a change in either product shows;
  % the drift check of the live workflow pins the Simulink side exactly
  % between runs.  Doc
  % entries of the documented differences ('D'):
  limits_doc = {'LIMITATIONS.md', 'Saturation, Dead Zone and Switch parameters'};
  nonfinite_doc = {'LIMITATIONS.md', '| Nonfinite signals |'};
  signed_doc = {'LIMITATIONS.md', '| Signed zeros |'};
  domain_doc = {'LIMITATIONS.md', '| Real domains of math blocks |'};
  grid_doc = {'LIMITATIONS.md', '| Run interval and fixed-step grid |'};
  x = {};
  % ---- A. Saturation, Dead Zone, Switch
  t = tg (0, 0.25, 1.5); u = t - 0.5;
  x{end+1} = V ('sat_equal_limits', t, 0.3 * ones (size (t)), 0, 'N');
  x{end+1} = V ('sat_at_limits', t, [min(max(u, -0.25), 0.5), u], 0, 'N');
  finite = 'Saturation\) needs a nonempty finite real numeric value';
  ordered = 'value must be ordered \[lower upper\] limits';
  t = tg (0, 0.25, 1);
  x{end+1} = R ('sat_inf_upper', finite, '', 'D', 'doc', limits_doc, 'st', t, 'sy', min (max (t, 0.5), Inf));
  x{end+1} = R ('sat_neg_inf_lower', finite, '', 'D', 'doc', limits_doc, 'st', t, 'sy', min (t, 0.5));
  cross = 'Simulink:dialog:ParameterCrossValidationFailure';
  x{end+1} = R ('sat_lower_gt_upper', ordered, '', 'E', 'sreject', cross, 'scause', '"LowerLimit <= UpperLimit"');
  x{end+1} = R ('sat_vector_limits', ordered, '', 'D', 'doc', limits_doc, 'st', [0; 0.5; 1], ...
                'sy', repmat ([-1 1 3], 3, 1));
  x{end+1} = R ('sat_vector_limits_scalar_in', ordered, '', 'D', 'doc', limits_doc, 'st', t, ...
                'sy', [min(max(t, 0), 0.5), min(max(t, 0.25), 1)]);
  t = tg (0, 0.25, 2); u = t - 1;
  x{end+1} = V ('dz_edges', t, [dead_zone(u, -0.5, 0.5), u], 0, 'N');
  x{end+1} = V ('dz_zero_width', t, dead_zone (u, 0, 0), 0, 'N');
  x{end+1} = R ('dz_inverted', ['Dead Zone\) ' ordered], '', 'E', 'sreject', cross, ...
                'scause', '"LowerValue <= UpperValue"');
  criteria = {'ge', 'gt', 'ne'};
  thresholds = [0 1];
  controls = [-1, -0, 0, eps, 1];
  control_ids = {'m1', 'mz', 'z', 'eps', 'p1'};
  t = [0; 0.5; 1];
  for a = 1:3
    for b = 1:2
      for k = 1:5
        u2 = controls(k); T = thresholds(b);
        switch (criteria{a})
          case 'ge', pass = u2 >= T;
          case 'gt', pass = u2 > T;
          otherwise, pass = u2 != 0;
        endswitch
        y = 3 - 2 * pass;
        x{end+1} = V (sprintf ('sw_%s_t%d_%s', criteria{a}, T, control_ids{k}), t, y * ones (3, 1), 0, 'N'); %#ok<AGROW>
      endfor
    endfor
  endfor
  % Simulink expands the scalar data inputs to the vector control.
  x{end+1} = R ('sw_vector_u2', 'control input 2 must be scalar or match the data shape', '', 'D', ...
                'doc', limits_doc, 'st', t, 'sy', repmat ([3 1 1], 3, 1));
  x{end+1} = R ('sw_nan_threshold', 'Switch\) needs a nonempty finite real numeric value', '', 'E', ...
                'sreject', 'Simulink:Parameters:InvParamSetting', 'scause', 'supports only finite values');
  x{end+1} = V ('sat_vector_in', t, repmat ([-0.25 -0.25 0 0.5 0.5], 3, 1), 0, 'N');
  x{end+1} = V ('dz_vector_in', t, repmat ([-0.5 0 0 0 0.5], 3, 1), 0, 'N');
  x{end+1} = V ('sw_vec_ge', t, repmat ([4 2 3], 3, 1), 0, 'N');
  x{end+1} = V ('sw_vec_gt', t, repmat ([4 5 3], 3, 1), 0, 'N');
  x{end+1} = V ('sw_vec_ne', t, repmat ([1 5 3], 3, 1), 0, 'N');
  nonfinite = @(type, port) sprintf ('%s block \\d+ input %d must be a nonempty finite real numeric matrix', type, port);
  % Simulink propagates NaN through Saturation and Dead Zone, clamps +-Inf
  % in Saturation, passes -Inf through Dead Zone, and with u2 >= Threshold
  % a NaN or -Inf control selects input 3.  (Outputs: the block, then its
  % non-finite source.)
  t = [0; 0.5; 1];
  row = @(v) repmat (v, 3, 1);
  x{end+1} = R ('nan_sat', nonfinite ('Saturation', 1), '', 'D', 'doc', nonfinite_doc, 'st', t, 'sy', row ([NaN NaN]));
  x{end+1} = R ('nan_dz', nonfinite ('Dead Zone', 1), '', 'D', 'doc', nonfinite_doc, 'st', t, 'sy', row ([NaN NaN]));
  x{end+1} = R ('nan_sw_data', nonfinite ('Switch', 1), '', 'D', 'doc', nonfinite_doc, 'st', t, 'sy', row (NaN));
  x{end+1} = R ('nan_sw_ctrl', nonfinite ('Switch', 2), '', 'D', 'doc', nonfinite_doc, 'st', t, 'sy', row (3));
  x{end+1} = R ('nan_inf_sat', nonfinite ('Saturation', 1), '', 'D', 'doc', nonfinite_doc, 'st', t, ...
                'sy', row ([-0.5 -Inf]));
  x{end+1} = R ('nan_inf_dz', nonfinite ('Dead Zone', 1), '', 'D', 'doc', nonfinite_doc, 'st', t, 'sy', row ([-Inf -Inf]));
  x{end+1} = R ('nan_inf_div_sat', nonfinite ('Saturation', 1), '', 'D', 'doc', nonfinite_doc, 'st', t, ...
                'sy', row ([0.5 Inf]));
  x{end+1} = R ('nan_inf_sw_ctrl', nonfinite ('Switch', 2), '', 'D', 'doc', nonfinite_doc, 'st', t, 'sy', row (3));
  t = (0:0.1:1)';
  x{end+1} = V ('zc_sat_ode45', t, sat_integral (t, 0.5), 1e-9, 'N', 'stol', 1e-13);
  x{end+1} = V ('zc_switch_ode45', t, max (0, t - 0.5), 1e-9, 'N', 'stol', 1e-13);
  x{end+1} = V ('zc_sat_ode4', tg (0, 0.1, 1), sat_integral (t, 0.5), 1e-12, 'N', 'stol', 1e-14);
  % Octave's RK4 end stage at the switch instant t = 0.5 already sees
  % u = 1, which adds h/6 from t = 0.5 on; Simulink's ode4 does the same
  % (run 49829098467: gap 6.9e-17).
  x{end+1} = V ('zc_switch_ode4', tg (0, 0.1, 1), max (0, t - 0.5) + (t >= 0.5 - 1e-9) * 0.1 / 6, 1e-12, ...
                'N', 'stol', 1e-15, 'note', 'RK4 end stage at the switch instant adds h/6, as in Simulink ode4');
  x{end+1} = V ('zc_sat_vector_ode45', t, [sat_integral(t, 0.5), sat_integral(2 * t, 0.5) / 2], 1e-9, 'N', ...
                'stol', 1e-13);

  % ---- B. Sources and the time grid
  t = tg (0, 0.25, 2);
  x{end+1} = V ('step_t0', t, [ones(size (t)), t], 1e-12, 'N', 'stol', 0);
  % Simulink's ode4 k4 stage at t = 2 sees the new Step value: + h/6.
  x{end+1} = V ('step_at_stop', t, [double(t >= 2), zeros(size (t))], 1e-12, 'D', 'stol', 0, ...
                'doc', {'ADVANCED_EXTENSIONS.md', 'ode4 with a Step transition exactly on the grid'}, ...
                'sy', [double(t >= 2), (t >= 2) * 0.25 / 6]);
  x{end+1} = V ('step_after_stop', t, zeros (numel (t), 2), 1e-12, 'N', 'stol', 0);
  t = tg (1, 0.25, 3);
  x{end+1} = V ('step_before_start', t, [ones(size (t)), t - 1], 1e-12, 'N', 'stol', 0);
  % Fixed-step runs end exactly at StopTime in Octave Blocks; Simulink ends
  % at the last multiple of FixedStep not after StopTime.
  t = tg (0, 0.1, 1.05); ts = t(1:end-1);
  x{end+1} = V ('grid_stop_not_multiple', t, [t t], 1e-12, 'D', 'stol', 1e-15, 'note', 'tout ends with StopTime 1.05', ...
                'doc', grid_doc, 'st', ts, 'sy', [ts ts]);
  t = tg (0, 0.3, 1); ts = t(1:end-1);
  x{end+1} = V ('grid_h_not_divisor', t, [t t], 1e-12, 'D', 'stol', 1e-15, 'note', 'tout ends with StopTime 1', ...
                'doc', grid_doc, 'st', ts, 'sy', [ts ts]);
  t = [0; 1];
  x{end+1} = V ('grid_h_gt_span', t, [t t], 1e-12, 'D', 'stol', 0, 'note', 'one step to StopTime', ...
                'doc', grid_doc, 'st', 0, 'sy', [0 0]);
  % Simulink runs a zero-length interval and logs one sample at StartTime.
  x{end+1} = R ('grid_start_eq_stop', 'settings must be finite \[start stop step\], stop > start', '', 'D', ...
                'doc', grid_doc, 'st', 1, 'sy', [1 0]);
  t = tg (0, 0.25, 2);
  x{end+1} = V ('grid_timespan_scalar', t, [t t], 1e-12, 'N', 'stol', 0, 'note', 'sim (model, 2) stops at 2');
  t = tg (0, 0.3, 1.5);
  x{end+1} = V ('grid_discrete_auto', t, (1:6)', 0, 'N');
  x{end+1} = V ('grid_discrete_auto_ode4', t, (1:6)', 0, 'N');
  t = tg (1e6, 0.1, 1e6 + 1);
  x{end+1} = V ('grid_large_origin', t, [t, t - 1e6], 1e-9, 'N', 'rel', true, 'ttol', 1e-9);
  t = [0; 0.5; 0.7; 2];
  % Octave Blocks passes output times to sim as a time vector, which sets
  % the run to [0 2]; Simulink's OutputTimes beyond StopTime 1 is an error.
  x{end+1} = V ('grid_output_times_beyond', t, [t t], 1e-9, 'D', ...
                'note', 'pinned: Octave Blocks extends the run to the last output time', ...
                'doc', grid_doc, 'sreject', 'Simulink:ConfigSet:OutputTimesOutOfBounds');

  % ---- C. Transport Delay
  delay_positive = 'Transport Delay delay must be a positive finite real scalar';
  t = tg (0, 0.1, 1);
  % Simulink: delay 0 is a direct feedthrough (with a warning).
  x{end+1} = R ('td_zero_delay', delay_positive, '', 'D', 'stol', 1e-15, 'st', t, 'sy', [t, t.^2 / 2], ...
                'doc', {'LIMITATIONS.md', 'A Transport Delay of 0'});
  x{end+1} = R ('td_negative_delay', delay_positive, '', 'E', 'sreject', 'Simulink:blocks:TDelayNegDelayErr');
  t = tg (0, 0.1, 2);
  x{end+1} = V ('td_beyond_horizon', t, [3 * ones(size (t)), 3 * t], 1e-12, 'N', 'stol', 1e-13);
  t = tg (0, 0.1, 1);
  d = max (0, t - 0.1);
  x{end+1} = V ('td_delay_eq_h', t, [d, d.^2 / 2], 1e-12, 'N', 'stol', 1e-15, 'note', 'analytic; exact Hermite history');
  d = max (0, t - 0.3);
  x{end+1} = V ('td_delay_eq_3h', t, [d, d.^2 / 2], 1e-12, 'N', 'stol', 1e-15, 'note', 'analytic; exact Hermite history');
  % Simulink interpolates the history linearly: s (h - s) = 0.0025 more
  % from t = 0.3 on (s = 0.05).
  x{end+1} = V ('td_quadratic_offgrid', t, max (0, t - 0.25).^2, 1e-12, 'D', 'stol', 1e-15, ...
                'note', 'analytic; cubic Hermite history', ...
                'doc', {'ADVANCED_EXTENSIONS.md', '| History interpolation | Linear | Cubic Hermite |'}, ...
                'sy', max (0, t - 0.25).^2 + 0.0025 * (t > 0.25));
  t = tg (0, 0.1, 0.5);
  K = [1 2; 3 4]; before = t < 0.2 - 1e-9;
  % Simulink holds InitialOutput until t exceeds T = 0.2.
  through = t < 0.2 + 1e-9;
  x{end+1} = V ('td_matrix_ic', t, before * K(:)' + (! before) .* ((t - 0.2) * K(:)'), 1e-12, 'D', 'stol', 1e-15, ...
                'note', 'Octave outputs u(t0) at t0 + T (right-continuous)', ...
                'doc', {'ADVANCED_EXTENSIONS.md', '| Sample at exactly `start + T` |'}, ...
                'sy', through * K(:)' + (! through) .* ((t - 0.2) * K(:)'));

  % ---- D. States
  IC = [1 2; 3 4]; U = [1 -1; 0.5 2];
  t = tg (0, 0.25, 1);
  x{end+1} = V ('int_matrix_ic_ode4', t, IC(:)' + t * U(:)', 1e-12, 'N', 'stol', 0);
  x{end+1} = V ('int_matrix_ic_ode45', t, IC(:)' + t * U(:)', 1e-8, 'N', 'stol', 1e-12);
  x{end+1} = V ('int_limit_equal', t, 0.5 * ones (size (t)), 0, 'D', 'note', 'the initial condition is clipped', ...
                'doc', {{'SIMULINK_API.md', '`LowerSaturationLimit` equal to `UpperSaturationLimit`'}, ...
                        {'LIMITATIONS.md', '| Integrator limits and conditional controls |'}}, ...
                'sreject', 'SimulinkBlocks:Integrator:InvalidParameter');
  x{end+1} = V ('int_limit_inf', t, -t, 1e-12, 'N', 'stol', 0);
  t = tg (0, 0.25, 2);
  % Simulink gates each RK4 stage on its own state and reaches the bound
  % one step later: 1/24 at t = 1.
  x{end+1} = V ('int_limit_upper_inf', t, max (0, 1 - t), 1e-12, 'D', 'stol', 1e-15, ...
                'doc', {'ADVANCED_EXTENSIONS.md', '| ode4 step that reaches a limit |'}, ...
                'sy', max (0, 1 - t) + (abs (t - 1) < 1e-9) / 24);
  t = tg (0, 0.25, 1);
  x{end+1} = V ('ud_matrix_ic', t, [IC(:)'; repmat([5 7 6 8], 4, 1)], 0, 'N');
  t = tg (0, 0.1, 2);
  % Octave Blocks computes the Sum from its inputs' initial values at every
  % output time; in Simulink it inherits the Unit Delay's [0.5 0.3] rate and
  % outputs 0 until its first hit at 0.3.
  counter = 1 + max (0, floor ((t - 0.3) / 0.5 + 1e-9));
  x{end+1} = V ('ud_offset', t, counter, 0, 'D', ...
                'doc', {'LIMITATIONS.md', '| Sample-time inheritance |'}, 'sy', counter .* (t >= 0.3 - 1e-9));
  x{end+1} = V ('dti_offset', t, 0.4 * max (0, floor ((t - 0.1) / 0.4 + 1e-9)), 1e-12, 'N', 'stol', 0);
  t = tg (0, 0.25, 2); k = round (t / 0.25);
  x{end+1} = V ('dly_length3', t, [(k >= 3) .* (k - 2) - (k < 3), k + 1], 0, 'N');
  % Simulink: DelayLength 0 is a direct feedthrough.
  x{end+1} = R ('dly_length0', 'DelayLength must be a positive integer', 'ob_simulink:InvalidParameter', 'D', ...
                'doc', {'SIMULINK_API.md', 'a zero or non-integer length is refused'}, ...
                'st', tg (0, 0.25, 1), 'sy', (1:5)');
  t = tg (0, 0.25, 1.5);
  x{end+1} = V ('mem_counter', t, [5; (1:6)'], 0, 'N');
  % Simulink: the input at the previous major step, InitialCondition 5 first.
  t = tg (0, 0.25, 1);
  x{end+1} = R ('mem_continuous', 'Memory is supported only in discrete models', 'ob_simulink:UnsupportedFeature', ...
                'D', 'doc', {'LIMITATIONS.md', 'Memory runs only in models without continuous states'}, ...
                'st', t, 'sy', [5; t(1:end-1)]);

  % ---- E. Solvers
  t = (0:0.01:1)';
  stiff = 2 - exp (-t) - exp (-1e4 * t);
  x{end+1} = V ('stiff_ss_ode15s', t, stiff, 1e-6, 'N', 'ida', true);
  x{end+1} = S ('stiff_ss_ode45', 'exact', 't', t, 'y', stiff, 'stol', 1e-6);
  x{end+1} = V ('vdp_ode15s', (0:0.5:20)', @vdp_reference, 1e-4, 'N', 'ida', true, 'stol', 1e-5, ...
                'note', 'against Octave ode45 on the same equations at RelTol 1e-10');
  x{end+1} = S ('vdp_ode45', 'vdp45', 'stol', 1e-6);
  t = (0:0.1:2)';
  first_order = 1 - exp (-t);
  % solver, solver that runs in Octave Blocks, needs IDA, Simulink stol
  solvers = {'ode45', '', false, 1e-9; 'ode23', 'ode45', false, 1e-8; 'ode113', 'ode45', false, 1e-9; ...
             'ode15s', '', true, 1e-7; 'ode23s', 'ode15s', true, 1e-6; 'ode23t', 'ode15s', true, 1e-6; ...
             'ode23tb', 'ode15s', true, 1e-6; 'VariableStepAuto', '', false, 1e-9};
  for k = 1:rows (solvers)
    id = ['solver_' lower(solvers{k, 1})];
    if (isempty (solvers{k, 2}))
      x{end+1} = V (id, t, first_order, 1e-6, 'N', 'ida', solvers{k, 3}, 'stol', solvers{k, 4}, ...
                    'nowarn', 'is not implemented'); %#ok<AGROW>
    else
      x{end+1} = V (id, t, first_order, 1e-6, 'N', 'ida', solvers{k, 3}, 'stol', solvers{k, 4}, ...
                    'warn', sprintf ('Solver ''%s'' is not implemented in Octave Blocks; this run uses %s', ...
                                     solvers{k, 1}, solvers{k, 2}), ...
                    'warn_id', 'ob_simulink:SolverSubstituted'); %#ok<AGROW>
    endif
  endfor
  ta = (0:0.04:2)';
  % Simulink R2026b picks ode3 (Bogacki-Shampine) at the same step 0.04;
  % Octave Blocks runs RK4.  The gap (1.02e-6 recorded) is bounded.
  x{end+1} = V ('solver_fixedstepauto', ta, 1 - exp (-ta), 1e-6, 'D', 'stol', 1e-14, ...
                'note', 'Octave Blocks: 50 steps of 0.04', 'dmax', 1.1e-6, ...
                'doc', {'LIMITATIONS.md', 'Simulink R2026b picks `ode3` for `FixedStepAuto`'}, ...
                'sy', bogacki_shampine (@(y) 1 - y, 0, ta));
  x{end+1} = V ('tol_tight', t, first_order, 1e-6, 'N', 'stol', 1e-12);
  x{end+1} = V ('tol_loose', t, first_order, 1e-2, 'N', 'stol', 1e-6);
  x{end+1} = S ('tol_maxstep_tiny', 'exact', 't', (0:0.01:0.05)', 'y', 1 - exp (-(0:0.01:0.05)'), 'stol', 1e-11);
  td = (0:0.2:10)';
  x{end+1} = V ('default_tf', td, 1 - exp (-td), 1e-3, 'default', 'rel', true, ...
                'note', 'default settings: Octave Blocks output grid pinned');
  x{end+1} = V ('default_sine_int', td, 1 - cos (td), 1e-3, 'default', 'rel', true, 'stol', 1e-7, ...
                'note', 'default settings: Octave Blocks output grid pinned');

  % ---- F. External inputs and From Workspace
  t = tg (0, 0.25, 1);
  u = interp1 ([0 0.5 1], [0 1 0.5], t);
  integral = (t <= 0.5) .* t.^2 + (t > 0.5) .* (0.25 + (t - 0.5) - (t - 0.5).^2 / 2);
  x{end+1} = V ('ext_ode4', t, [u integral], 1e-12, 'N', 'stol', 0);
  x{end+1} = V ('ext_ode45', t, [u integral], 1e-9, 'N', 'stol', 1e-13);
  x{end+1} = V ('ext_single_sample', t, 5 * ones (size (t)), 0, 'N');
  t = tg (0, 0.1, 1);
  x{end+1} = V ('ext_extrapolation', t, (t - 0.2) / 0.3, 1e-12, 'N', 'stol', 1e-13);
  t = tg (0, 0.25, 1);
  % Octave Blocks splits the RK4 step at the jump (exact integral);
  % Simulink's k4 stage at t = 0.5 samples the later row: + 1/24 from 0.5.
  x{end+1} = V ('ext_repeated_time', t, [double(t >= 0.5), max(0, t - 0.5)], 1e-12, 'D', 'stol', 1e-15, ...
                'note', 'output column: the later sample of a repeated time wins; integral exact', ...
                'doc', {'LIMITATIONS.md', '| Input knots under fixed-step solvers |'}, ...
                'sy', [double(t >= 0.5), (t >= 0.5) .* (t - 0.5 + 1/24)]);
  % Simulink rejects this M-by-N-by-T structure (2x2x2 values, dimensions
  % [2 2], 2 time points), which Octave Blocks reads; the recorded cause
  % names the dimensions field, and why it does not match (the Inport's
  % inherited dimensions, or 2 time points against a first dimension of
  % 2) is not established by this one case.  No numbers are compared.
  x{end+1} = V ('ext_struct_matrix', t, [1 3 2 4] + 4 * t, 1e-12, 'D', ...
                'doc', {'LIMITATIONS.md', 'rejected the one matrix-valued `ExternalInput` structure recorded'}, ...
                'sreject', 'Simulink:SimInput:NonDatasetRootInportError', ...
                'scause', 'must match the dimensions of the signal stored in the values field');
  % Both reject this model: Simulink because In1 interpolates (the pinned
  % cause), Octave Blocks always.  With Interpolate off Simulink plays an
  % untimed structure one sample per step; that capability gap is
  % documented, not compared (LIMITATIONS.md, External input data).
  x{end+1} = R ('ext_untimed_struct', 'structure without time', 'ob_simulink:UnsupportedFeature', 'E', ...
                'sreject', 'Simulink:SimInput:NonDatasetRootInportError', 'scause', 'turn off interpolation');
  x{end+1} = S ('ext_timeseries', 'exact', 't', t, 'y', t, 'stol', 0);
  t = tg (0, 0.1, 1.5);
  x{end+1} = V ('fws_interp_extrap', t, 1 + 2 * t, 1e-12, 'N', 'stol', 1e-13);
  x{end+1} = V ('fws_interp_hold', t, 1 + 2 * min (t, 1), 1e-12, 'N', 'stol', 1e-13);
  held = 1 + (t >= 0.5 - 1e-9) + (t >= 1 - 1e-9);
  x{end+1} = V ('fws_nointerp_hold', t, held, 0, 'N');
  x{end+1} = V ('fws_nointerp_zero', t, held .* (t <= 1 + 1e-9), 0, 'N');
  sample = 0.1 + 0.3 * floor ((t - 0.1) / 0.3 + 1e-9);
  x{end+1} = V ('fws_sampled_offset', t, (t >= 0.1 - 1e-9) .* (1 + 2 * sample), 1e-12, 'N', 'stol', 1e-13);
  x{end+1} = V ('fws_cyclic_untimed', tg (0, 0.25, 2), repmat ([1; 2; 3], 3, 1), 0, 'N');
  t = (0:0.25:1)';
  x{end+1} = V ('fws_into_int_ode45', t, t + t.^2, 1e-9, 'N', 'stol', 1e-12);

  % ---- G. Multirate (Unit Delay output: the input at the previous hit)
  t = tg (0, 0.1, 1.2);
  y1 = 0.2 * max (0, floor (t / 0.2 + 1e-9) - 1);
  y2 = 0.3 * max (0, floor (t / 0.3 + 1e-9) - 1);
  x{end+1} = V ('mr_two_rates', t, [y1 y2], 1e-12, 'N', 'stol', 0);
  x{end+1} = V ('mr_two_rates_sum', t, [y1 y2 y1 + y2], 1e-12, 'N', 'stol', 1e-15);
  n1 = max (0, floor ((t - 0.1) / 0.2 + 1e-9) + 1);
  n2 = max (0, floor ((t - 0.1) / 0.3 + 1e-9) + 1);
  x{end+1} = V ('mr_offsets', t, [(n1 >= 2) .* (0.1 + 0.2 * (n1 - 2)), (n2 >= 2) .* (0.1 + 0.3 * (n2 - 2))], ...
                1e-12, 'N', 'stol', 0);
  t = tg (0, 0.05, 1.2);
  x{end+1} = V ('mr_zoh_offset', t, (t >= 0.1 - 1e-9) .* (0.1 + 0.25 * floor ((t - 0.1) / 0.25 + 1e-9)), 1e-12, ...
                'N', 'stol', 1e-13);

  % ---- H. Multiport Switch and MinMax
  t = [0; 0.5; 1];
  x{end+1} = R ('mps_nan_control', 'input 2 must be a nonempty finite real numeric matrix', '', 'E', ...
                'sreject', 'Simulink:SampleTime:ErrorInParamInit', 'scause', 'control port value');
  x{end+1} = V ('mps_control_below_int', t, 10 * ones (3, 1), 0, 'N');
  x{end+1} = V ('mps_control_negzero', t, 10 * ones (3, 1), 0, 'N');
  % Simulink's MinMax ignores a NaN input (unless all are NaN): max/min(NaN, 1) = 1.
  x{end+1} = R ('minmax_nan_max', 'input 1 must be a nonempty finite real numeric matrix', '', 'D', ...
                'doc', nonfinite_doc, 'st', t, 'sy', ones (3, 1));
  x{end+1} = R ('minmax_nan_min', 'input 1 must be a nonempty finite real numeric matrix', '', 'D', ...
                'doc', nonfinite_doc, 'st', t, 'sy', ones (3, 1));
  % Signed zeros: Simulink returns the later input on ties (+0, +0, -0
  % below).  Octave Blocks' scalar expansion adds +0 to every input, which
  % turns -0 into +0 before the comparison (and its max keeps the earlier
  % input on ties, min the later one), so it gives +0 for all three: the
  % first two agree only because the -0 is erased.  Preserving -0 in the
  % expansion alone would flip minmax_zeros_max; with the tie rule of max
  % changed as well all three would agree (LIMITATIONS.md, Signed zeros).
  x{end+1} = V ('minmax_zeros_max', t, zeros (3, 1), 0, 'N', 'note', 'both +0 (the expansion erases -0)');
  x{end+1} = V ('minmax_zeros_min', t, zeros (3, 1), 0, 'N', 'note', 'both +0 (the expansion erases -0)');
  x{end+1} = V ('minmax_zeros_max_rev', t, zeros (3, 1), 0, 'D', 'note', 'pinned: +0', ...
                'doc', signed_doc, 'sy', -zeros (3, 1));

  % ---- I. Math domain grid
  c = @(v) v * ones (3, 1);
  % Outside the real domain Octave's sqrt, log and asin return complex
  % values; Simulink keeps the signal real (NaN, NaN, and asin of the input
  % saturated to 1) and warns.
  x{end+1} = V ('math_sqrt_neg', t, c (0), 0, 'D', 'imag', 1, 'note', 'Octave returns 0+1i', ...
                'doc', domain_doc, 'sy', c (NaN));
  % Simulink's Sqrt outputs +0 for a constant -0 input.
  x{end+1} = V ('math_sqrt_negzero', t, c (-0), 0, 'D', 'doc', signed_doc, 'sy', c (0));
  x{end+1} = V ('math_log_zero', t, c (-Inf), 0, 'N');
  x{end+1} = V ('math_log_neg', t, c (0), 0, 'D', 'imag', pi, 'note', 'Octave returns 0+pi i', ...
                'doc', domain_doc, 'sy', c (NaN));
  x{end+1} = V ('math_exp_overflow', t, c (Inf), 0, 'N');
  x{end+1} = R ('math_reciprocal_negzero', 'Math function ''reciprocal'' is not on the Octave path', ...
                'ob_simulink:InvalidParameter', 'D', 'doc', {'LIMITATIONS.md', '| Math Function operators |'}, ...
                'st', t, 'sy', c (-Inf));
  x{end+1} = V ('math_asin_domain', t, c (pi / 2), 1e-15, 'D', 'imag', -acosh (1.5), ...
                'note', 'Octave returns pi/2 - acosh(1.5) i', 'doc', domain_doc, 'stol', 0, 'sy', c (pi / 2));
  x{end+1} = V ('math_div_00', t, c (NaN), 0, 'N');
  x{end+1} = V ('math_div_10', t, c (Inf), 0, 'N');
  x{end+1} = V ('math_div_m10', t, c (-Inf), 0, 'N');
  % Simulink's atan2 returns +0 whenever both inputs are zero; Octave
  % Blocks follows IEEE 754 (-pi, pi, -0).
  x{end+1} = V ('math_atan2_mz_mz', t, c (-pi), 0, 'D', 'doc', signed_doc, 'sy', c (0));
  x{end+1} = V ('math_atan2_pz_mz', t, c (pi), 0, 'D', 'doc', signed_doc, 'sy', c (0));
  x{end+1} = V ('math_atan2_mz_pz', t, c (-0), 0, 'D', 'doc', signed_doc, 'sy', c (0));
  % Simulink's Fcn block does not accept round (Simulink:blocks:FcnBlkSyntaxErr);
  % Octave Blocks' Fcn calls any Octave function.  The Octave side keeps
  % its analytic ties-away-from-zero values; Simulink's Rounding Function
  % gives round(2.5) = 3 (math_rounding_block).
  fcn_doc = {'LIMITATIONS.md', 'Simulink''s Fcn block rejects'};
  fcn_syntax = 'Simulink:blocks:FcnBlkSyntaxErr';
  x{end+1} = V ('math_round_p25', t, c (3), 0, 'D', 'doc', fcn_doc, 'sreject', fcn_syntax);
  x{end+1} = V ('math_round_m25', t, c (-3), 0, 'D', 'doc', fcn_doc, 'sreject', fcn_syntax);
  x{end+1} = V ('math_round_m05', t, c (-1), 0, 'D', 'doc', fcn_doc, 'sreject', fcn_syntax);
  x{end+1} = V ('math_round_m04', t, c (-0), 0, 'D', 'doc', fcn_doc, 'sreject', fcn_syntax);
  x{end+1} = R ('math_rounding_block', 'Rounding Function'' is not supported', 'ob_simulink:UnsupportedBlock', ...
                'D', 'doc', {'LIMITATIONS.md', '| Math Function operators |'}, 'st', t, 'sy', c (3));

  % ---- J. Data types (pinned Octave Blocks results)
  % Simulink applies its data-type rules: Gain gives a double 200, the
  % uint8 Sum wraps to 44 (with a warning), a logical Constant runs.
  dtype_doc = {'LIMITATIONS.md', '| Non-double data types |'};
  x{end+1} = V ('dtype_int8_gain', t, c (127), 0, 'D', 'class', 'int8', 'note', 'pinned: int8 saturates', ...
                'doc', dtype_doc, 'sclass', 'double', 'sy', c (200));
  x{end+1} = V ('dtype_uint8_sum', t, c (255), 0, 'D', 'class', 'uint8', 'note', 'pinned: uint8 saturates', ...
                'doc', dtype_doc, 'sclass', 'uint8', 'sy', c (44));
  x{end+1} = R ('dtype_bool_gain', 'Constant\) needs a nonempty finite real numeric value', '', 'D', ...
                'doc', dtype_doc, 'st', t, 'sy', c (2));
  x{end+1} = V ('dtype_single_gain', t, c (double (2 * single (1/3))), 0, 'N', 'class', 'single');

  % ---- K. Algebraic loops
  x{end+1} = V ('loop_simple', t, c (2/3), 1e-10, 'N', 'stol', 0);
  x{end+1} = R ('loop_singular', 'singular algebraic Jacobian', '', 'E', ...
                'sreject', 'Simulink:Engine:AlgLoopTroubleInFixedStepNoSolverSwitch');
  % Simulink solves these loops (with an algebraic-loop warning).
  loop_doc = {'LIMITATIONS.md', '| Algebraic loops |'};
  unsupported = 'algebraic loop contains unsupported block \d+ ''Sat'' \(Saturation\)';
  x{end+1} = R ('loop_sat_inactive', unsupported, '', 'D', 'doc', loop_doc, 'st', t, 'sy', c (2/3), 'stol', 0);
  x{end+1} = R ('loop_sat_active', unsupported, '', 'D', 'doc', loop_doc, 'st', t, 'sy', c (0.5), 'stol', 0);
  x{end+1} = R ('loop_matrix_gain', 'output shape must match algebraic_initial', '', 'D', 'doc', loop_doc, ...
                'st', t, 'sy', 0.75 * ones (3, 2), 'stol', 0);

  % ---- L. Conditional subsystems and resets
  t = tg (0, 0.25, 1);
  x{end+1} = V ('reset_at_start_rising', t, t, 1e-12, 'N', 'stol', 0);
  x{end+1} = V ('reset_at_start_either', t, t, 1e-12, 'N', 'stol', 0);
  x{end+1} = R ('fcall_add_block', 'Function-Call Subsystem'' is not supported', 'ob_simulink:UnsupportedBlock', ...
                'D', 'doc', {'LIMITATIONS.md', '| Function-call and broader subsystem families |'});
  t = tg (0, 0.1, 1);
  % Sampled controls on a 1e-9 zero plateau: both agree for Enable and
  % under ode4 for Trigger; under ode45 with zero-crossing detection
  % Simulink also executes on the departure from the plateau.
  x{end+1} = V ('plateau_enable_ode4', t, t .* (t > 0.5 + 1e-6), 1e-12, 'N', 'stol', 0);
  x{end+1} = V ('plateau_enable_ode45', (0:0.1:1)', t .* (t > 0.5 + 1e-6), 1e-12, 'N', 'stol', 1e-15);
  x{end+1} = V ('plateau_trigger_ode4', t, 0.5 * (t >= 0.5 - 1e-9), 1e-12, 'N', 'stol', 0);
  x{end+1} = V ('plateau_trigger_ode45', (0:0.1:1)', 0.5 * (t >= 0.5 - 1e-9), 1e-12, 'D', 'stol', 0, ...
                'doc', {'CONDITIONAL.md', 'executes again when the control leaves the plateau'}, ...
                'sy', 0.5 * (t >= 0.5 - 1e-9) + 1e-9 * (t >= 0.6 - 1e-9));
  % Simulink executes when any element of the vector enable is positive.
  x{end+1} = R ('venable_vector', 'conditional control must be a finite real scalar', '', 'D', ...
                'doc', {{'CONDITIONAL.md', 'any element of a vector enable'}, ...
                        {'LIMITATIONS.md', '| Integrator limits and conditional controls |'}}, 'st', tg (0, 0.25, 1), ...
                'sy', tg (0, 0.25, 1));

  % ---- M. Linearization
  % Simulink's linmod drops the delay (Pade order 0) and freezes discrete
  % states with a warning; ob_linearize refuses both.
  linmod_doc = {'COMPATIBILITY_GAPS.md', 'Simulink''s `linmod` instead'};
  x{end+1} = R ('linmod_transport_delay', 'TD \(Transport Delay\) holds discrete, delay or conditional state', ...
                'ob_linearize:unsupported', 'D', 'doc', linmod_doc, 'slinmod', struct ('A', 0, 'B', 1, 'C', 1, 'D', 0));
  x{end+1} = R ('linmod_unit_delay', 'UD \(Unit Delay\) holds discrete, delay or conditional state', ...
                'ob_linearize:unsupported', 'D', 'doc', linmod_doc, 'slinmod', struct ('A', 0, 'B', 0, 'C', 1, 'D', 0));
  x{end+1} = expect ('linmod_switch_threshold', 'value', 'linmod', struct ('A', -1, 'B', 1, 'C', 1, 'D', 0), ...
                     'tol', 1e-8, 'sim', 'N', 'stol', 1e-9);
  x = [x{:}];
endfunction

function x = expect (id, kind, varargin)
  x = struct ('id', id, 'octave', kind, 't', [], 'y', [], 'tol', 0, 'rel', false, 'ttol', 1e-12, ...
              'imag', [], 'class', '', 'warn', '', 'warn_id', '', 'nowarn', '', 'pattern', '', ...
              'identifier', '', 'linmod', [], 'sim', 'pending', 'stol', NaN, 'ida', false, 'note', '', ...
              'doc', {{}}, 'st', [], 'sy', [], 'sclass', '', 'sreject', '', 'scause', '', 'slinmod', [], ...
              'dmax', []);
  for k = 1:2:numel (varargin)
    x.(varargin{k}) = varargin{k + 1};
  endfor
endfunction

function x = V (id, t, y, tol, sim, varargin)
  % Octave Blocks runs the case: y (one column per output element) at the
  % times t within tol; the Simulink comparison uses the same tolerance
  % unless 'stol' is given.
  x = expect (id, 'value', 't', t(:), 'y', y, 'tol', tol, 'sim', sim, 'stol', tol, varargin{:});
endfunction

function x = R (id, pattern, identifier, sim, varargin)
  % Octave Blocks rejects the case.
  x = expect (id, 'error', 'pattern', pattern, 'identifier', identifier, 'sim', sim, varargin{:});
endfunction

function x = S (id, sim, varargin)
  % Simulink-only case (too expensive in Octave, or not expressible there).
  x = expect (id, 'skip', 'sim', sim, varargin{:});
endfunction

% ---- Analytic helpers -----------------------------------------------------

function t = tg (t0, h, t1)
  % Fixed-step output times: t0, t0 + h, ..., and t1 when it is not a
  % multiple of h.
  n = floor ((t1 - t0) / h + 1e-9);
  t = t0 + h * (0:n)';
  if (t(end) < t1 - 1e-9 * max (1, abs (t1)))
    t(end+1, 1) = t1;
  endif
endfunction

function y = dead_zone (u, lower, upper)
  y = zeros (size (u));
  y(u < lower) = u(u < lower) - lower;
  y(u > upper) = u(u > upper) - upper;
endfunction

function y = sat_integral (u, upper)
  % Integral over [0, t] of min (s, upper) for the input u = s (ramp).
  y = (u <= upper) .* u.^2 / 2 + (u > upper) .* (upper^2 / 2 + upper * (u - upper));
endfunction

function y = bogacki_shampine (f, y0, t)
  % Fixed-step ode3 (Simulink's Bogacki-Shampine tableau) on y' = f(y).
  y = zeros (numel (t), 1); y(1) = y0;
  for k = 1:numel (t) - 1
    h = t(k + 1) - t(k);
    k1 = f (y(k));
    k2 = f (y(k) + h / 2 * k1);
    k3 = f (y(k) + 3 * h / 4 * k2);
    y(k + 1) = y(k) + h * (2 * k1 + 3 * k2 + 4 * k3) / 9;
  endfor
endfunction

function y = vdp_reference ()
  % Van der Pol mu = 100, x(0) = [2 0], by Octave's ode45 on the equations
  % (a few seconds; Octave's ode15s stops at t = 0 at these tolerances).
  f = @(t, x) [x(2); 100 * (1 - x(1)^2) * x(2) - x(1)];
  options = odeset ('RelTol', 1e-10, 'AbsTol', 1e-12);
  [~, y] = ode45 (f, (0:0.5:20)', [2; 0], options);
endfunction

function text = first_line (text)
  index = find (text == "\n", 1);
  if (! isempty (index)), text = text(1:index - 1); endif
endfunction

function text = ifelse_text (condition, a, b)
  if (condition), text = a; else text = b; endif
endfunction
