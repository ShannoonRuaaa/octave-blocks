function [txt, rpt] = sldiagnostics (sys, mode = 'All')
  % SLDIAGNOSTICS  Collect block counts, sample times, algebraic loops, and timing diagnostics.
  t0 = tic ();
  handles = ob_simulink ('findBlocks', sys);
  types = cell (numel (handles), 1);
  for k = 1:numel (handles)
    types{k} = ob_simulink ('get_param', handles(k), 'BlockType');
  endfor
  utypes = unique (types);
  counts = struct ('type', {}, 'count', {});
  for k = 1:numel (utypes)
    counts(k) = struct ('type', utypes{k}, 'count', sum (strcmp (types, utypes{k})));
  endfor
  loops = ob_simulink ('getAlgebraicLoops', sys);
  st = ob_simulink ('getSampleTimes', sys);
  elapsed = toc (t0);
  rpt = struct ('ModelName', ob_simulink ('bdroot', sys), 'Mode', mode, ...
                'NumBlocks', numel (handles), 'BlockCounts', counts, ...
                'NumAlgebraicLoops', numel (loops), 'SampleTimes', st, ...
                'ElapsedTime', elapsed);
  lines = {sprintf('sldiagnostics report for ''%s'' (mode: %s)', rpt.ModelName, mode), ...
           sprintf('  Total blocks:      %d', rpt.NumBlocks), ...
           sprintf('  Algebraic loops:   %d', rpt.NumAlgebraicLoops), ...
           sprintf('  Sample times:      %d', numel (st)), ...
           sprintf('  Analysis time (s): %.4f', elapsed)};
  txt = strjoin (lines, '\n');
endfunction
