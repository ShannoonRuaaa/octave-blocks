function test_ob_windows_cache ()
  assert (ispc ());
  previous = getenv ('OB_ACCELERATOR_CACHE');
  here = pwd ();
  root = tempname (getenv ('LOCALAPPDATA'));
  assert (mkdir (root));
  unwind_protect
    cd (root);
    assert (mkdir ('private'));
    assert (mkdir ('candidate'));
    setenv ('OB_ACCELERATOR_CACHE', fullfile (root, 'private'));
    options = struct ('accelerate', 'engine');
    ob_accelerate (ob_oscillator (), 0:0.1:1, options);
    files = dir (fullfile ('private', ['ob_engine_*.' mexext()]));
    assert (numel (files), 1);
    cache = fullfile (root, 'candidate');
    setenv ('OB_ACCELERATOR_CACHE', cache);
    assert (system ('icacls candidate /grant *S-1-1-0:M') == 0);
    expect_refusal (cache, options);
    assert (isempty (dir (fullfile (cache, 'ob_engine_*'))));
    assert (system ('icacls candidate /remove:g *S-1-1-0') == 0);
    % An unsafe parent can replace a private child via DELETE_CHILD.
    assert (mkdir ('parent'));
    assert (mkdir (fullfile ('parent', 'child')));
    child = fullfile (root, 'parent', 'child');
    assert (system ('icacls parent /grant "*S-1-1-0:(DC)"') == 0);
    setenv ('OB_ACCELERATOR_CACHE', child);
    expect_refusal (child, options);
    setenv ('OB_ACCELERATOR_CACHE', cache);
    planted = fullfile (cache, files.name);
    fid = fopen (planted, 'wb');
    assert (fid >= 0);
    fputs (fid, 'invalid module');
    assert (fclose (fid), 0);
    assert (system (['icacls candidate\' files.name ' /grant *S-1-1-0:M']) == 0);
    expect_refusal (planted, options);
  unwind_protect_cleanup
    cd (here);
    setenv ('OB_ACCELERATOR_CACHE', previous);
    clear ob_accelerate;
    [unused, msg] = rmdir (root, 's');
  end_unwind_protect
  printf ('Windows cache ACL: ok (private build, shared folder and planted file)\n');
endfunction

function expect_refusal (item, options)
  clear ob_accelerate;
  try
    ob_accelerate (ob_oscillator (), 0:0.1:1, options);
  catch err
    assert (strcmp (err.identifier, 'octave_blocks:accelerate_unavailable'), err.message);
    assert (! isempty (strfind (err.message, 'private to this user')), err.message);
    assert (! isempty (strfind (err.message, item)), err.message);
    return;
  end_try_catch
  error ('Accepted unsafe cache item %s', item);
endfunction
