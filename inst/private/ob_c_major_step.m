function lines = ob_c_major_step (flat, options, close_time, base = 'start')
  % Bound a scheduled interval without committing inherited discrete states.
  % Every private hold has a companion explicit clock for its logged output.
  % BASE names the C variable holding the last processed scheduled boundary
  % (or accepted event); splits at Step times and input knots do not move it,
  % as ob_runtime_engine bounds each scheduled interval from its start.
  lines = {};
  if (isempty (flat.major_holds) || strcmp (options.solver, 'rk4') || ! isfinite (options.maxstep)), return; endif
  lines = {sprintf('    const double major = %s + %.17g;', base, options.maxstep), ...
           sprintf('    if (major < end && !%s(major, end, work.start_time)) end = major;', close_time), ...
           '    if (end <= start) return OB_BAD_ARGUMENT;'};
endfunction
