function elem = ModelParameter (param_name, values)
  % MODELPARAMETER  Design-study element varying a model parameter across values.
  if (! iscell (values))
    if (ischar (values)), values = {values};
    else values = num2cell (values); endif
  endif
  elem = struct ('Kind', 'ModelParameter', 'Name', param_name, 'Values', {values});
endfunction
