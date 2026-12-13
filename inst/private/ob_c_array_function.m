function lines = ob_c_array_function (name, shape, input, output, index = [])
  % Octave's column-major storage makes each reduction a contiguous slice.
  if (strcmp (name, 'vec'))
    lines = {sprintf('  memcpy(v+%d,v+%d,%d*sizeof(double));', output, input, prod(shape))};
    return;
  endif
  width = ob_c_unary_shape (name, shape)(2);
  count = prod (shape) / width;
  lines = {sprintf('  for(size_t c=0;c<%d;++c){', width), ...
           sprintf('    const double *a=v+%d+c*%d;', input, count)};
  if (strcmp (name, 'sum'))
    lines{end+1} = sprintf ('    double value=0.0;for(size_t r=0;r<%d;++r)value+=a[r];', count);
  else
    % Strict comparison retains the first equal value and its one-based index.
    comparison = '<';
    if (strcmp (name, 'max')), comparison = '>'; endif
    lines{end+1} = sprintf ('    size_t best=0;for(size_t r=1;r<%d;++r)if(a[r]%sa[best])best=r;', count, comparison);
    lines{end+1} = '    double value=a[best];';
    if (! isempty (index))
      lines{end+1} = sprintf ('    v[%d+c]=(double)(best+1);', index);
    endif
  endif
  lines{end+1} = sprintf ('    v[%d+c]=value;}', output);
endfunction
