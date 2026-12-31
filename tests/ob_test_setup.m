function cleanup = ob_test_setup ()
  root = fileparts(fileparts(mfilename('fullpath')));
  original = path ();
  scratch = fullfile(root,'tests','.artifacts','scratch');
  if (ispc ())
    % The checkout and the default TEMP may be writable by other users.
    scratch = fullfile (getenv ('LOCALAPPDATA'), 'octave-blocks', 'test-scratch');
  endif
  % Parallel stages share this folder. Another process may create it, or
  % its parent, between the check and mkdir, so mkdir can fail with "File
  % exists" before the folder is there; retry briefly before failing.
  for attempt = 1:20
    if (exist (scratch, 'dir')), break; endif
    [ok, message] = mkdir (scratch);
    if (ok || exist (scratch, 'dir')), break; endif
    if (attempt == 20)
      error ('ob_test_setup: cannot create %s: %s', scratch, message);
    endif
    pause (0.05);
  endfor
  variables = {'TMPDIR','TMP','TEMP'};
  previous = cellfun(@getenv,variables,'uniformoutput',false);
  for key = variables, setenv(key{1},scratch); endfor
  addpath (root);
  addpath (fullfile(root,'inst'));
  addpath (fullfile(root,'inst','examples'));
  addpath (fullfile(root,'tests','benchmarks'));
  addpath (fullfile(root,'inst','private'));
  cleanup = onCleanup (@() restore_environment(original,variables,previous));
endfunction

function restore_environment (original, variables, previous)
  path (original);
  for k = 1:numel(variables), setenv(variables{k},previous{k}); endfor
endfunction
