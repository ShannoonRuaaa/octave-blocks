function ob_require_private (cache, item, kind, caller = 'Compiled execution')
  % Outside Windows: raise octave_blocks:accelerate_unavailable unless item
  % (the cache folder, kind 'folder', or a file in it) is private to this
  % user.  For the folder, every directory on its path, before and after
  % resolving symbolic links, must be private to this user (private_to_user)
  % or owned by this user or root and not writable by others unless sticky
  % (/, /home, /tmp); a symbolic link on the path must belong to this user
  % or root.
  if (ispc ()), return; endif
  if (strcmp (kind, 'file'))
    [details, err] = lstat (item);
    if (err != 0 || ! S_ISREG (details.mode) || ! private_to_user (details))
      refuse_cache (caller, cache, item);
    endif
    return;
  endif
  absolute = make_absolute_filename (cache);
  resolved = canonicalize_file_name (absolute);
  if (isempty (resolved)), refuse_cache (caller, cache, absolute); endif
  for folder = {absolute, resolved}
    current = folder{1};
    while (true)
      [details, err] = lstat (current);
      if (err != 0)
        refuse_cache (caller, cache, current);
      elseif (S_ISLNK (details.mode))
        if (details.uid != geteuid () && details.uid != 0), refuse_cache (caller, cache, current); endif
      elseif (strcmp (current, absolute) || strcmp (current, resolved))
        if (! private_to_user (details)), refuse_cache (caller, cache, current); endif
      elseif (! private_to_user (details) && ! (any (details.uid == [0 geteuid()]) ...
              && (bitand (details.mode, 18) == 0 || bitand (details.mode, 512) != 0)))
        refuse_cache (caller, cache, current);
      endif
      parent = fileparts (current);
      if (isempty (parent) || strcmp (parent, current)), break; endif
      current = parent;
    endwhile
  endfor
endfunction

function refuse_cache (caller, cache, item)
  error ('octave_blocks:accelerate_unavailable', ['%s needs an accelerator cache private to this user, and ' ...
                '%s is owned by another user or writable by other users (cache %s); set ' ...
                'OB_ACCELERATOR_CACHE to a folder only you can write to'], caller, item, cache);
endfunction

function yes = private_to_user (details)
  % A file or folder (stat details) owned by this user that no other user
  % can write to; group write only for the user's own group (user private
  % groups with umask 002).
  yes = details.uid == geteuid () && bitand (details.mode, 2) == 0 ...
        && (bitand (details.mode, 16) == 0 || details.gid == getegid ());
endfunction
