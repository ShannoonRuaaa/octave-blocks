function output = ob_control_output (block, inputs, id, mode = [], simulink = false)
  % Native primitives require finite matrices. The command API allows
  % nonfinite signals at its explicit control ports during interpretation.
  count = 1;
  if (strcmp (block.type, "Switch")), count = 3; endif
  if (numel (inputs) != count)
    error ("ob_run: %s block %d needs %d inputs", block.type, id, count);
  endif
  % Finite real full double scalars, the usual signals, need neither the
  % per-port checks nor conversion; anything else takes the general loop,
  % which converts and reports the first invalid port.
  if (count == 1)
    input = inputs{1};
    scalar = isa (input, 'double') && isscalar (input) && isreal (input) ...
             && ! issparse (input) && isfinite (input);
  else
    scalar = all (cellfun ('isclass', inputs, 'double')) && all (cellfun ('prodofsize', inputs) == 1);
    if (scalar)
      packed = [inputs{:}];
      scalar = isreal (packed) && ! issparse (packed) && all (isfinite (packed));
    endif
  endif
  if (! scalar)
    for port = 1:count
      input = inputs{port};
      if (! isnumeric (input) || ! isreal (input) || isempty (input) ...
          || ndims (input) > 2 || (! simulink && any (! isfinite (input(:)))))
        error ("ob_run: %s block %d input %d must be a nonempty finite real numeric matrix", ...
               block.type, id, port);
      endif
      inputs{port} = full (double (input));
    endfor
  endif
  value = double (block.value);
  switch (block.type)
    case "Saturation"
      if (isempty (mode))
        output = min (max (inputs{1}, value(1)), value(2));
      else
        output = inputs{1};
        output(mode < 0) = value(1); output(mode > 0) = value(2);
      endif
    case "Dead Zone"
      input = inputs{1};
      output = zeros (size (input));
      below = input < value(1); above = input > value(2);
      if (! isempty (mode)), below = mode < 0; above = mode > 0; endif
      output(below) = input(below) - value(1);
      output(above) = input(above) - value(2);
    case "Switch"
      if (simulink)
        % The command API expands scalar data to the control width.
        first = find (cellfun ('prodofsize', inputs) != 1, 1);
        if (! isempty (first))
          for k = [1 3]
            if (isscalar (inputs{k})), inputs{k} = repmat (inputs{k}, size (inputs{first})); endif
          endfor
        endif
      endif
      % Inputs are validated 2-D above, so size_equal matches comparing sizes.
      if (! size_equal (inputs{1}, inputs{3}))
        error ("ob_run: Switch block %d data inputs 1 and 3 must have identical shapes", id);
      endif
      if (! isscalar (inputs{2}) && ! size_equal (inputs{1}, inputs{2}))
        error ("ob_run: Switch block %d control input 2 must be scalar or match the data shape", id);
      endif
      selected = inputs{2} >= value;
      if (! isempty (mode)), selected = logical (mode); endif
      if (isscalar (selected))
        if (selected), output = inputs{1}; else output = inputs{3}; endif
      else
        output = ifelse (selected, inputs{1}, inputs{3});
      endif
    otherwise
      error ("ob_run: unsupported control block '%s'", block.type);
  endswitch
  if (simulink && count == 1)
    % Octave min/max ignore NaN. Simulink propagates it on these paths.
    output(isnan (inputs{1})) = NaN;
  elseif (! simulink && any (! isfinite (output(:))))
    error ("ob_run: %s block %d produced nonfinite output", block.type, id);
  endif
endfunction
