function model = ob_unit_delay_resettable (x0 = 0, sample_time = 1)
% OB_UNIT_DELAY_RESETTABLE  Build a Simulink-style Unit Delay Resettable subsystem.
%   model = ob_unit_delay_resettable ()
%   model = ob_unit_delay_resettable (x0)
%   model = ob_unit_delay_resettable (x0, sample_time)
%
%   Delays Inport 1 (u) by one sample period SAMPLE_TIME.  When reset
%   Inport 2 (R) is nonzero, the output resets immediately to X0.  Built
%   from native Unit Delay, Constant, Switch, and comparison blocks for
%   full C99 ob_codegen and ob_accelerate parity.
%
%   Inputs (optional):
%     x0           finite real initial/reset state (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Inport 2 is R, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {ob_repeating_sequence_stair([1 2 3 4]), 0, ...
%                 ob_unit_delay_resettable(), []}, ...
%       'name', {'u', 'R', 'Unit Delay Resettable', 'y'}, ...
%       'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.3, 0.7, 0.5, 0.5});
%     m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
%     result = ob_run (m, 0:3);
%     y = ob_scope_data (result, 4);  % 0, 1, 2, 3
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/unitdelayresettable.html

  if (nargin > 2)
    error ('ob_unit_delay_resettable:Usage', ...
           'ob_unit_delay_resettable: supply at most two arguments (x0, sample_time)');
  endif
  if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || isempty (x0) || ! all (isfinite (x0(:))))
    error ('ob_unit_delay_resettable:InvalidInitialCondition', ...
           'ob_unit_delay_resettable: x0 must be a nonempty finite real array');
  endif
  ts = ob_validate_ts_ (sample_time, 'ob_unit_delay_resettable');

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.10, 0.72);
  [model, rst] = ob_builder_block (model, 'Inport', 2, 'R', 0.10, 0.30);
  [model, ud] = ob_builder_block (model, 'Unit Delay', double (x0), 'State', 0.36, 0.72, u);
  [model, nz] = ob_builder_block (model, 'Subsystem', ob_compare_to_zero ('~='), 'IsRst', 0.36, 0.30, rst);
  [model, c0] = ob_builder_block (model, 'Constant', double (x0), 'x0', 0.36, 0.50);
  [model, sw] = ob_builder_block (model, 'Switch', 0.5, 'ResetSw', 0.68, 0.50, [c0 nz ud]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, sw);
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
