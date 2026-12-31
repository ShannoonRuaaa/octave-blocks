function model = ob_unit_delay_enabled (x0 = 0, sample_time = 1)
% OB_UNIT_DELAY_ENABLED  Build a Simulink-style Unit Delay Enabled subsystem.
%   model = ob_unit_delay_enabled ()
%   model = ob_unit_delay_enabled (x0)
%   model = ob_unit_delay_enabled (x0, sample_time)
%
%   Holds and delays Inport 1 (u) by one sample period SAMPLE_TIME when
%   enable Inport 2 (E) is nonzero; when E == 0 the stored state is held
%   unchanged.  Built from native Unit Delay, Switch, and comparison blocks
%   for full C99 ob_codegen and ob_accelerate parity.
%
%   Inputs (optional):
%     x0           finite real initial state (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Inport 2 is E, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {ob_repeating_sequence_stair([1 2 3 4]), 1, ...
%                 ob_unit_delay_enabled(), []}, ...
%       'name', {'u', 'E', 'Unit Delay Enabled', 'y'}, ...
%       'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.3, 0.7, 0.5, 0.5});
%     m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
%     result = ob_run (m, 0:3);
%     y = ob_scope_data (result, 4);  % 0, 1, 2, 3
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/unitdelayenabled.html

  if (nargin > 2)
    error ('ob_unit_delay_enabled:Usage', ...
           'ob_unit_delay_enabled: supply at most two arguments (x0, sample_time)');
  endif
  if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || isempty (x0) || ! all (isfinite (x0(:))))
    error ('ob_unit_delay_enabled:InvalidInitialCondition', ...
           'ob_unit_delay_enabled: x0 must be a nonempty finite real array');
  endif
  ts = ob_validate_ts_ (sample_time, 'ob_unit_delay_enabled');

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.10, 0.72);
  [model, en] = ob_builder_block (model, 'Inport', 2, 'E', 0.10, 0.30);
  [model, nz] = ob_builder_block (model, 'Subsystem', ob_compare_to_zero ('~='), 'IsEn', 0.30, 0.30, en);
  [model, ud] = ob_builder_block (model, 'Unit Delay', double (x0), 'State', 0.72, 0.50);
  [model, sw] = ob_builder_block (model, 'Switch', 0.5, 'HoldSw', 0.50, 0.50, [u nz ud]);
  model.edges = [model.edges; sw 1 ud 1];
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.92, 0.50, ud);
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
