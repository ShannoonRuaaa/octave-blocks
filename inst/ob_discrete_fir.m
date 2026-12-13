function model = ob_discrete_fir (b, Ts = 0.1, x0 = 0, offset = 0)
% OB_DISCRETE_FIR  Build a tapped delay line with fixed real coefficients.
%   model = ob_discrete_fir (b, Ts, x0, offset)
%
%   At each hit, b(1) weights the current input and b(k+1) weights the
%   input k samples ago.  Each missing sample is x0, a finite scalar or
%   matrix matching the input shape.  The same taps filter each element.
%   For positive Ts the output holds between hits and starts at sum(b)*x0
%   before the first hit.  For Ts = 0 or -1 the delays inherit the model
%   step and the current tap has direct feedthrough.
%
%   Example:
%     difference = ob_discrete_fir ([1 -1], 0.05);
%     m.blocks = struct ('type', {'Time', 'Subsystem', 'Scope'}, ...
%                        'value', {[], difference, []}, 'name', {'t', 'FIR', 'y'}, ...
%                        'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     y = ob_scope_data (ob_run (m, 0:0.05:1), 3);

  validateattributes (b, {'numeric'}, {'vector', 'nonempty', 'real', 'finite'}, ...
                      'ob_discrete_fir', 'b');
  validateattributes (x0, {'numeric'}, {'2d', 'nonempty', 'real', 'finite'}, ...
                      'ob_discrete_fir', 'x0');
  [Ts, offset] = ob_builder_rate ('ob_discrete_fir', Ts, offset);
  b = full (double (b(:)));
  x0 = full (double (x0));
  B = @ob_builder_block;
  model = B ();
  [model, tap] = B (model, 'Inport', 1, 'u', 0.08, 0.8);
  delays = zeros (1, numel (b) - 1);
  for k = 1:numel (b)
    x = 0.08 + 0.68 * (k - 1) / max (1, numel (b) - 1);
    if (k > 1)
      [model, tap] = B (model, 'Unit Delay', x0, sprintf ('Delay %d', k-1), x, 0.8, tap);
      delays(k-1) = tap;
    endif
    [model, term] = B (model, 'Gain', b(k), sprintf ('Tap %d', k), x, 0.5, tap);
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
    model = ob_hold_builder_output (model, out, sum (b) * x0, [Ts offset]);
  endif
endfunction
