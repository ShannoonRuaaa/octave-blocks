function model = ob_quantizer (interval = 0.5, Ts = 0, offset = 0)
% OB_QUANTIZER  Build a Simulink-style Quantizer subsystem.
%   model = ob_quantizer (interval, Ts, offset)
%
%   MODEL = OB_QUANTIZER([INTERVAL[, Ts[, OFFSET]]]) rounds its input to the
%   nearest multiple of INTERVAL > 0, halves away from zero:
%       y = INTERVAL .* round(u ./ INTERVAL)
%   computed in that order (a true division, not u * (1/INTERVAL)), so
%   half-way quotients round exactly as in Simulink, e.g. u = 0.15 with
%   INTERVAL = 0.1 gives 0.1.  INTERVAL may be a scalar or an array that
%   broadcasts element-wise against u.  The defaults are Simulink's:
%   QuantizationInterval = 0.5 and SampleTime = -1 (inherited).  Set Ts = 0
%   (or -1) to inherit the rate, or Ts > 0 with 0 <= OFFSET < Ts to sample
%   and hold the output; the held output starts at zeros(size(INTERVAL)),
%   so with Ts > 0 the input must have INTERVAL's shape (scalar for a
%   scalar INTERVAL).  For a vector input with Ts > 0 pass the interval
%   expanded to the input's shape, e.g. repmat(0.5, 1, n); otherwise the
%   engine's Rate Transition hold stops the run with "ob_run: discrete
%   input at block N 'NAME' (Rate Transition) must be finite, real, and
%   match its state shape",
%   where Simulink would accept the scalar.
%
%   Built from a Constant, C-mapped rdivide and round Functions and a Gain
%   for full Octave, strict C99 ob_codegen and ob_accelerate parity.  Like
%   Simulink's Quantizer it registers no zero-crossing guards.
%
%   Inputs (all optional):
%     interval  quantization interval, a positive finite scalar or array
%               (default 0.5)
%     Ts        sample time: 0 or -1 inherits the rate, Ts > 0 samples and
%               holds the output (default 0)
%     offset    sample-time offset, 0 <= offset < Ts; must be 0 when the
%               rate is inherited (default 0)
%
%   Outputs:
%     model  virtual subsystem model (fields blocks, edges, execution and,
%            for Ts > 0, sample_times) for the value of a Subsystem block:
%            Inport 1 is the input u, Outport 1 the output y.
%
%   Example:
%     % A sine rounded to multiples of 0.25
%     m.blocks = struct ( ...
%       'type', {'Time', 'Function', 'Subsystem', 'Scope'}, ...
%       'value', {[], [], ob_quantizer(0.25), []}, ...
%       'name', {'t', 'sin', 'Quantizer', 'y'}, ...
%       'x', {0.1, 0.3, 0.6, 0.9}, 'y', {0.5, 0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1];
%     result = ob_run (m, 0:0.05:10);
%     y = ob_scope_data (result, 4);
%     % The same, sampled and held every 0.5 s
%     m.blocks(3).value = ob_quantizer (0.25, 0.5);
%     result = ob_run (m, 0:0.05:10);
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/quantizer.html

  validateattributes (interval, {'numeric'}, {'nonempty', '2d', 'real', 'finite', 'positive'}, ...
                      'ob_quantizer', 'interval');
  [Ts, offset] = ob_builder_rate ('ob_quantizer', Ts, offset);
  q = full (double (interval));

  B = @ob_builder_block;
  model = B ();
  [model, u] = B (model, 'Inport', 1, 'u', 0.08, 0.50);
  [model, qc] = B (model, 'Constant', q, 'Interval', 0.08, 0.20);
  [model, ratio] = B (model, 'Function', [], 'rdivide', 0.30, 0.50, [u qc]);
  [model, steps] = B (model, 'Function', [], 'round', 0.50, 0.50, ratio);
  if (isscalar (q))
    [model, y] = B (model, 'Gain', q, 'Scale', 0.70, 0.50, steps);
  else
    [model, y] = B (model, 'Function', [], 'times', 0.70, 0.50, [qc steps]);
  endif
  [model, out] = B (model, 'Outport', 1, 'y', 0.90, 0.50, y);
  if (Ts > 0)
    model = ob_hold_builder_output (model, out, zeros (size (q)), [Ts offset]);
  endif
endfunction
