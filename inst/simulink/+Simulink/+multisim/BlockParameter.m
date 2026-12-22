function elem = BlockParameter (block_path, param_name, values)
  % BLOCKPARAMETER  Design-study element varying a block parameter across values.
  if (! iscell (values))
    if (ischar (values)), values = {values};
    else values = num2cell (values); endif
  endif
  elem = struct ('Kind', 'BlockParameter', 'BlockPath', block_path, 'Name', param_name, 'Values', {values});
endfunction
