function ob_test_accuracy (suite, id, kind, err, tol, note)
  % Record one compared case of a reference suite for the accuracy report.
  %   ob_test_accuracy (suite, id, kind, err, tol, note)
  % suite  the test function, e.g. 'test_ob_simulink_extended';
  % id     the case (reference case id, record name or label);
  % kind   'match'         asserted agreement: err is the measured error the
  %                        suite asserts (absolute or scaled, as it asserts)
  %                        and tol the asserted tolerance;
  %        'documented'    a documented difference asserted on both sides:
  %                        err is the measured gap, note names the entry;
  %        'error-parity'  both products reject the case (err NaN);
  %        'pending'       an allow-listed difference that is not asserted;
  %        'info'          a number that is reported, not asserted;
  % err, tol  numbers (NaN allowed; a vector is reduced to its maximum);
  % note   optional free text.
  %
  % Opt-in: only when the environment variable OB_ACCURACY_LOG names a
  % directory is a line appended, to <dir>/<suite>-<pid>.tsv (one file per
  % process, so parallel stages never share a file), with the tab-separated
  % columns suite, id, kind, err, tol, note (numbers as %.17g; tabs and line
  % breaks in the text become spaces).  When the variable is unset or empty
  % it returns at once.  It never throws and never changes an assertion; a
  % failed write only warns (ob_test_accuracy:cannotWrite).  The Simulink
  % accuracy workflow sets it through tests/run-reference-accuracy.sh and
  % tests/ob_accuracy_report.m reads the files.
  folder = getenv ('OB_ACCURACY_LOG');
  if (isempty (folder))
    return;
  endif
  try
    if (nargin < 6), note = ''; endif
    if (nargin < 5), tol = NaN; endif
    if (nargin < 4), err = NaN; endif
    if (! exist (folder, 'dir'))
      mkdir (folder);
    endif
    name = regexprep (text_of (suite), '[^A-Za-z0-9_.-]', '_');
    file = fullfile (folder, sprintf ('%s-%d.tsv', name, getpid ()));
    fid = fopen (file, 'a');
    if (fid < 0)
      warning ('ob_test_accuracy:cannotWrite', 'ob_test_accuracy: cannot open %s', file);
      return;
    endif
    fprintf (fid, '%s\t%s\t%s\t%s\t%s\t%s\n', text_of (suite), text_of (id), text_of (kind), ...
             number_of (err), number_of (tol), text_of (note));
    fclose (fid);
  catch failure
    warning ('ob_test_accuracy:cannotWrite', 'ob_test_accuracy: %s', failure.message);
  end_try_catch
endfunction

function text = text_of (value)
  if (ischar (value))
    text = value(:)';
  elseif (iscellstr (value))
    text = strjoin (value(:)', ' ');
  elseif (isnumeric (value) || islogical (value))
    text = mat2str (double (value));
  else
    text = class (value);
  endif
  text = regexprep (text, '[\t\r\n]+', ' ');
endfunction

function text = number_of (value)
  value = double (value);
  if (isempty (value))
    value = NaN;
  elseif (! isscalar (value))
    value = value(:);
    if (all (isnan (value))), value = NaN; else, value = max (value(! isnan (value))); endif
  endif
  if (! isreal (value)), value = abs (value); endif
  text = sprintf ('%.17g', value);
endfunction
