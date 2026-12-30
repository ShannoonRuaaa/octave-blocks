function model = ob_first_order_hold (sample_time = 1, x0 = 0)
% OB_FIRST_ORDER_HOLD  Build a Simulink-style First-Order Hold subsystem.
%   model = ob_first_order_hold ()
%   model = ob_first_order_hold (sample_time)
%   model = ob_first_order_hold (sample_time, x0)
%
%   Reconstructs a continuous piecewise-linear signal by extrapolating the
%   slope between the two most recent samples taken at SAMPLE_TIME:
%       y(t) = u[k] + ((u[k] - u[k-1]) / Ts) * (t - t[k])
%   with u[-1] = X0.  Built from native Time, Rate Transition, Unit Delay,
%   Gain, Sum, and Product blocks for full C99 and ob_accelerate parity.
%
%   Inputs (optional):
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%     x0           finite real scalar initial previous sample u[-1] (default 0)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Time', 'Subsystem', 'Scope'}, ...
%       'value', {[], ob_first_order_hold(1), []}, ...
%       'name', {'t', 'First-Order Hold', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:0.5:3);
%     y = ob_scope_data (result, 3);  % follows t from t = 1
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/firstorderhold.html

  if (nargin > 2)
    error ('ob_first_order_hold:Usage', ...
           'ob_first_order_hold: supply at most two arguments (sample_time, x0)');
  endif
  if (! isnumeric (sample_time) || ! isreal (sample_time) || issparse (sample_time) ...
      || ! any (numel (sample_time) == [1 2]) || ! all (isfinite (sample_time)))
    error ('ob_first_order_hold:InvalidSampleTime', ...
           'ob_first_order_hold: sample_time must be a positive period Ts or [Ts offset]');
  endif
  ts = double (sample_time(:)');
  if (numel (ts) == 1), ts = [ts 0]; endif
  if (ts(1) <= 0 || ts(2) < 0 || ts(2) >= ts(1))
    error ('ob_first_order_hold:InvalidSampleTime', ...
           'ob_first_order_hold: require Ts > 0 and 0 <= offset < Ts');
  endif
  if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || ! isscalar (x0) || ! isfinite (x0))
    error ('ob_first_order_hold:InvalidInitialCondition', ...
           'ob_first_order_hold: x0 must be a finite real scalar');
  endif

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.06, 0.72);
  [model, tm] = ob_builder_block (model, 'Time', [], 't', 0.06, 0.25);
  [model, uk] = ob_builder_block (model, 'Rate Transition', double (x0), 'SampleU', 0.22, 0.72, u);
  [model, uprev] = ob_builder_block (model, 'Unit Delay', double (x0), 'PrevU', 0.22, 0.50, uk);
  [model, neg_uprev] = ob_builder_block (model, 'Gain', -1, '-PrevU', 0.36, 0.50, uprev);
  [model, du] = ob_builder_block (model, 'Sum', [], 'dU', 0.48, 0.62, [uk neg_uprev]);
  [model, slope] = ob_builder_block (model, 'Gain', 1 / ts(1), 'Slope', 0.60, 0.62, du);
  [model, tk] = ob_builder_block (model, 'Rate Transition', 0, 'SampleT', 0.22, 0.14, tm);
  [model, neg_tk] = ob_builder_block (model, 'Gain', -1, '-tk', 0.36, 0.14, tk);
  [model, dt] = ob_builder_block (model, 'Sum', [], 'dt', 0.50, 0.25, [tm neg_tk]);
  [model, extrap] = ob_builder_block (model, 'Product', [], 'Slope*dt', 0.70, 0.42, [slope dt]);
  [model, y] = ob_builder_block (model, 'Sum', [], 'Out', 0.82, 0.60, [uk extrap]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.94, 0.60, y);

  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(uk, :) = ts;
  model.sample_times(uprev, :) = ts;
  model.sample_times(tk, :) = ts;
endfunction
