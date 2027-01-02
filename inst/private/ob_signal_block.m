function [body, shape, planar] = ob_signal_block (spec, shapes, given_planar, name)
  % [BODY, SHAPE, PLANAR] = ob_signal_block (SPEC, SHAPES, GIVEN_PLANAR, NAME)
  % The body of a command-API block that reorders, joins or selects signal
  % elements, for inputs of the SHAPES that ob_expand_initial_outputs found.
  % Every body is linear routing (Gain, Product with a constant, Sum), plus
  % Switch blocks for an index that arrives at a port, so all backends run it.
  %
  % A signal has no separate one-dimensional form here: a vector is a column,
  % or a row when a parameter was written as one. GIVEN_PLANAR(k) marks an
  % input that Simulink treats as a two-dimensional row or column, and PLANAR
  % an output of that kind.
  %
  % SPEC.kind is 'concatenate', 'reshape', 'permute', 'width', 'specify',
  % 'copy', 'select', 'element' (a switch with one data port), 'reduce' (one
  % number from all elements) or 'assign'; library blocks fill the other fields. A bus that is
  % read as a vector is a 'concatenate' with the field 'bus'.
  B = @ob_builder_block;
  body = B ();
  count = numel (shapes);
  sources = zeros (1, count);
  for k = 1:count
    [body, sources(k)] = B (body, 'Inport', k, sprintf ('u%d', k), .05, k / (count + 1));
  endfor
  planar = false;
  if (strcmp (spec.kind, 'concatenate') || strcmp (spec.kind, 'select'))
    for k = 1:count
      % A one-dimensional vector counts as a column.
      if (shapes{k}(1) == 1 && shapes{k}(2) > 1 && ! given_planar(k))
        [body, sources(k)] = B (body, 'Function', [], 'vec', .12, k / (count + 1), sources(k));
        shapes{k} = fliplr (shapes{k});
      endif
    endfor
  endif
  given = shapes{1};
  n = prod (given);
  switch (spec.kind)
    case 'concatenate'
      if (isfield (spec, 'bus')), check_bus (shapes, given_planar, name); endif
      [body, y, shape, planar] = concatenate (body, sources, shapes, given_planar, spec.dimension, name);
    case {'reshape', 'permute'}
      order = reshape (1:n, given);
      if (strcmp (spec.kind, 'permute'))
        order = permute (order, spec.order);
        planar = true;
      else
        shape = spec.shape;
        planar = ! isequal (shape, 'vector') && ! isscalar (shape);
        if (isempty (shape)), shape = shapes{2}; planar = given_planar(2);
        elseif (isscalar (shape)), shape = [shape 1];
        elseif (any (strcmp (shape, {'vector', 'column'}))), shape = [n 1];
        elseif (isequal (shape, 'row')), shape = [1 n]; endif
        if (prod (shape) != n)
          error ('ob_simulink:InvalidParameter', '%s cannot reshape its [%d %d] input to [%d %d]', name, given, shape);
        endif
        order = reshape (order, shape);
      endif
      shape = size (order);
      [body, y] = reorder (body, sources(1), given, order);
    case 'width'
      shape = [1 1];
      [body, y] = B (body, 'Constant', n, 'Width', .5, .5);
    case 'specify'
      wanted = spec.shape;
      % A one-dimensional vector fits a row, a column and a plain length.
      if (! (isequal (wanted, -1) || isequal (wanted, given) || (any (given == 1) && isequal (wanted, n)) ...
             || (any (given == 1) && ! given_planar(1) && isequal (wanted, fliplr (given)))))
        error ('ob_simulink:InvalidParameter', 'The input of %s is [%d %d]; its Dimensions parameter requires %s', ...
               name, given, mat2str (spec.shape));
      endif
      shape = given;
      planar = given_planar(1);
      y = sources(1);
      if (numel (wanted) == 2)
        shape = wanted;
        planar = true;
        [body, y] = reorder (body, y, given, reshape (1:n, wanted));
      elseif (wanted > 0)
        planar = false;
      endif
    case 'copy'
      shape = given;
      planar = given_planar(1);
      y = sources(1);
    case 'select'
      [body, y, shape, planar] = choose (body, sources, shapes, given_planar, spec, name);
    case 'element'
      [body, y, shape, planar] = choose (body, sources([2 1]), shapes([2 1]), given_planar([2 1]), spec, name);
    case 'reduce'
      [body, y] = reduce (body, sources(1), given, spec.operation);
      shape = [1 1];
    case 'assign'
      [body, y] = assign (body, sources, shapes, spec.index, name);
      shape = given;
      planar = given_planar(1);
  endswitch
  if (any (y == sources)), [body, y] = B (body, 'Gain', 1, 'Copy', .5, .5, y); endif
  [body, port] = B (body, 'Outport', 1, 'y', .95, .5, y);
  if (isfield (spec, 'rate') && spec.rate(1) > 0), body = ob_hold_builder_output (body, port, zeros (shape), spec.rate); endif
endfunction

function [body, y] = reduce (body, y, shape, operation)
  % The sum or product of all elements, or its negative or reciprocal.
  B = @ob_builder_block;
  n = prod (shape);
  if (n > 1), [body, y] = B (body, 'Function', [], 'vec', .2, .5, y); endif
  if (any (operation == '+-'))
    if (n > 1), [body, y] = B (body, 'Function', [], 'sum', .5, .5, y); endif
    if (operation == '-'), [body, y] = B (body, 'Gain', -1, 'Negative', .8, .5, y); endif
    return;
  endif
  factors = y;
  for k = 2:n, factors(k) = factors(1); endfor
  for k = 1:(n * (n > 1)), [body, factors(k)] = B (body, 'Gain', double (1:n == k), 'Element', .4, k / (n + 1), factors(k)); endfor
  y = factors(1);
  for k = 2:n, [body, y] = B (body, 'Function', [], 'times', .5 + .2 * k / n, .5, [y factors(k)]); endfor
  if (operation == '/')
    [body, one] = B (body, 'Constant', 1, 'One', .7, .8);
    [body, y] = B (body, 'Function', [], 'rdivide', .8, .5, [one y]);
  endif
endfunction

function [body, y] = assign (body, sources, shapes, index, name)
  % The first input with the elements INDEX replaced by the second.
  if (any (cellfun (@(shape) all (shape > 1), shapes)))
    error ('ob_simulink:UnsupportedFeature', '%s assigns elements of vectors only, not of a matrix', name);
  endif
  n = prod (shapes{1}); count = prod (shapes{2});
  if (max (index) > n)
    error ('ob_simulink:InvalidParameter', '%s assigns element %d of a signal with %d elements', name, max (index), n);
  elseif (count != numel (index) && count != 1)
    error ('ob_simulink:InvalidParameter', '%s has %d indices for %d new elements', name, numel (index), count);
  endif
  B = @ob_builder_block;
  place = eye (n)(:,index);
  if (count == 1), place = sum (place, 2);
  elseif (shapes{2}(1) == 1), [body, sources(2)] = B (body, 'Function', [], 'vec', .2, .3, sources(2)); endif
  [body, put] = B (body, 'Gain', place, 'Put', .4, .3, sources(2));
  if (shapes{1}(2) > 1), [body, put] = reorder (body, put, [n 1], 1:n); endif
  keep = ones (shapes{1}); keep(index) = 0;
  [body, keep] = B (body, 'Constant', keep, 'Kept elements', .2, .9);
  [body, kept] = B (body, 'Function', [], 'times', .4, .7, [keep sources(1)]);
  [body, y] = B (body, 'Sum', [], 'Assign', .7, .5, [kept put]);
endfunction

function check_bus (shapes, planar, name)
  % A bus that is read as a vector: a scalar fits everywhere, a matrix nowhere.
  sizes = vertcat (shapes{:});
  matrix = find (all (sizes > 1, 2), 1);
  if (! isempty (matrix))
    error ('ob_simulink:BusInput', '%s: signal %d of the bus is a [%d %d] matrix, which does not fit in a vector; add a Bus Selector', ...
           name, matrix, sizes(matrix,:));
  elseif (any (sizes(:,1) > 1 & planar(:)) && any (sizes(:,2) > 1 & planar(:)))
    error ('ob_simulink:BusInput', '%s: a bus with a row and a column does not fit in a vector; add a Bus Selector', name);
  endif
endfunction

function [body, y, shape, planar] = concatenate (body, sources, shapes, given_planar, dimension, name)
  sizes = vertcat (shapes{:});
  planar = true;
  if (dimension == 0)
    if (! all (any (sizes == 1, 2)))
      error ('ob_simulink:InvalidParameter', '%s joins vectors only; set Mode to Multidimensional array for a matrix', name);
    endif
    row = any (sizes(:,2) > 1);
    planar = any (given_planar);
    dimension = 1 + row;
    for k = find (row & sizes(:,1)' > 1)
      if (given_planar(k))
        error ('ob_simulink:InvalidParameter', '%s cannot join a row and a column in Vector mode', name);
      endif
      [body, sources(k)] = reorder (body, sources(k), sizes(k,:), 1:sizes(k,1));
      sizes(k,:) = fliplr (sizes(k,:));
    endfor
  endif
  other = 3 - dimension;
  if (any (sizes(:,other) != sizes(1,other)))
    error ('ob_simulink:InvalidParameter', '%s cannot join its inputs %s along dimension %d', name, mat2str (sizes), dimension);
  endif
  B = @ob_builder_block;
  total = sum (sizes(:,dimension));
  first = 0;
  y = [];
  count = numel (sources);
  for k = 1:count
    width = sizes(k,dimension);
    place = eye (total)(:,first + (1:width));
    first += width;
    if (count == 1)
      term = sources(k);
    elseif (dimension == 1)
      [body, term] = B (body, 'Gain', place, 'Place', .4, k / (count + 1), sources(k));
    else
      [body, place] = B (body, 'Constant', place', 'Columns', .3, k / (count + 1));
      [body, term] = B (body, 'Product', [], 'Place', .4, k / (count + 1), [sources(k) place]);
    endif
    [body, y] = add (body, y, term);
  endfor
  shape = sizes(1,:);
  shape(dimension) = total;
endfunction

function [body, y] = add (body, y, term)
  if (isempty (y)), y = term;
  else [body, y] = ob_builder_block (body, 'Sum', [], 'Join', .8, .5, [y term]); endif
endfunction

function [body, y] = reorder (body, source, given, order)
  % Output element (i,j) is the input element with linear index ORDER(i,j).
  B = @ob_builder_block;
  y = source;
  if (isequal (order, reshape (1:prod (given), given))), return; endif
  if (given(2) > 1), [body, y] = B (body, 'Function', [], 'vec', .2, .5, y); endif
  if (isequal (order, (1:prod (given))')), return; endif
  vector = y;
  y = [];
  count = columns (order);
  for k = 1:count
    [body, term] = B (body, 'Gain', eye (prod (given))(order(:,k),:), 'Elements', .4, k / (count + 1), vector);
    if (count > 1)
      [body, place] = B (body, 'Constant', double (1:count == k), 'Column', .4, k / (count + 1));
      [body, term] = B (body, 'Product', [], 'Place', .6, k / (count + 1), [term place]);
    endif
    [body, y] = add (body, y, term);
  endfor
endfunction

function [body, y, shape, planar] = choose (body, sources, shapes, given_planar, spec, name)
  % Select along each dimension in turn. SPEC.options{d} is 'all', 'vector'
  % or 'start'; SPEC.indices{d} is empty when an input port gives the index.
  B = @ob_builder_block;
  shape = shapes{1};
  y = sources(1);
  planar = given_planar(1);
  port = 1;
  outside = [];
  if (numel (spec.options) == 1)
    if (all (shape > 1))
      error ('ob_simulink:InvalidParameter', 'The input of %s is a [%d %d] matrix; set NumberOfDimensions to 2', name, shape);
    endif
    if (spec.width > 0 && prod (shape) != spec.width)
      error ('ob_simulink:InvalidParameter', 'The input of %s has %d elements where InputPortWidth is %d', name, prod (shape), spec.width);
    endif
    if (shape(2) > 1)
      spec.options = {'all', spec.options{1}}; spec.indices = {[], spec.indices{1}}; spec.sizes = [1 spec.sizes];
    endif
  else
    if (any (shape == 1) && prod (shape) > 1 && ! planar)
      % A one-dimensional vector counts as a row, unless the fixed indices
      % need more than one row and only one column.
      wanted = [1 prod(shape)];
      least = cellfun (@(index) max ([1 index]), spec.indices);
      if (least(1) > 1 && least(2) == 1), wanted = fliplr (wanted); endif
      [body, y] = reorder (body, y, shape, reshape (1:prod (shape), wanted));
      shape = wanted;
    endif
    planar = true;
  endif
  for d = 1:numel (spec.options)
    option = spec.options{d};
    index = spec.indices{d};
    extent = shape(d);
    if (strcmp (option, 'all')), continue; endif
    if (isempty (index))
      port++;
      width = prod (shapes{port});
      if (! any (shapes{port} == 1) || (strcmp (option, 'start') && width > 1))
        error ('ob_simulink:InvalidParameter', 'Index port %d of %s takes %s, not a [%d %d] signal', port, name, ...
               {'a vector', 'a scalar'}{1 + strcmp(option, 'start')}, shapes{port});
      endif
      size_ = 1;
      if (strcmp (option, 'start')), size_ = spec.sizes(d); endif
      if (size_ > extent)
        error ('ob_simulink:InvalidParameter', '%s cannot select %d of the %d elements of dimension %d', name, size_, extent, d);
      endif
      count = extent - size_ + 1;
      choices = zeros (1, count);
      for k = 1:count, [body, choices(k)] = pick (body, y, extent, k - 1 + (1:size_), d); endfor
      total = [];
      for k = 1:width
        control = sources(port);
        if (width > 1), [body, control] = B (body, 'Gain', double (1:width == k), 'Index', .3, .9, control); endif
        [body, term] = switch_chain (body, control, choices, spec.base);
        [body, wrong] = index_error (body, control, spec.base, count);
        [body, outside] = add (body, outside, wrong);
        if (width > 1), [body, term] = put (body, term, width, k, d); endif
        [body, total] = add (body, total, term);
      endfor
      y = total;
      shape(d) = width * size_;
    else
      if (any (index > extent))
        error ('ob_simulink:InvalidParameter', '%s selects element %d of the %d in dimension %d', name, max (index) - 1 + spec.base, extent, d);
      endif
      [body, y] = pick (body, y, extent, index, d);
      shape(d) = numel (index);
    endif
  endfor
  first = -Inf;
  if (isfield (spec, 'first')), first = spec.first; endif
  body = watch_index (body, outside, first);
endfunction

function [body, y] = pick (body, source, extent, index, d)
  % Rows (D = 1) or columns (D = 2) INDEX of a signal.
  if (isequal (index(:)', 1:extent)), y = source; return; endif
  part = eye (extent)(index,:);
  if (d == 1)
    [body, y] = ob_builder_block (body, 'Gain', part, 'Rows', .4, .4, source);
  else
    [body, part] = ob_builder_block (body, 'Constant', part', 'Columns', .35, .6);
    [body, y] = ob_builder_block (body, 'Product', [], 'Select', .4, .6, [source part]);
  endif
endfunction

function [body, y] = put (body, source, extent, position, d)
  % SOURCE as row or column POSITION of a signal with EXTENT of them.
  part = double (1:extent == position);
  if (d == 1)
    [body, y] = ob_builder_block (body, 'Gain', part', 'Place', .7, .4, source);
  else
    [body, part] = ob_builder_block (body, 'Constant', part, 'Place column', .65, .6);
    [body, y] = ob_builder_block (body, 'Product', [], 'Place', .7, .6, [source part]);
  endif
endfunction

function [body, wrong] = index_error (body, control, base, count)
  % 1 when the integer part of CONTROL is not one of the COUNT positions.
  B = @ob_builder_block;
  [body, one] = B (body, 'Constant', 1, 'One', .4, .95);
  [body, zero] = B (body, 'Constant', 0, 'Zero', .4, .99);
  [body, wrong] = B (body, 'Switch', base + count, 'Above', .5, .95, [one control zero]);
  if (base == 1)
    [body, below] = B (body, 'Switch', 1, 'Below', .5, .99, [zero control one]);
  else
    [body, below] = B (body, 'Gain', -1, 'Negative', .45, .99, control);
    [body, below] = B (body, 'Switch', 1, 'Below', .5, .99, [one below zero]);
  endif
  [body, wrong] = B (body, 'Sum', [], 'Outside', .55, .97, [wrong below]);
endfunction

function body = watch_index (body, outside, first)
  % The time while an index is outside its range from time FIRST on, for the
  % check that sim makes after a run (merge_conflicts in ob_simulink.m).
  if (isempty (outside)), return; endif
  B = @ob_builder_block;
  [body, clock] = B (body, 'Time', 0, 'Time', .6, .9);
  [body, never] = B (body, 'Constant', -1e300, 'Never', .6, .99);
  if (isfinite (first))
    [body, zero] = B (body, 'Constant', 0, 'Zero', .6, .99);
    [body, outside] = B (body, 'Switch', first, 'Started', .65, .95, [outside clock zero]);
  endif
  [body, time] = B (body, 'Switch', .5, 'Conflict', .7, .95, [clock outside never]);
  body = B (body, 'Scope', [], 'Conflict time', .8, .95, time);
endfunction

function [body, y] = switch_chain (body, control, choices, base)
  % Choice K for a control from BASE + K - 1 up to the next integer.
  y = choices(1);
  for k = 2:numel (choices)
    [body, y] = ob_builder_block (body, 'Switch', base + k - 1, 'Choice', .55, .5, [choices(k) control y]);
  endfor
endfunction
