function control = ob_conditional_signals (inputs, ports, combined)
  % Use the compiled port count and mode even when the child is inactive.
  if (numel (inputs) != ports+1+combined)
    error ('ob_run: conditional Subsystem needs data ports followed by its control ports (enable then trigger for combined modes)');
  endif
  control = inputs{end};
  if ((! isnumeric(control) && ! islogical(control)) || ! isreal(control) ...
      || ! isscalar(control) || ! isfinite(control))
    error ('ob_run: conditional control must be a finite real scalar');
  endif
endfunction
