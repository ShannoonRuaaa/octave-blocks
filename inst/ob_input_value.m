function value = ob_input_value (signal, time, left_limit = false)
  % Query a normalized ob_input_signal. Default to holding the endpoint.
  %
  %   value = ob_input_value (signal, time, left_limit)
  %
  % 'zoh' signals hold the preceding sample; 'linear' signals interpolate
  % each component between adjacent samples.
  %
  % Inputs:
  %   signal      Struct returned by ob_input_signal.
  %   time        Query time, a finite real scalar.
  %   left_limit  true returns the left limit at time, e.g. the sample
  %               before a 'zoh' transition at a knot (default false).
  %
  % Outputs:
  %   value  Signal value at time, reshaped to signal.shape.
  %
  % Example:
  %   s = ob_input_signal ([0 1 2], [0; 10; 20], [1 1], 'zoh');
  %   ob_input_value (s, 1)          % 10
  %   ob_input_value (s, 1, true)    % 0, the left limit
  %   ob_input_value (s, 5)          % 20, endpoint held
  %
  % See also: ob_input_signal.
  if (! isnumeric (time) || ! isscalar (time) || ! isreal (time) || ! isfinite (time))
    error ('ob_input_value: query time must be a finite real scalar');
  endif
  times = signal.t;
  if (isfield (signal, 'zero_after') && signal.zero_after ...
      && (time > times(end) || (time == times(end) && ! left_limit && isfield (signal, 'flow_read'))))
    value = zeros (signal.shape);
    return;
  endif
  if (time <= times(1))
    row = signal.values(1, :);
  elseif (strcmp (signal.method, 'zoh'))
    if (numel(times) > 4096 && isa(time,'double') && isa(times,'double'))
      if (time > times(end) || (time == times(end) && !left_limit))
        index = numel(times);
      else
        index = lookup(times,time);
        if (left_limit && times(index)==time), index -= 1; endif
      endif
    elseif (left_limit), index = find (times < time, 1, 'last');
    else index = find (times <= time, 1, 'last'); endif
    row = signal.values(index, :);
  elseif (time >= times(end))
    row = signal.values(end, :);
  else
    if (numel(times) > 4096 && isa(time,'double') && isa(times,'double')), index = lookup (times, time);
    else index = find (times <= time, 1, 'last'); endif
    alpha = (time - times(index)) / (times(index + 1) - times(index));
    row = (1 - alpha) * signal.values(index, :) + alpha * signal.values(index + 1, :);
  endif
  value = reshape (row, signal.shape);
endfunction
