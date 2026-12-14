function diagram = ob_renumber_ports (diagram, id, old)
  % Moving one In1/Out1 to another number shifts the ports in between by
  % one, as Simulink does.  The parent's lines stay on their port numbers.
  type = diagram.blocks(id).type; new = diagram.blocks(id).value;
  ports = find (strcmp ({diagram.blocks.type}, type));
  if (! isnumeric (new) || ! isscalar (new) || new != fix (new) || new < 1 || new > numel (ports))
    error ('ob_simulink:InvalidParameter', 'set_param: %s Port must be an integer from 1 to %d', type, numel (ports));
  endif
  before = [diagram.blocks(ports).value]; before(ports == id) = old;
  after = before;
  if (old < new), shift = before > old & before <= new; after(shift) -= 1;
  else shift = before >= new & before < old; after(shift) += 1; endif
  after(ports == id) = new;
  for k = find (after != before)
    diagram.blocks(ports(k)).value = after(k);
    if (isfield (diagram.blocks, 'simulink') && isstruct (diagram.blocks(ports(k)).simulink) ...
        && ! isempty (diagram.blocks(ports(k)).simulink))
      diagram.blocks(ports(k)).simulink.Params.Port = num2str (after(k));
    endif
  endfor
  if (strcmp (type, 'Inport'))
    % A partially configured model can omit trailing datasets and shapes.
    % Move both with the block, including empty slots in the shifted range.
    for field = {'port_shapes', 'inputs'}
      key = field{1};
      if (! isfield (diagram, key) || isempty (diagram.(key))), continue; endif
      entries = diagram.(key);
      entries(end+1:numel(ports)) = {[]};
      diagram.(key)(after) = entries(before);
    endfor
  endif
  if (strcmp (type, 'Outport') && isfield (diagram, 'execution') ...
      && isfield (diagram.execution, 'initial_outputs'))
    % Initial outputs belong to the Outport blocks, so they move with them.
    initial = diagram.execution.initial_outputs;
    diagram.execution.initial_outputs(after) = initial(before);
    if (isfield (diagram.execution, 'outputs') && iscell (diagram.execution.outputs) ...
        && numel (diagram.execution.outputs) == numel (initial))
      policies = diagram.execution.outputs;
      diagram.execution.outputs(after) = policies(before);
    endif
  endif
endfunction
