function lines = ob_c_state_rates (entries, compact)
  % Match ob_c_active_states. IDA provides storage only for active rates.
  lines = {};
  if (! compact)
    lines = {sprintf('  memset(dy,0,%d*sizeof(double));',max(1,sum([entries.size])))};
  endif
  offset = 0;
  for e = entries
    if (compact)
      lines{end+1} = sprintf ('  if(%s){memcpy(dy,m->%svalue+%d,%d*sizeof(double));dy+=%d;}', ...
                              e.guard, e.access, e.source, e.size, e.size);
    else
      lines{end+1} = sprintf ('  if(%s)memcpy(dy+%d,m->%svalue+%d,%d*sizeof(double));', ...
                              e.guard, offset, e.access, e.source, e.size);
    endif
    offset += e.size;
  endfor
endfunction
