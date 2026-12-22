function [cache, cache_cleanup] = ob_test_cache ()
  cache_cleanup = [];
  % A container checkout can belong to a different user. Create the test
  % cache under a private POSIX directory, including the unsafe-file probes.
  if (ispc ())
    cache = tempname ();
  else
    [status, base] = system ('mktemp -d /tmp/ob-cache-XXXXXXXXXX');
    base = strtrim (base);
    assert (status == 0 && ! isempty (regexp (base, '^/tmp/ob-cache-[a-zA-Z0-9]+$', 'once')), ...
            'Failed to create a private accelerator test directory');
    cache_cleanup = onCleanup (@() rmdir (base));
    cache = fullfile (base, 'cache');
  endif
endfunction
