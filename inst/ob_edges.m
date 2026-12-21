function edges = ob_edges (model)
  ## -*- texinfo -*-
  ## @deftypefn {} {@var{edges} =} ob_edges (@var{model})
  ## Return canonical connections as an N-by-4 matrix.
  ## Columns are source block, source output port, target block and target
  ## input port.  Legacy N-by-2 connections use source port 1 and assign
  ## target ports in row order.  An empty model returns a 0-by-4 matrix.
  ## This checks connection syntax; block and port existence are validated
  ## by model operations such as @code{ob_connect}.
  ##
  ## Inputs:
  ##
  ## @table @var
  ## @item model
  ## Octave Blocks model struct; only its @code{edges} field is read.
  ## @end table
  ##
  ## Outputs:
  ##
  ## @table @var
  ## @item edges
  ## N-by-4 matrix with one
  ## @code{[source source_port target target_port]} row per connection.
  ## @end table
  ##
  ## Example:
  ##
  ## @example
  ## edges = ob_edges (ob_example ());
  ## @end example
  ## @seealso{ob_connect, ob_disconnect}
  ## @end deftypefn

  raw = model.edges;
  if (isnumeric (raw) && isequal (size (raw), [0 0])), raw = zeros (0, 4); endif
  if (! isnumeric (raw) || ! isreal (raw) || ndims (raw) != 2 ...
      || ! any (columns (raw) == [2 4]) || any (! isfinite (raw(:))) ...
      || any (raw(:) < 1) || any (raw(:) != fix (raw(:))))
    error ("ob_edges: connections must be valid block indices/ports in an N-by-2 or N-by-4 matrix");
  endif
  if (columns (raw) == 4)
    edges = raw;
  else
    edges = zeros (rows (raw), 4);
    if (isempty(raw)), return; endif
    edges(:,[1 3]) = raw;
    edges(:,2) = 1;
    % Count each target's incoming wires in original row order. Grouping IDs
    % avoids storage proportional to the largest (possibly invalid) block ID.
    % An explicit row key preserves order without assuming a stable sort.
    [unused,unused,group] = unique (raw(:,2));
    ordinal = (1:rows(raw))';
    [unused,permutation] = sortrows ([group ordinal],[1 2]);
    sorted = group(permutation);
    starts = zeros(rows(raw),1);
    first = [true; diff(sorted)!=0];
    starts(first) = find(first);
    edges(permutation,4) = ordinal-cummax(starts)+1;
  endif
endfunction
