function [translations, names] = ob_accelerate_translations (model, options)
  % User Function files that translate_functions may compile to C.
  %
  %   [translations, names] = ob_accelerate_translations (model, options)
  %
  % For translate_functions: each Function name's user file (path, text
  % digest) and its C translation, or why there is none (struct array name,
  % file, digest, ok, reason, expression, inputs).  Empty when the option is
  % off, so that nothing is read.  names lists the Function and Multiple
  % Function names of the model (through every subsystem body), unique and
  % sorted, as a row: ob_accelerate keys its remembered exports by how each
  % resolves.  Shared by accelerate = true and accelerate = 'engine'.
  % Bind the package parser and resolver once. Only their code is shared:
  % still resolve the user's function and read its current text each time.
  persistent resolve translate
  if (isempty (resolve))
    resolve = @ob_function_source;
    translate = @ob_function_translate;
  endif
  names = function_names (model);
  if (numel (names) > 1), names = reshape (unique (names), 1, []); endif
  translations = struct ('name', {}, 'file', {}, 'digest', {}, 'ok', {}, 'reason', {}, ...
                         'expression', {}, 'inputs', {});
  if (! isfield (options, 'translate_functions') || ! options.translate_functions), return; endif
  for k = 1:numel (names)
    [file, reason] = resolve (names{k});
    digest = '';
    translation = struct ('ok', false, 'reason', reason, 'expression', '', 'inputs', 0);
    if (! isempty (file))
      try
        text = fileread (file);
        digest = hash ('sha1', [file char(10) text]);
        translation = translate (names{k}, file, text);
      catch err
        translation.reason = ['cannot read the file: ' err.message];
      end_try_catch
    endif
    translations(end+1) = struct ('name', names{k}, 'file', file, 'digest', digest, ...
                                  'ok', translation.ok, 'reason', translation.reason, ...
                                  'expression', translation.expression, 'inputs', translation.inputs);
  endfor
endfunction

function names = function_names (model)
  % Function and Multiple Function names, through every subsystem body.
  names = cell (1, 0);
  if (! isstruct (model) || ! isscalar (model) || ! isfield (model, 'blocks') ...
      || ! isstruct (model.blocks) || ! isfield (model.blocks, 'type'))
    return;
  endif
  for k = 1:numel (model.blocks)
    block = model.blocks(k);
    if (any (strcmp (block.type, {'Function', 'Multiple Function'})))
      if (isfield (block, 'name') && ischar (block.name) && isvarname (block.name))
        names{end+1} = block.name;
      endif
    elseif (isfield (block, 'value') && isstruct (block.value))
      names = [names function_names(block.value)];
    endif
  endfor
endfunction
