function signals = ob_conditional_inputs (inputs, time, ports)
  % Each child receives one held sample per data port. Validate the shared
  % time once and construct the normalized single-row ob_input_signal form.
  if (! isnumeric (time) || ! isscalar (time) || ! isreal (time) || ! isfinite (time))
    error ('ob_input_signal: times must be a nonempty finite real vector');
  endif
  time = full (double (time));
  signals = cell (1, ports);
  for port = 1:ports
    value = inputs{port};
    if (! isnumeric (value) || ! isreal (value) || isempty (value) ...
        || ndims (value) > 2 || any (! isfinite (value(:))))
      error ('ob_run: conditional data input %d must be a finite real numeric matrix', port);
    endif
    signals{port} = struct ('t', time, 'values', full (double (value(:)')), ...
                            'shape', size (value), 'method', 'zoh');
  endfor
endfunction
