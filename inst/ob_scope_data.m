function traces = ob_scope_data (result, id, port = 1)
  ## -*- texinfo -*-
  ## @deftypefn {} {@var{traces} =} ob_scope_data (@var{result}, @var{id}, @var{port})
  ## Flatten a logged signal into a numeric matrix with one row per time.
  ## @var{result} is returned by @code{ob_run}; @var{id} is a block index
  ## or a hierarchy path.  The optional output @var{port} defaults to 1.
  ## Signal elements become columns in column-major order.  Samples must
  ## be real numeric values of a fixed, nonempty shape.
  ##
  ## Inputs:
  ##
  ## @table @var
  ## @item result
  ## Result struct from @code{ob_run}.
  ## @item id
  ## Root block index, or a row of block indices through the hierarchy
  ## (e.g. @code{[1 2]} for block 2 inside root subsystem 1).
  ## @item port
  ## Output port number (default 1).
  ## @end table
  ##
  ## Outputs:
  ##
  ## @table @var
  ## @item traces
  ## Numeric matrix with one row per output time and one column per signal
  ## element.
  ## @end table
  ##
  ## Example:
  ##
  ## @example
  ## r = ob_run (ob_oscillator (), 0:0.1:10);
  ## traces = ob_scope_data (r, 4);
  ## plot (r.t, traces);
  ## @end example
  ## @seealso{ob_signal_values, ob_scope_paths}
  ## @end deftypefn

  if (isfield (result, "raw_values") && isfield (result, "signal_map"))
    path = id(:)';
    for k = 1:numel (result.signal_map)
      if (isequal (result.signal_map(k).path, path))
        ids = result.signal_map(k).outputs;
        if (port > numel (ids)), error ("ob_signal_values: output port does not exist"); endif
        fid = ids(port);
        if (result.raw_offsets(fid) < 0), error ("ob_scope_data: signal was not logged"); endif
        width = prod (result.raw_shapes{fid});
        cols = result.raw_offsets(fid) + (1:width);
        traces = result.raw_values(cols, :).';
        return;
      endif
    endfor
  endif
  if (isfield (result, "signal_map"))
    samples = ob_signal_values (result, id, port);
  else
    samples = result.values(:, id);
  endif
  label = sprintf ("%d/", id); label(end) = [];
  if (isempty (samples))
    error ("ob_scope_data: the scope has no samples");
  endif
  shape = size (samples{1});
  count = numel (samples{1});
  if (count == 0)
    error ("ob_scope_data: Scope %s has empty samples", label);
  endif
  % Pack ordinary scalar traces in one operation. Check the class before
  % concatenating so mixed numeric classes still convert one sample at a
  % time and invalid values retain the diagnostic below.
  if (count == 1 && all (cellfun ('isclass', samples(:), 'double')) ...
      && all (cellfun ('prodofsize', samples(:)) == 1) ...
      && all (cellfun (@isreal, samples(:))))
    traces = full (vertcat (samples{:}));
    return;
  endif
  traces = zeros (numel (samples), count);
  for step = 1:numel (samples)
    value = samples{step};
    if (! isnumeric (value) || ! isreal (value) || ! isequal (size (value), shape))
      error ("ob_scope_data: Scope %s needs real numeric samples of a fixed size", label);
    endif
    traces(step, :) = value(:)';
  endfor
endfunction
