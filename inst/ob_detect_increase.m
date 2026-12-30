function model = ob_detect_increase (x0 = 0, sample_time = 1)
% OB_DETECT_INCREASE  Build a Simulink-style Detect Increase subsystem.
%   model = ob_detect_increase ()
%   model = ob_detect_increase (x0)
%   model = ob_detect_increase (x0, sample_time)
%
%   Outputs 1 when u[k] > u[k-1] (initialized to X0) and 0 otherwise.
%   Built from native Unit Delay and ob_relational_operator('>') for full
%   C99 ob_codegen and ob_accelerate parity.
%
%   Inputs (optional):
%     x0           finite real initial previous value (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is 0/1 result).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Subsystem', 'Scope'}, ...
%       'value', {ob_repeating_sequence_stair([0 2 1 3]), ...
%                 ob_detect_increase(), []}, ...
%       'name', {'u', 'Detect Increase', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:3);
%     y = ob_scope_data (result, 3);  % 0, 1, 0, 1
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/detectincrease.html

  if (nargin > 2)
    error ('ob_detect_increase:Usage', 'ob_detect_increase: supply at most two arguments (x0, sample_time)');
  endif
  if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || isempty (x0) || ! all (isfinite (x0(:))))
    error ('ob_detect_increase:InvalidInitialCondition', 'ob_detect_increase: x0 must be a nonempty finite real array');
  endif
  ts = ob_validate_ts_ (sample_time, 'ob_detect_increase');

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.10, 0.65);
  [model, ud] = ob_builder_block (model, 'Unit Delay', double (x0), 'Delay', 0.35, 0.30, u);
  [model, cmp] = ob_builder_block (model, 'Subsystem', ob_relational_operator ('>'), 'Gt', 0.65, 0.50, [u ud]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, cmp);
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
