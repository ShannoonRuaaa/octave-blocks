function [ok, detail] = ob_engine_compare (ra, re, varargin)
  % Compare an accelerate = true result with an accelerate = 'engine' one.
  %
  %   [ok, detail] = ob_engine_compare (ra, re)
  %   same = ob_engine_compare ('same_bits', a, b)
  %
  % ok is true when both results have the same fields in the same order and
  % every field is isequaln and bit for bit equal (same_bits: isequaln alone
  % takes +0 == -0 and ignores NaN payloads), except
  % solver_options.accelerate, which records the mode (true and 'engine').
  % detail names the differing fields and the first differing element of
  % flat_values ('' when ok).  The second form compares two values with
  % same_bits.
  if (ischar (ra) && strcmp (ra, 'same_bits'))
    ok = same_bits (re, varargin{1});
    detail = '';
    return;
  endif
  if (isfield (re, 'solver_options') && isfield (ra, 'solver_options'))
    if (! isequal (re.solver_options.accelerate, 'engine'))
      ok = false;
      detail = 'engine result does not record accelerate = ''engine''';
      return;
    endif
    re.solver_options.accelerate = ra.solver_options.accelerate;
  endif
  names = fieldnames (ra)';
  bad = {};
  if (! isequal (names, fieldnames (re)')), bad{end+1} = 'field order'; endif
  for name = names
    if (! isfield (re, name{1}))
      bad{end+1} = [name{1} ' (missing)'];
    elseif (! isequaln (ra.(name{1}), re.(name{1})))
      bad{end+1} = name{1};
    elseif (! same_bits (ra.(name{1}), re.(name{1})))
      bad{end+1} = [name{1} ' (bits only)'];
    endif
  endfor
  ok = isempty (bad);
  detail = '';
  if (ok), return; endif
  detail = ['differs: ' strjoin(bad, ', ')];
  if (any (strncmp (bad, 'flat_values', 11)))
    detail = [detail '; ' first_difference(ra.flat_values, re.flat_values, ra.t)];
  endif
  if (any (strncmp (bad, 'integration_steps', 17)))
    detail = [detail sprintf('; integration_steps %.17g vs %.17g', ra.integration_steps, re.integration_steps)];
  endif

endfunction

function same = same_bits (a, b)
  % isequaln, but floats compared as bit patterns.
  same = strcmp (class (a), class (b)) && isequal (size (a), size (b));
  if (! same), return; endif
  if (iscell (a))
    for k = 1:numel (a)
      if (! same_bits (a{k}, b{k})), same = false; return; endif
    endfor
  elseif (isstruct (a))
    names = fieldnames (a);
    same = isequal (names, fieldnames (b));
    for k = 1:numel (a)
      for f = 1:numel (names)
        if (! same), return; endif
        same = same_bits (a(k).(names{f}), b(k).(names{f}));
      endfor
    endfor
  elseif (isfloat (a))
    same = issparse (a) == issparse (b) && isreal (a) == isreal (b) ...
           && isequal (float_bits (real (a)), float_bits (real (b))) ...
           && isequal (float_bits (imag (a)), float_bits (imag (b)));
  else
    same = isequaln (a, b);
  endif
endfunction

function bits = float_bits (x)
  x = full (x(:));
  if (isa (x, 'single')), bits = typecast (x, 'uint32'); else bits = typecast (x, 'uint64'); endif
endfunction

function text = first_difference (a, b, t)
  % First (sample, block, element) where the two flat_values differ.
  if (! isequal (size (a), size (b)))
    text = sprintf ('flat_values size %s vs %s', mat2str (size (a)), mat2str (size (b)));
    return;
  endif
  for s = 1:rows (a)
    for id = 1:columns (a)
      x = a{s, id}; y = b{s, id};
      if (same_bits (x, y)), continue; endif
      if (! isequal (size (x), size (y)) || ! isa (x, 'double') || ! isa (y, 'double') ...
          || ! isreal (x) || ! isreal (y))
        text = sprintf ('sample %d block %d: %s %s vs %s %s', s, id, class (x), mat2str (size (x)), ...
                        class (y), mat2str (size (y)));
        return;
      endif
      k = find (float_bits (x) != float_bits (y), 1);
      text = sprintf (['first at sample %d (t = %.17g) block %d element %d: accel %.17g [%s] ' ...
                       'engine %.17g [%s]'], s, t(s), id, k, x(k), num2hex (x(k)), ...
                      y(k), num2hex (y(k)));
      return;
    endfor
  endfor
  text = 'no element differs';
endfunction
