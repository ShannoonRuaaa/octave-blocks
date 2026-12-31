function model = ob_counter_limited (upper_limit = 7, sample_time = 1)
% OB_COUNTER_LIMITED  Build a Simulink-style Counter Limited source.
%   model = ob_counter_limited ()
%   model = ob_counter_limited (upper_limit)
%   model = ob_counter_limited (upper_limit, sample_time)
%
%   Counts up by 1 at each discrete sample time from 0 to UPPER_LIMIT and
%   wraps back to 0 on the following sample.  Built from native Unit Delay,
%   Constant, Sum, and Switch blocks for full C99 and ob_accelerate parity.
%
%   Inputs (optional):
%     upper_limit  nonnegative finite integer upper bound (default 7)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (no Inports, Outport 1 is counter y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Scope'}, ...
%       'value', {ob_counter_limited(2, 1), []}, ...
%       'name', {'Counter Limited', 'y'}, ...
%       'x', {0.5, 0.9}, 'y', {0.5, 0.5});
%     m.edges = [1 1 2 1];
%     result = ob_run (m, 0:5);
%     y = ob_scope_data (result, 2);  % 0, 1, 2, 0, 1, 2
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/counterlimited.html

  if (nargin > 2)
    error ('ob_counter_limited:Usage', ...
           'ob_counter_limited: supply at most two arguments (upper_limit, sample_time)');
  endif
  if (! isnumeric (upper_limit) || ! isreal (upper_limit) || issparse (upper_limit) ...
      || ! isscalar (upper_limit) || ! isfinite (upper_limit) ...
      || upper_limit < 0 || fix (upper_limit) != upper_limit)
    error ('ob_counter_limited:InvalidUpperLimit', ...
           'ob_counter_limited: upper_limit must be a nonnegative finite integer');
  endif
  if (! isnumeric (sample_time) || ! isreal (sample_time) || issparse (sample_time) ...
      || ! any (numel (sample_time) == [1 2]) || ! all (isfinite (sample_time)))
    error ('ob_counter_limited:InvalidSampleTime', ...
           'ob_counter_limited: sample_time must be a positive period Ts or [Ts offset]');
  endif
  ts = double (sample_time(:)');
  if (numel (ts) == 1), ts = [ts 0]; endif
  if (ts(1) <= 0 || ts(2) < 0 || ts(2) >= ts(1))
    error ('ob_counter_limited:InvalidSampleTime', ...
           'ob_counter_limited: require Ts > 0 and 0 <= offset < Ts');
  endif

  ul = double (upper_limit);
  model = ob_builder_block ();
  [model, ud] = ob_builder_block (model, 'Unit Delay', 0, 'State', 0.25, 0.50);
  [model, c1] = ob_builder_block (model, 'Constant', 1, 'One', 0.25, 0.80);
  [model, c0] = ob_builder_block (model, 'Constant', 0, 'Zero', 0.50, 0.82);
  [model, inc] = ob_builder_block (model, 'Sum', [], 'Inc', 0.48, 0.50, [ud c1]);
  [model, sw] = ob_builder_block (model, 'Switch', ul + 0.5, 'Wrap', 0.72, 0.50, [c0 inc inc]);
  model.edges = [model.edges; sw 1 ud 1];
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.22, ud);
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(ud, :) = ts;
endfunction
