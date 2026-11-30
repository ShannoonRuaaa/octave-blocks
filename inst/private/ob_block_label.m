function text = ob_block_label (blocks, id)
  % Name a block in an error message: "block ID 'NAME' (TYPE)".
  % The name is left out when the block has none or it equals the type
  % (blocks added without renaming), and a flattened model's block without
  % a type field is named by its index alone.
  text = sprintf ('block %d', id);
  if (! isstruct (blocks) || id < 1 || id > numel (blocks)), return; endif
  block = blocks(id);
  type = '';
  if (isfield (block, 'type') && ischar (block.type) && rows (block.type) <= 1)
    type = block.type;
  endif
  if (isfield (block, 'name') && ischar (block.name) && rows (block.name) == 1 ...
      && ! strcmp (block.name, type))
    text = [text " '" block.name "'"];
  endif
  if (! isempty (type)), text = [text ' (' type ')']; endif
endfunction
