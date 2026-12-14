function diagram = ob_remove_port (diagram, block)
  % The caller removes the block and adjusts the parent wires separately.
  number = block.value;
  if (strcmp (block.type, 'Inport'))
    for field = {'port_shapes', 'inputs'}
      key = field{1};
      if (isfield (diagram, key) && number <= numel (diagram.(key)))
        diagram.(key)(number) = [];
        if (isempty (diagram.(key))), diagram = rmfield (diagram, key); endif
      endif
    endfor
  endif
  for k = find (strcmp ({diagram.blocks.type}, block.type))
    if (diagram.blocks(k).value > number)
      diagram.blocks(k).value -= 1;
      if (isfield (diagram.blocks, 'simulink') && isstruct (diagram.blocks(k).simulink) ...
          && ! isempty (diagram.blocks(k).simulink))
        diagram.blocks(k).simulink.Params.Port = num2str (diagram.blocks(k).value);
      endif
    endif
  endfor
  if (strcmp (block.type, 'Outport') && isfield (diagram, 'execution') ...
      && isfield (diagram.execution, 'initial_outputs'))
    diagram.execution.initial_outputs(number) = [];
    if (isfield (diagram.execution, 'outputs') && iscell (diagram.execution.outputs) ...
        && number <= numel (diagram.execution.outputs))
      diagram.execution.outputs(number) = [];
    endif
  endif
endfunction
