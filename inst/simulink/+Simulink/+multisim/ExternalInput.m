function elem = ExternalInput (values)
  % EXTERNALINPUT  Design-study element varying external inputs across simulations.
  if (! iscell (values)), values = {values}; endif
  elem = struct ('Kind', 'ExternalInput', 'Values', {values});
endfunction
