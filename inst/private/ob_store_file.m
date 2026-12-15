function [ok, message] = ob_store_file (temporary, file)
  % Move a new file to its final name as movefile (temporary, file, 'f')
  % does, without starting a shell when the target does not exist yet.
  %
  %   [ok, message] = ob_store_file (temporary, file)
  %
  % Inputs:
  %   temporary  The new file, in the same folder as file.
  %   file       Its final name.
  %
  % Outputs:
  %   ok       True when file now holds the new file.
  %   message  Why not (empty on success).
  %
  % movefile runs cmd.exe or mv through system, one or two process starts
  % for every C export (slow on Windows).  When nothing exists under
  % file (lstat fails), the builtin rename moves the file in place.  When
  % file exists, or rename fails, movefile does the move, so overwrites and
  % failure messages are exactly movefile's.
  [unused, err] = lstat (file);
  if (err != 0)
    [status, unused_message] = rename (temporary, file);
    if (status == 0)
      ok = true;
      message = '';
      return;
    endif
  endif
  [ok, message] = movefile (temporary, file, 'f');
endfunction
