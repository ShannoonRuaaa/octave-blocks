function model = ob_difference (x0 = 0, sample_time = 1)
% OB_DIFFERENCE  Build a Simulink-style Difference subsystem.
%   model = ob_difference ()
%   model = ob_difference (x0)
%   model = ob_difference (x0, sample_time)
%
%   Outputs the discrete backward difference y[k] = u[k] - u[k-1] with
%   initial previous input u[-1] = X0 at SAMPLE_TIME.  Built from native
%   Unit Delay, Gain, and Sum blocks for full C99 and ob_accelerate parity.
%
%   Inputs (optional):
%     x0           finite real initial previous value (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is u[k]-u[k-1]).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Subsystem', 'Scope'}, ...
%       'value', {ob_repeating_sequence_stair([1 4 9 16]), ...
%                 ob_difference(), []}, ...
%       'name', {'u', 'Difference', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:3);
%     y = ob_scope_data (result, 3);  % 1, 3, 5, 7
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/difference.html

  if (nargin > 2)
    error ('ob_difference:Usage', 'ob_difference: supply at most two arguments (x0, sample_time)');
  endif
  if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || isempty (x0) || ! all (isfinite (x0(:))))
    error ('ob_difference:InvalidInitialCondition', 'ob_difference: x0 must be a nonempty finite real array');
  endif
  ts = ob_validate_ts_ (sample_time, 'ob_difference');

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.10, 0.65);
  [model, ud] = ob_builder_block (model, 'Unit Delay', double (x0), 'Delay', 0.34, 0.30, u);
  [model, neg] = ob_builder_block (model, 'Gain', -1, 'Neg', 0.54, 0.30, ud);
  [model, diff_id] = ob_builder_block (model, 'Sum', [], 'Diff', 0.72, 0.50, [u neg]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, diff_id);
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(ud, :) = ts;
endfunction

function ts = ob_validate_ts_ (sample_time, caller)
  if (! isnumeric (sample_time) || ! isreal (sample_time) || issparse (sample_time) ...
      || ! any (numel (sample_time) == [1 2]) || ! all (isfinite (sample_time)))
    error ([caller ':InvalidSampleTime'], '%s: sample_time must be a positive period Ts or [Ts offset]', caller);
  endif
  v = double (sample_time(:)');
  if (numel (v) == 1), v = [v 0]; endif
  if (v(1) <= 0 || v(2) < 0 || v(2) >= v(1))
    error ([caller ':InvalidSampleTime'], '%s: require Ts > 0 and 0 <= offset < Ts', caller);
  endif
  ts = v;
endfunction
