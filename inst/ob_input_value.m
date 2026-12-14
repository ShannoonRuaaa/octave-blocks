function value = ob_input_value (signal, time, left_limit = false)
  % Evaluate a normalized ob_input_signal at one query time.
  %
  %   value = ob_input_value (signal, time, left_limit)
  %
  % 'zoh' signals hold the preceding sample; 'linear' signals interpolate
  % each component between adjacent samples. The first sample is held
  % before the first time and the last sample after the final time,
  % except as follows. A signal with zero_after is zero strictly after
  % its final time. A signal with repeat_step repeats its rows cyclically
  % from its first time: row k starts at t(1) + (k-1)*repeat_step, plus
  % whole cycles. A query within clock rounding of such a start, such as
  % 0.3 against 3*0.1, counts as that start.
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
  if (isfield (signal, 'repeat_step') && time >= times(1))
    step = signal.repeat_step;
    tick = round ((time - times(1)) / step);
    if (! isfinite (tick) || tick > flintmax () - 1)
      error ('ob_input_value: repetition count exceeds the exact clock range');
    endif
    % Use the clock tolerance for decimal times such as 0.3 and 3*0.1.
    hit = times(1) + tick*step;
    slack = min (step / 16, 8 * eps (1) * max ([realmin() abs(times(1)) abs(time) abs(hit)]));
    if (tick > 0 && (hit - time > slack || (left_limit && abs (hit-time) <= slack)))
      tick -= 1;
    endif
    value = reshape (signal.values(1 + mod (tick, numel(times)), :), signal.shape);
    return;
  endif
  if (isfield (signal, 'zero_after') && signal.zero_after ...
      && (time > times(end) || (time == times(end) && ! left_limit && isfield (signal, 'flow_read'))))
    value = zeros (signal.shape);
    return;
  endif
  if (time < times(1))
    row = signal.values(1, :);
  elseif (time > times(end))
    row = signal.values(end, :);
  else
    % lookup returns the last matching row, so interpolation never uses
    % a zero-width interval. At a jump the incoming linear segment ends
    % on the first matching row, while a hold still uses the prior knot.
    if (isa (time, 'double')), index = lookup (times, time);
    else index = find (times <= time, 1, 'last'); endif
    held = strcmp (signal.method, 'zoh');
    if (times(index) == time)
      % Repeated timestamps are jumps: a left limit takes the row before the
      % group.  A non-double query compares in its own class, where distinct
      % double knots can look equal; for linear tables keep the historical
      % value there instead of walking back through them.
      if (left_limit && (held || isa (time, 'double')))
        while (index > 1 && times(index-1) == time), index -= 1; endwhile
        if (held && index > 1), index -= 1; endif
      endif
      row = signal.values(index, :);
    elseif (held)
      row = signal.values(index, :);
    else
      alpha = (time - times(index)) / (times(index + 1) - times(index));
      row = (1 - alpha) * signal.values(index, :) + alpha * signal.values(index + 1, :);
    endif
  endif
  value = reshape (row, signal.shape);
endfunction
