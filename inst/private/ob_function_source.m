function [file, reason] = ob_function_source (name)
  % The user .m file a Function block named name calls, or '' and a reason.
  %
  %   [file, reason] = ob_function_source (name)
  %
  % Used by ob_accelerate when translate_functions is on: only a plain user
  % function file outside the package may be translated to C.  The name is
  % resolved with str2func from this private folder, the way ob_runtime_eval
  % and ob_accelerate_call call it (feval by name from inst/private).  This
  % file deliberately has no subfunctions, so that no subfunction can win
  % that resolution.  Builtins, command-line functions, compiled (.oct,
  % .mex) functions, private functions, class methods and constructors,
  % names with a @double method on the path (which feval with double inputs
  % would call instead of the plain file), package functions and the
  % package's own files give '' and a short reason.  Never raises an error.
  file = ''; reason = '';
  if (! ischar (name) || rows (name) != 1 || ! isvarname (name))
    reason = 'not a user .m file (invalid name)';
    return;
  endif
  try
    resolved = functions (str2func (name)).file;
  catch
    resolved = '';
  end_try_catch
  if (isempty (resolved) || ! ischar (resolved))
    reason = 'not a user .m file (builtin, command-line or undefined function)';
    return;
  endif
  [folder, base, extension] = fileparts (resolved);
  if (! strcmpi (extension, '.m'))
    reason = 'not a user .m file (compiled function)';
    return;
  endif
  if (! strcmp (base, name))
    reason = 'not a user .m file (the file name differs from the function name)';
    return;
  endif
  normalized = strrep (resolved, '\', '/');
  [unused, parent] = fileparts (strrep (folder, '\', '/'));
  if (strcmpi (parent, 'private'))
    reason = 'private function';
    return;
  endif
  if (! isempty (regexp (normalized, '(^|/)[@+][^/]*/', 'once')))
    reason = 'class or package function';
    return;
  endif
  inst = [strrep(fileparts (fileparts (mfilename ('fullpath'))), '\', '/') '/'];
  if (ispc ())
    inside = strncmpi (normalized, inst, numel (inst));
  else
    inside = strncmp (normalized, inst, numel (inst));
  endif
  if (inside)
    reason = 'inside the package';
    return;
  endif
  if (exist (name) != 2)
    reason = 'not a user .m file (exist does not report a file)';
    return;
  endif
  % feval (name, <double inputs>) dispatches to a @double method ahead of
  % the plain file that str2func, which sees no arguments, resolves.
  for extension = {'.m', '.oct', '.mex', '.p', ['.' mexext()]}
    if (! isempty (file_in_loadpath (['@double/' name extension{1}])))
      reason = 'class method (a @double method of this name)';
      return;
    endif
  endfor
  file = resolved;
endfunction
