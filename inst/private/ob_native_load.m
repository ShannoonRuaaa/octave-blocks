function seconds = ob_native_load ()
  % Build a single model-independent module on demand. Keep the compiler
  % optional for package installation and for interpreted simulations.
  persistent loaded
  seconds = 0;
  if (! isempty (loaded) && exist ('__ob_rk4_native__', 'file') == 3)
    return;
  endif
  name = '__ob_rk4_native__';
  source = fullfile (fileparts (mfilename ('fullpath')), 'native', [name '.cc']);
  base = getenv ('OB_ACCELERATOR_CACHE');
  if (isempty (base))
    if (ispc ())
      base = getenv ('LOCALAPPDATA');
    else
      base = getenv ('XDG_CACHE_HOME');
    endif
    if (isempty (base))
      if (isempty (getenv ('HOME'))), error ('ob_native:BuildFailed', 'No user cache directory'); endif
      base = fullfile (getenv ('HOME'), '.cache');
    endif
    base = fullfile (base, 'octave-blocks');
  endif
  adaptive = [strjoin(ob_c_ode45_lines (), char (10)) char(10)];
  key = hash ('sha256', [OCTAVE_VERSION computer() fileread(source) adaptive]);
  folder = fullfile (make_absolute_filename (base), 'native', key(1:24));
  binary = fullfile (folder, [name '.oct']);
  if (! exist (binary, 'file'))
    timer = tic ();
    [ok, msg] = mkdir (folder);
    if (! ok), error ('ob_native:BuildFailed', 'Cannot create cache: %s', msg); endif
    ob_require_private (folder, folder, 'folder');
    scratch = tempname (folder);
    [ok, msg] = mkdir (scratch);
    if (! ok), error ('ob_native:BuildFailed', 'Cannot create build folder: %s', msg); endif
    here = pwd ();
    variables = {'TMPDIR', 'TMP', 'TEMP'};
    previous = cellfun (@getenv, variables, 'uniformoutput', false);
    unwind_protect
      % Relative names keep paths with spaces out of the compiler command.
      cd (scratch);
      % Some mkoctfile versions pass the object path unquoted to ld.
      for variable = variables, setenv (variable{1}, '.'); endfor
      [ok, msg] = copyfile (source, scratch);
      if (! ok), error ('ob_native:BuildFailed', 'Cannot stage native source: %s', msg); endif
      fid = fopen ('ob_adaptive.inc', 'wb');
      if (fid < 0), error ('ob_native:BuildFailed', 'Cannot create adaptive solver header'); endif
      written = fwrite (fid, adaptive, 'char');
      if (fclose (fid) != 0 || written != numel (adaptive))
        error ('ob_native:BuildFailed', 'Cannot write adaptive solver header');
      endif
      [msg, status] = mkoctfile ('-o', [name '.oct'], [name '.cc']);
      if (status != 0), error ('ob_native:BuildFailed', 'mkoctfile failed: %s', msg); endif
      [status, msg] = rename ([name '.oct'], binary);
      if (status != 0 && ! exist (binary, 'file'))
        error ('ob_native:BuildFailed', 'Cannot store native module: %s', msg);
      endif
    unwind_protect_cleanup
      for k = 1:numel (variables)
        if (isempty (previous{k})), unsetenv (variables{k});
        else setenv (variables{k}, previous{k}); endif
      endfor
      cd (here);
      [unused, msg] = rmdir (scratch, 's');
    end_unwind_protect
    seconds = toc (timer);
  endif
  ob_require_private (folder, folder, 'folder');
  ob_require_private (folder, binary, 'file');
  autoload (name, binary);
  loaded = binary;
endfunction
