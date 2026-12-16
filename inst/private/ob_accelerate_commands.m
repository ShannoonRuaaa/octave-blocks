function commands = ob_accelerate_commands (output, probe, source, target, version)
  % Turn the commands that mkoctfile --mex --verbose echoed into reusable
  % compile and link commands (private helper of ob_accelerate).
  %
  %   commands = ob_accelerate_commands (output, probe, source, target, version)
  %
  % Inputs:
  %   output   Text returned by mkoctfile ('--mex', '--verbose', '-o', target,
  %            source, ...), run in the accelerator cache folder with TMPDIR,
  %            TMP and TEMP set to the relative folder probe.
  %   probe    That folder's name (letters, digits and underscores).
  %   source   The source file name passed to mkoctfile.
  %   target   The output file name passed to mkoctfile.
  %   version  The name under which the MEX version object is kept.
  %
  % Outputs:
  %   commands  Struct with ok (true when the commands were recognized),
  %             note (why not, otherwise empty), compile and link (the
  %             commands with the placeholders @SRC@, @OBJ@ and @OUT@ for the
  %             source, the object and the output file, and version for the
  %             MEX version object), version_compile (mkoctfile's command that
  %             compiled its MEX version source), version_object and
  %             version_source (the temporary names mkoctfile used for them).
  %
  % mkoctfile --mex compiles the source and a temporary source that defines
  % the MEX version symbols (__octave_mex_soversion__) into temporary
  % objects, then links both.  Exactly these three commands must be echoed;
  % anything else (another command, a derived file name, a temporary name
  % left in a command, or on Windows a command starting with a double
  % quote, which cmd.exe would strip differently inside a longer command
  % line) leaves ok false, and ob_accelerate keeps building with mkoctfile.
  commands = struct ('ok', false, 'note', '', 'compile', '', 'link', '', ...
                     'version_compile', '', 'version_object', '', 'version_source', '');
  lines = strtrim (regexp (output, '\r?\n', 'split'));
  lines = lines(! cellfun ('isempty', lines));
  temporary = [probe '[\\/]+oct-[A-Za-z0-9]+\.'];
  model = cell (0, 2); versions = cell (0, 3); links = cell (0, 2);
  for k = 1:numel (lines)
    line = lines{k};
    objects = regexp (line, [temporary 'o'], 'match');
    sources = regexp (line, [temporary 'c'], 'match');
    compiles = ! isempty (regexp (line, '(^|\s)-c(\s|$)', 'once'));
    mine = ! isempty (strfind (line, source));
    output_file = ! isempty (strfind (line, target));
    if (compiles && mine && ! output_file && numel (objects) == 1 && isempty (sources))
      model(end+1, :) = {line, objects{1}};
    elseif (compiles && ! mine && ! output_file && numel (objects) == 1 && numel (sources) == 1)
      versions(end+1, :) = {line, objects{1}, sources{1}};
    elseif (! compiles && ! mine && output_file && numel (objects) == 2 && isempty (sources))
      links(end+1, :) = {line, objects};
    else
      commands.note = ['mkoctfile ran an unrecognized command: ' line];
      return;
    endif
  endfor
  if (rows (model) != 1 || rows (versions) != 1 || rows (links) != 1)
    commands.note = sprintf (['mkoctfile ran %d source, %d MEX version and %d link commands ' ...
                              '(expected one of each)'], rows (model), rows (versions), rows (links));
    return;
  endif
  object = model{1, 2};
  version_object = versions{1, 2};
  if (strcmp (object, version_object) || ! all (ismember ({object, version_object}, links{1, 2})))
    commands.note = 'mkoctfile linked other objects than it compiled';
    return;
  endif
  compile = strrep (strrep (model{1, 1}, source, '@SRC@'), object, '@OBJ@');
  link = strrep (strrep (strrep (links{1, 1}, target, '@OUT@'), object, '@OBJ@'), ...
                 version_object, version);
  [unused, base] = fileparts (source);
  both = [compile char(10) link];
  if (! isempty (strfind (both, base)) || ! isempty (strfind (both, probe)))
    commands.note = 'mkoctfile used a name derived from its files';
    return;
  endif
  if (ispc () && (compile(1) == '"' || link(1) == '"'))
    commands.note = 'a recorded command starts with a double quote';
    return;
  endif
  commands = struct ('ok', true, 'note', '', 'compile', compile, 'link', link, ...
                     'version_compile', versions{1, 1}, 'version_object', version_object, ...
                     'version_source', versions{1, 3});
endfunction
