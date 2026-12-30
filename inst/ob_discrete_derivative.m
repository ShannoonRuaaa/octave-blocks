function model = ob_discrete_derivative (gain_val = 1, x0 = 0, sample_time = 1)
% OB_DISCRETE_DERIVATIVE  Build a Simulink-style Discrete Derivative subsystem.
%   model = ob_discrete_derivative ()
%   model = ob_discrete_derivative (gain_val)
%   model = ob_discrete_derivative (gain_val, x0, sample_time)
%
%   Approximates the time derivative of a discrete signal via backward
%   difference: y[k] = (GAIN_VAL / Ts) * (u[k] - u[k-1]) with u[-1] = X0.
%   Built from ob_difference and native Gain for full C99 and ob_accelerate parity.
%
%   Inputs (optional):
%     gain_val     finite real scalar gain K (default 1)
%     x0           finite real initial previous value (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Time', 'Subsystem', 'Scope'}, ...
%       'value', {[], ob_discrete_derivative(1, 0, 0.5), []}, ...
%       'name', {'t', 'Discrete Derivative', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:0.5:2);
%     y = ob_scope_data (result, 3);  % 0, then the slope 1
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/discretederivative.html

  if (nargin > 3)
    error ('ob_discrete_derivative:Usage', ...
           'ob_discrete_derivative: supply at most three arguments (gain_val, x0, sample_time)');
  endif
  if (! isnumeric (gain_val) || ! isreal (gain_val) || issparse (gain_val) ...
      || ! isscalar (gain_val) || ! isfinite (gain_val))
    error ('ob_discrete_derivative:InvalidGain', 'ob_discrete_derivative: gain_val must be a finite real scalar');
  endif
  if (! isnumeric (sample_time) || ! isreal (sample_time) || issparse (sample_time) ...
      || ! any (numel (sample_time) == [1 2]) || ! all (isfinite (sample_time)))
    error ('ob_discrete_derivative:InvalidSampleTime', ...
           'ob_discrete_derivative: sample_time must be a positive period Ts or [Ts offset]');
  endif
  ts = double (sample_time(:)');
  if (numel (ts) == 1), ts = [ts 0]; endif
  if (ts(1) <= 0 || ts(2) < 0 || ts(2) >= ts(1))
    error ('ob_discrete_derivative:InvalidSampleTime', ...
           'ob_discrete_derivative: require Ts > 0 and 0 <= offset < Ts');
  endif

  d = ob_difference (x0, ts);
  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.12, 0.50);
  [model, df] = ob_builder_block (model, 'Subsystem', d, 'Diff', 0.42, 0.50, u);
  [model, g] = ob_builder_block (model, 'Gain', double (gain_val) / ts(1), 'K/Ts', 0.68, 0.50, df);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, g);
endfunction
