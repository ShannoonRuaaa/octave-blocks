function yes = ob_is_stop (block)
  % A nonzero input of this block ends the run.
  yes = strcmp (block.type, 'Scope') && ischar (block.value) && strcmp (block.value, 'stop');
endfunction
