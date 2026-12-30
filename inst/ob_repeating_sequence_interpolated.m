function model = ob_repeating_sequence_interpolated (out_values = [0 2 1 0], time_values = [0 1 2 3], sample_time = 0.5)
% OB_REPEATING_SEQUENCE_INTERPOLATED  Build a Simulink-style Repeating Sequence Interpolated source.
%   model = ob_repeating_sequence_interpolated ()
%   model = ob_repeating_sequence_interpolated (out_values, time_values, sample_time)
%
%   Samples a periodic piecewise-linear waveform defined by (TIME_VALUES,
%   OUT_VALUES) at discrete period SAMPLE_TIME.  Built from
%   ob_repeating_sequence and native Rate Transition for full C99 and
%   ob_accelerate parity.
%
%   Inputs (optional):
%     out_values   finite real vector of output values (default [0 2 1 0])
%     time_values  strictly increasing time grid matching out_values (default [0 1 2 3])
%     sample_time  positive discrete period Ts or [Ts offset] (default 0.5)
%
%   Outputs:
%     model  virtual subsystem model (no Inports, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Scope'}, ...
%       'value', {ob_repeating_sequence_interpolated([0 2 0], [0 1 2], 0.5), ...
%                 []}, ...
%       'name', {'Repeating Sequence Interpolated', 'y'}, ...
%       'x', {0.5, 0.9}, 'y', {0.5, 0.5});
%     m.edges = [1 1 2 1];
%     result = ob_run (m, 0:0.5:2);
%     y = ob_scope_data (result, 2);  % 0, 1, 2, 1, 0
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/repeatingsequenceinterpolated.html

  if (nargin > 3)
    error ('ob_repeating_sequence_interpolated:Usage', ...
           'ob_repeating_sequence_interpolated: supply at most three arguments (out_values, time_values, sample_time)');
  endif
  if (! isnumeric (sample_time) || ! isreal (sample_time) || issparse (sample_time) ...
      || ! any (numel (sample_time) == [1 2]) || ! all (isfinite (sample_time)))
    error ('ob_repeating_sequence_interpolated:InvalidSampleTime', ...
           'ob_repeating_sequence_interpolated: sample_time must be a positive period Ts or [Ts offset]');
  endif
  ts = double (sample_time(:)');
  if (numel (ts) == 1), ts = [ts 0]; endif
  if (ts(1) <= 0 || ts(2) < 0 || ts(2) >= ts(1))
    error ('ob_repeating_sequence_interpolated:InvalidSampleTime', ...
           'ob_repeating_sequence_interpolated: require Ts > 0 and 0 <= offset < Ts');
  endif

  rep = ob_repeating_sequence (time_values, out_values);
  model = ob_builder_block ();
  [model, src] = ob_builder_block (model, 'Subsystem', rep, 'Repeat', 0.28, 0.50);
  [model, zoh] = ob_builder_block (model, 'Rate Transition', double (out_values(1)), 'Sample', 0.62, 0.50, src);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, zoh);
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(zoh, :) = ts;
endfunction
