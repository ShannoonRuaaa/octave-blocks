function file = ob_test_reference (name)
  % Location of a recorded reference file in the project's reference/
  % folder, e.g. ob_test_reference ('matlab-dde-reference.json').  With no
  % name, the reference/ folder itself (the default directory of the tests
  % that take one).
  %
  % Opt-in override: when the environment variable OB_REFERENCE_DIR is set
  % and not empty, its value (made absolute) is used instead of
  % tests/reference, so every suite that resolves its reference through this
  % function reads the files in that folder.  The Simulink accuracy workflow
  % uses it to compare Octave Blocks with references freshly recorded by live
  % MATLAB (tests/run-reference-accuracy.sh).  Release gates run with the
  % variable unset.  A file missing from the folder fails in the suite that
  % reads it.
  override = getenv ('OB_REFERENCE_DIR');
  if (! isempty (override))
    file = make_absolute_filename (override);
  else
    file = fullfile (fileparts (fileparts (mfilename ('fullpath'))), 'tests', 'reference');
  endif
  if (nargin > 0)
    file = fullfile (file, name);
  endif
endfunction
