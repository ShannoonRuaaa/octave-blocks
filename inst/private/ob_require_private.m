function ob_require_private (cache, item, kind, caller = 'Compiled execution')
  % Raise octave_blocks:accelerate_unavailable unless item
  % (the cache folder, kind 'folder', or a file in it) is private to this
  % user.  For the folder, every directory on its path, before and after
  % resolving symbolic links, must be private to this user (private_to_user)
  % or owned by this user or root and not writable by others unless sticky
  % (/, /home, /tmp); a symbolic link on the path must belong to this user
  % or root.
  if (ispc ())
    if (! windows_private (item, kind)), refuse_cache (caller, cache, item); endif
    return;
  endif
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

function yes = windows_private (item, kind)
  % Retry only a transport or inspection failure with a fresh worker.
  % A negative ACL verdict is final. Never reuse a prior response.
  for attempt = 1:2
    verdict = windows_verdict (item, kind);
    if (! isempty (verdict)), yes = verdict; return; endif
  endfor
  yes = false;
endfunction

function yes = windows_verdict (item, kind)
  % Reuse the process, never its verdict. Send paths only over stdin.
  persistent input_fd output_fd input_name output_name cleanup
  yes = [];
  try
    % fclose ('all') can release both numbers for unrelated user files.
    if (! isempty (cleanup) && (! strcmp (fopen (input_fd), input_name) ...
                              || ! strcmp (fopen (output_fd), output_name)))
      cleanup = [];
    endif
    if (isempty (cleanup))
      exe = fullfile (getenv ('SystemRoot'), 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');
      script = fileread (fullfile (fileparts (mfilename ('fullpath')), 'cache_acl.ps1'));
      command = base64_encode (unicode2native (script, 'UTF-16LE'));
      [input_fd, output_fd, pid] = popen2 (exe, {'-NoProfile', '-NonInteractive', '-EncodedCommand', command});
      if (pid < 0), return; endif
      close_fds = @close_worker;
      input_name = fopen (input_fd);
      output_name = fopen (output_fd);
      cleanup = onCleanup (@() close_fds (input_fd, output_fd, input_name, output_name));
    endif
    fprintf (input_fd, '%s %s\n', kind, base64_encode (uint8 (make_absolute_filename (item))));
    fflush (input_fd);
    started = tic ();
    while (toc (started) < 15)
      result = fread (output_fd, 1, '*uint8');
      if (! isempty (result))
        if (result != 'Y' && result != 'N'), break; endif
        yes = result == 'Y';
        return;
      endif
      fclear (output_fd);
      pause (0.001);
    endwhile
  catch
    % Invalid paths, unavailable PowerShell and broken pipes fail closed.
  end_try_catch
  cleanup = [];
endfunction

function close_worker (input_fd, output_fd, input_name, output_name)
  if (strcmp (fopen (input_fd), input_name)), fclose (input_fd); endif
  if (strcmp (fopen (output_fd), output_name)), fclose (output_fd); endif
endfunction

function refuse_cache (caller, cache, item)
  if (ispc ())
    error ('octave_blocks:accelerate_unavailable', ...
           ['%s needs an accelerator cache private to this user. Cannot verify Windows ACLs for %s ' ...
            '(cache %s). Check Windows PowerShell and set OB_ACCELERATOR_CACHE to a private local folder.'], ...
           caller, item, cache);
  endif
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
