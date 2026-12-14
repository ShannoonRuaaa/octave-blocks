function model = ob_discrete_fir (b, Ts = 0.1, x0 = 0, offset = 0, source = 'Dialog parameters', frame_size = [])
% OB_DISCRETE_FIR  Build a tapped delay line with fixed or time-varying weights.
%   model = ob_discrete_fir (b, Ts, x0, offset, source, frame_size)
%
%   Set frame_size to [samples channels] to filter down each column and
%   retain history across frames. Ts is then the frame period. Each
%   history sample is a scalar or a vector with one value per channel.
%
%   With source 'Input port', b declares the tap count. Port 2 supplies a
%   column of weights at each hit. All taps use the current weights, even
%   for samples captured earlier. Output is zero before the first hit.
%
%   At each hit, b(1) weights the current input and b(k+1) weights the
%   input k samples ago.  Each missing sample is x0, a finite scalar or
%   matrix matching the input shape.  Alternatively, supply a cell vector
%   with one sample per delay, newest first.  Until the first hit, the
%   current tap uses the newest supplied sample in this case.
%   For positive Ts the output holds between hits. With fixed weights and
%   uniform history it starts at sum(b)*x0. For Ts = 0 or -1 delays inherit the model
%   step and the current tap has direct feedthrough.
%
%   Inputs (b is required):
%     b           real finite coefficient vector; b(1) weights the current
%                 sample.  With source 'Input port' only numel (b) is used
%     Ts          sample period: Ts > 0 samples and holds the output, 0 or
%                 -1 inherits the model step (default 0.1)
%     x0          initial history: a finite scalar or a matrix of the
%                 input shape (for frames, one value per channel), or a
%                 cell vector of numel (b) - 1 such samples, newest first
%                 (default 0)
%     offset      sample-time offset, 0 <= offset < Ts; must be 0 when the
%                 rate is inherited (default 0)
%     source      'Dialog parameters' (default) or 'Input port'
%     frame_size  [] for sample-based input (default) or [samples channels]
%
%   Outputs:
%     model  virtual subsystem model (fields blocks, edges, execution and,
%            for Ts > 0, sample_times; port_shapes for frames or an
%            input port) for the value of a Subsystem block: Inport 1 is
%            the input u, Inport 2 (source 'Input port') the weight
%            column, Outport 1 the output y.
%
%   Example:
%     difference = ob_discrete_fir ([1 -1], 0.05);
%     m.blocks = struct ('type', {'Time', 'Subsystem', 'Scope'}, ...
%                        'value', {[], difference, []}, 'name', {'t', 'FIR', 'y'}, ...
%                        'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     y = ob_scope_data (ob_run (m, 0:0.05:1), 3);

  if (! ischar (source) || ! any (strcmpi (source, {'Dialog parameters', 'Input port'})))
    error ('ob_discrete_fir: source must be Dialog parameters or Input port');
  endif
  external = strcmpi (source, 'Input port');
  validateattributes (b, {'numeric'}, {'vector', 'nonempty', 'real', 'finite'}, ...
                      'ob_discrete_fir', 'b');
  [Ts, offset] = ob_builder_rate ('ob_discrete_fir', Ts, offset);
  b = full (double (b(:)));
  if (iscell (x0))
    if (! isvector (x0) || isempty (x0) || numel (x0) != numel (b) - 1)
      error ('ob_discrete_fir: supply one sample per delay, newest first');
    endif
    history = x0;
    for j = 1:numel (history)
      history{j} = initial_sample (history{j});
      if (! isequal (size (history{j}), size (history{1})))
        error ('ob_discrete_fir: all history samples must have the same shape');
      endif
    endfor
    held = b(1) * history{1};
    for j = 1:numel (history)
      held += b(j+1) * history{j};
    endfor
  else
    x0 = initial_sample (x0);
    history = repmat ({x0}, 1, numel (b) - 1);
    held = sum (b) * x0;
  endif
  if (! isempty (frame_size))
    validateattributes (frame_size, {'numeric'}, {'vector', 'numel', 2, 'real', 'finite', 'positive', 'integer'}, ...
                        'ob_discrete_fir', 'frame_size');
    frame_size = double (frame_size(:).');
    if (isscalar (held))
      held = repmat (held, frame_size);
    elseif (isvector (held) && numel (held) == frame_size(2))
      held = repmat (held(:).', frame_size(1), 1);
    else
      error ('ob_discrete_fir: frame history needs one value per channel');
    endif
  endif
  B = @ob_builder_block;
  model = B ();
  model = B (model, 'Inport', 1, 'u', 0.08, 0.8);
  if (! isempty (frame_size)), model.port_shapes = {frame_size}; endif
  if (external)
    model.port_shapes{2} = [numel(b) 1];
    model = B (model, 'Inport', 2, 'Num', 0.04, 0.36);
    held = zeros (size (held));
  endif
  if (! isempty (frame_size))
    [model, total, delays] = frame_filter (model, b, history, frame_size, external);
  else
    [model, total, delays] = sample_filter (model, b, history, external);
  endif
  [model, out] = B (model, 'Outport', 1, 'y', 0.95, 0.2, total);
  if (Ts > 0)
    model.sample_times = zeros (numel (model.blocks), 2);
    model.sample_times(delays, :) = repmat ([Ts offset], numel (delays), 1);
    model = ob_hold_builder_output (model, out, held, [Ts offset]);
  endif
endfunction

function [model, total, delays] = sample_filter (model, b, history, external)
  B = @ob_builder_block;
  tap = 1;
  weights = 2;
  delays = zeros (1, numel (b) - 1);
  for k = 1:numel (b)
    x = 0.08 + 0.68 * (k - 1) / max (1, numel (b) - 1);
    if (k > 1)
      [model, tap] = B (model, 'Unit Delay', history{k-1}, sprintf ('Delay %d', k-1), x, 0.8, tap);
      delays(k-1) = tap;
    endif
    if (external)
      selector = zeros (1, numel (b));
      selector(k) = 1;
      [model, weight] = B (model, 'Gain', selector, sprintf ('b%d', k), x, 0.65, weights);
      [model, term] = B (model, 'Function', [], 'times', x, 0.5, [tap weight]);
    else
      [model, term] = B (model, 'Gain', b(k), sprintf ('Tap %d', k), x, 0.5, tap);
    endif
    if (k == 1)
      total = term;
    else
      [model, total] = B (model, 'Sum', [], sprintf ('Sum %d', k), x, 0.2, [total term]);
    endif
  endfor
endfunction

function [model, total, delays] = frame_filter (model, b, history, shape, external)
  B = @ob_builder_block;
  m = shape(1);
  count = ceil (numel (history) / m);
  delays = zeros (1, count);
  previous = 1;
  total = [];
  % A frame j hits ago contributes tap j*m + row - column (zero based).
  % Group fixed coefficients into one convolution matrix per stored frame.
  for j = 0:count
    x = 0.12 + 0.6 * j / max (1, count);
    if (j > 0)
      initial = zeros (shape);
      for row = 1:m
        lag = j*m - row + 1;
        if (lag <= numel (history)), initial(row, :) = history{lag}(:).'; endif
      endfor
      [model, previous] = B (model, 'Unit Delay', initial, sprintf ('Frame %d', j), x, 0.85, previous);
      delays(j) = previous;
    endif
    index = 1 + j*m + (1:m)' - (1:m);
    if (external)
      taps = max (1, min (index(:))):min (numel (b), max (index(:)));
    else
      taps = 0;
    endif
    for k = taps
      if (external)
        fraction = (k - taps(1) + 0.5) / numel (taps);
        x = 0.12 + 0.7 * (j + fraction) / (count + 1);
      endif
      if (external)
        gain = double (index == k);
      else
        gain = zeros (m);
        valid = index >= 1 & index <= numel (b);
        gain(valid) = b(index(valid));
      endif
      [model, term] = B (model, 'Gain', gain, sprintf ('Frame %d tap %d', j, k), x, 0.65, previous);
      if (external)
        selector = zeros (1, numel (b));
        selector(k) = 1;
        [model, w] = B (model, 'Gain', selector, sprintf ('Weight %d:%d', j, k), x, 0.5, 2);
        [model, term] = B (model, 'Function', [], 'times', x, 0.35, [term w]);
      endif
      if (isempty (total))
        total = term;
      else
        [model, total] = B (model, 'Sum', [], sprintf ('Sum %d:%d', j, k), x, 0.2, [total term]);
      endif
    endfor
  endfor
endfunction

function sample = initial_sample (sample)
  validateattributes (sample, {'numeric'}, {'2d', 'nonempty', 'real', 'finite'}, ...
                      'ob_discrete_fir', 'x0');
  sample = full (double (sample));
endfunction
