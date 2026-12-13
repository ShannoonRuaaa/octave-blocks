function model = ob_discrete_fir (b, Ts = 0.1, x0 = 0, offset = 0, source = 'Dialog parameters')
% OB_DISCRETE_FIR  Build a tapped delay line with fixed or time-varying weights.
%   model = ob_discrete_fir (b, Ts, x0, offset, source)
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
  B = @ob_builder_block;
  model = B ();
  [model, tap] = B (model, 'Inport', 1, 'u', 0.08, 0.8);
  if (external)
    [model, weights] = B (model, 'Inport', 2, 'Num', 0.04, 0.36);
    held = zeros (size (held));
  endif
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
  [model, out] = B (model, 'Outport', 1, 'y', 0.95, 0.2, total);
  if (Ts > 0)
    model.sample_times = zeros (numel (model.blocks), 2);
    model.sample_times(delays, :) = repmat ([Ts offset], numel (delays), 1);
    model = ob_hold_builder_output (model, out, held, [Ts offset]);
  endif
endfunction

function sample = initial_sample (sample)
  validateattributes (sample, {'numeric'}, {'2d', 'nonempty', 'real', 'finite'}, ...
                      'ob_discrete_fir', 'x0');
  sample = full (double (sample));
endfunction
