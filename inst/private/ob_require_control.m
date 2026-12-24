function ob_require_control ()
  % Only the interchange entry points load this optional package. Recheck
  % after pkg unload instead of keeping a stale session flag.
  if (exist ('ssdata', 'file') == 2 && exist ('ss', 'file') == 2), return; endif
  try
    pkg ('load', 'control');
  catch err
    error ('ob_control:MissingPackage', ...
           'Install the GNU Octave control package and run "pkg load control". %s', err.message);
  end_try_catch
endfunction
