function lines = ob_c_major_step (flat, options, close_time)
  % Bound a scheduled interval without committing inherited discrete states.
  % Every private hold has a companion explicit clock for its logged output.
  lines = {};
  if (isempty (flat.major_holds) || strcmp (options.solver, 'rk4') || ! isfinite (options.maxstep)), return; endif
  lines = {sprintf('    const double major = start + %.17g;', options.maxstep), ...
           sprintf('    if (major < end && !%s(major, end, work.start_time)) end = major;', close_time), ...
           '    if (end <= start) return OB_BAD_ARGUMENT;'};
endfunction
