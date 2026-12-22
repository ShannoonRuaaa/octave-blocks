function model = ob_linmod_model (model)
  % linmod's order-zero Pade approximation is a wire. Discrete states
  % stay at their nominal values and have zero incremental response.
  for id = 1:numel (model.blocks)
    switch (model.blocks(id).type)
      case 'Transport Delay'
        model.blocks(id).type = 'Gain';
        model.blocks(id).value = 1;
      case 'Unit Delay'
        model.blocks(id).type = 'Constant';
        model.edges(model.edges(:,3) == id,:) = [];
        if (isfield (model,'sample_times') && ! isempty (model.sample_times))
          model.sample_times(id,:) = 0;
        endif
      case 'Subsystem'
        model.blocks(id).value = ob_linmod_model (model.blocks(id).value);
    endswitch
  endfor
endfunction
