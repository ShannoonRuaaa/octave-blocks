function model = ob_repeating_sequence_stair (out_values = [3 1 4 2 1], sample_time = 1)
% OB_REPEATING_SEQUENCE_STAIR  Build a Simulink-style Repeating Sequence Stair source.
%   model = ob_repeating_sequence_stair ()
%   model = ob_repeating_sequence_stair (out_values)
%   model = ob_repeating_sequence_stair (out_values, sample_time)
%
%   Outputs and repeats the discrete sequence OUT_VALUES, advancing one
%   element per SAMPLE_TIME period.  Built from ob_counter_limited and
%   ob_lookup_table_1d for full C99 ob_codegen and ob_accelerate parity.
%
%   Inputs (optional):
%     out_values   nonempty finite real vector (default [3 1 4 2 1])
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (no Inports, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Scope'}, ...
%       'value', {ob_repeating_sequence_stair([3 1 4], 1), []}, ...
%       'name', {'Repeating Sequence Stair', 'y'}, ...
%       'x', {0.5, 0.9}, 'y', {0.5, 0.5});
%     m.edges = [1 1 2 1];
%     result = ob_run (m, 0:5);
%     y = ob_scope_data (result, 2);  % 3, 1, 4, 3, 1, 4
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/repeatingsequencestair.html

  if (nargin > 2)
    error ('ob_repeating_sequence_stair:Usage', ...
           'ob_repeating_sequence_stair: supply at most two arguments (out_values, sample_time)');
  endif
  if (! isnumeric (out_values) || ! isreal (out_values) || issparse (out_values) ...
      || ! isvector (out_values) || isempty (out_values) || ! all (isfinite (out_values)))
    error ('ob_repeating_sequence_stair:InvalidValues', ...
           'ob_repeating_sequence_stair: out_values must be a nonempty finite real vector');
  endif
  v = double (out_values(:)');
  n = numel (v);

  model = ob_builder_block ();
  if (n == 1)
    [model, c] = ob_builder_block (model, 'Constant', v(1), 'Val', 0.35, 0.50);
    [model, rt] = ob_builder_block (model, 'Rate Transition', v(1), 'Hold', 0.62, 0.50, c);
    model = ob_builder_block (model, 'Outport', 1, 'y', 0.88, 0.50, rt);
    if (! isnumeric (sample_time) || ! isreal (sample_time) || issparse (sample_time) ...
        || ! any (numel (sample_time) == [1 2]) || ! all (isfinite (sample_time)))
      error ('ob_repeating_sequence_stair:InvalidSampleTime', ...
             'ob_repeating_sequence_stair: sample_time must be a positive period Ts or [Ts offset]');
    endif
    ts = double (sample_time(:)');
    if (numel (ts) == 1), ts = [ts 0]; endif
    if (ts(1) <= 0 || ts(2) < 0 || ts(2) >= ts(1))
      error ('ob_repeating_sequence_stair:InvalidSampleTime', ...
             'ob_repeating_sequence_stair: require Ts > 0 and 0 <= offset < Ts');
    endif
    model.sample_times = zeros (numel (model.blocks), 2);
    model.sample_times(rt, :) = ts;
  else
    [model, cnt] = ob_builder_block (model, 'Subsystem', ob_counter_limited (n - 1, sample_time), 'Counter', 0.25, 0.50);
    [model, lut] = ob_builder_block (model, 'Subsystem', ob_lookup_table_1d (0:(n - 1), v), 'Table', 0.62, 0.50, cnt);
    model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, lut);
  endif
endfunction
