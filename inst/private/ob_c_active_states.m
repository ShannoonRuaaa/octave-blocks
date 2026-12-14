function lines = ob_c_active_states (entries, compact = false)
  % IDA requires a contiguous active vector. RK solvers use fixed slots.
  lines = {'static size_t ob_active_count(const ob_model *m){', ...
           '  size_t n=0; (void)m;'};
  pack = {'static void ob_pack_active(const ob_model *m,double *y){'};
  unpack = {'static void ob_unpack_active(ob_model *m,const double *y){'};
  offset = 0;
  for e = entries
    lines{end+1} = sprintf ('  if(%s)n+=%d;', e.guard, e.size);
    if (compact)
      pack{end+1} = sprintf ('  if(%s){memcpy(y,m->%sstate+%d,%d*sizeof(double));y+=%d;}', ...
                             e.guard, e.access, e.state, e.size, e.size);
      unpack{end+1} = sprintf ('  if(%s){memcpy(m->%sstate+%d,y,%d*sizeof(double));y+=%d;}', ...
                               e.guard, e.access, e.state, e.size, e.size);
      continue;
    endif
    pack{end+1} = sprintf ('  if(%s)memcpy(y+%d,m->%sstate+%d,%d*sizeof(double));', ...
                           e.guard, offset, e.access, e.state, e.size);
    unpack{end+1} = sprintf ('  if(%s)memcpy(m->%sstate+%d,y+%d,%d*sizeof(double));', ...
                             e.guard, e.access, e.state, offset, e.size);
    offset += e.size;
  endfor
  lines = [lines {'  return n;}'} pack {'}'} unpack {'}'}];
endfunction
