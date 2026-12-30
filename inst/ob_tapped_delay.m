function model = ob_tapped_delay (num_delays = 4, x0 = 0, sample_time = 1, delay_order = 'oldest')
% OB_TAPPED_DELAY  Build a Simulink-style Tapped Delay subsystem.
%   model = ob_tapped_delay ()
%   model = ob_tapped_delay (num_delays)
%   model = ob_tapped_delay (num_delays, x0, sample_time, delay_order)
%
%   Delays a scalar signal by 1, 2, ..., NUM_DELAYS discrete periods and
%   outputs all taps as a NUM_DELAYS-by-1 column vector ordered either
%   'oldest' ([u[k-N]; ...; u[k-1]], Simulink's default) or 'newest'
%   ([u[k-1]; ...; u[k-N]]).  Built from native Unit Delay blocks and
%   ob_mux for full C99 ob_codegen and ob_accelerate parity.
%
%   Inputs (optional):
%     num_delays   positive integer number of taps N (default 4)
%     x0           finite real scalar initial condition (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%     delay_order  'oldest' (default) or 'newest'
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is scalar u, Outport 1 is N-by-1 y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Subsystem', 'Scope'}, ...
%       'value', {ob_repeating_sequence_stair([1 2 3 4]), ...
%                 ob_tapped_delay(2, 0, 1), []}, ...
%       'name', {'u', 'Tapped Delay', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:3);
%     y = ob_scope_data (result, 3);  % last row: 2 and 3
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/tappeddelay.html

  if (nargin > 4)
    error ('ob_tapped_delay:Usage', ...
           'ob_tapped_delay: supply at most four arguments (num_delays, x0, sample_time, delay_order)');
  endif
  if (! isnumeric (num_delays) || ! isreal (num_delays) || issparse (num_delays) ...
      || ! isscalar (num_delays) || ! isfinite (num_delays) || num_delays < 1 || fix (num_delays) != num_delays)
    error ('ob_tapped_delay:InvalidNumDelays', 'ob_tapped_delay: num_delays must be a positive integer');
  endif
  if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || ! isscalar (x0) || ! isfinite (x0))
    error ('ob_tapped_delay:InvalidInitialCondition', 'ob_tapped_delay: x0 must be a finite real scalar');
  endif
  if (! ischar (delay_order) || ! any (strcmpi (delay_order, {'oldest', 'newest'})))
    error ('ob_tapped_delay:InvalidDelayOrder', 'ob_tapped_delay: delay_order must be ''oldest'' or ''newest''');
  endif
  if (! isnumeric (sample_time) || ! isreal (sample_time) || issparse (sample_time) ...
      || ! any (numel (sample_time) == [1 2]) || ! all (isfinite (sample_time)))
    error ('ob_tapped_delay:InvalidSampleTime', ...
           'ob_tapped_delay: sample_time must be a positive period Ts or [Ts offset]');
  endif
  ts = double (sample_time(:)');
  if (numel (ts) == 1), ts = [ts 0]; endif
  if (ts(1) <= 0 || ts(2) < 0 || ts(2) >= ts(1))
    error ('ob_tapped_delay:InvalidSampleTime', ...
           'ob_tapped_delay: require Ts > 0 and 0 <= offset < Ts');
  endif

  n = double (num_delays);
  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.08, 0.50);
  taps = zeros (1, n);
  prev = u;
  for k = 1:n
    xp = 0.20 + 0.45 * (k - 1) / max (1, n - 1);
    [model, taps(k)] = ob_builder_block (model, 'Unit Delay', double (x0), sprintf ('D%d', k), xp, 0.50, prev);
    prev = taps(k);
  endfor
  if (strcmpi (delay_order, 'oldest'))
    ordered = fliplr (taps);
  else
    ordered = taps;
  endif
  if (n == 1)
    out_id = ordered(1);
  else
    [model, out_id] = ob_builder_block (model, 'Subsystem', ob_mux (ones (1, n)), 'Mux', 0.78, 0.50, ordered);
  endif
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.92, 0.50, out_id);
  model.sample_times = zeros (numel (model.blocks), 2);
  for k = 1:n
    model.sample_times(taps(k), :) = ts;
  endfor
endfunction
