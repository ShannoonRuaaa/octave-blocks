function model = ob_hit_crossing (offset = 0, direction = 'rising', Ts = 0, sample_offset = 0)
% OB_HIT_CROSSING  Build a Simulink-style Hit Crossing detector subsystem.
%   model = ob_hit_crossing ()
%   model = ob_hit_crossing (offset, direction)
%   model = ob_hit_crossing (offset, direction, Ts, sample_offset)
%
%   Detects when a scalar input signal crosses OFFSET in the configured
%   DIRECTION ('rising', 'falling', or 'either') and emits a unit pulse (1)
%   at the crossing step and 0 otherwise.  A signal resting at OFFSET does
%   not fire spurious pulses.
%
%   Built from native Switch, Unit Delay, Gain, Constant, Sum, and Product
%   primitives, so it registers a native Switch zero crossing at u = OFFSET
%   and supports rk4, ode45, ode15s, strict C99 ob_codegen, and ob_accelerate.
%
%   Inputs (all optional):
%     offset         finite real scalar crossing threshold (default 0)
%     direction      'rising' (default), 'falling', or 'either'
%     Ts             sample time: 0 inherits the rate (default), Ts > 0 sets
%                    an explicit discrete clock
%     sample_offset  sample-time offset, 0 <= sample_offset < Ts (default 0)
%
%   Outputs:
%     model  virtual subsystem model (struct with fields blocks, edges,
%            execution and, when Ts > 0, sample_times) for the value of a
%            Subsystem block: Inport 1 is u, Outport 1 is the pulse y in {0, 1}.
%
%   Example:
%     % Detect rising crossing of a ramp through 0.5
%     hc = ob_hit_crossing (0.5, 'rising');
%     m.blocks = struct ('type', {'Time', 'Subsystem', 'Scope'}, ...
%                        'value', {[], hc, []}, 'name', {'t', 'Hit', 'y'}, ...
%                        'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:0.1:1);
%     y = ob_scope_data (result, 3);   % 1 at t = 0.5, 0 elsewhere
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/hitcrossing.html

  if (nargin > 4)
    error ('ob_hit_crossing:Usage', ...
           'ob_hit_crossing: supply offset[, direction, Ts, sample_offset]');
  endif
  if (! isnumeric (offset) || ! isreal (offset) || ! isscalar (offset) || ! isfinite (offset))
    error ('ob_hit_crossing:InvalidOffset', ...
           'ob_hit_crossing: offset must be a finite real scalar');
  endif
  if (! ischar (direction) || ! any (strcmp (direction, {'rising', 'falling', 'either'})))
    error ('ob_hit_crossing:InvalidDirection', ...
           'ob_hit_crossing: direction must be ''rising'', ''falling'', or ''either''');
  endif
  if (! isnumeric (Ts) || ! isreal (Ts) || ! isscalar (Ts) || ! isfinite (Ts) || Ts < 0)
    error ('ob_hit_crossing:InvalidSampleTime', ...
           'ob_hit_crossing: Ts must be a nonnegative finite real scalar');
  endif
  if (! isnumeric (sample_offset) || ! isreal (sample_offset) || ! isscalar (sample_offset) ...
      || ! isfinite (sample_offset) || (Ts == 0 && sample_offset != 0) ...
      || (Ts > 0 && (sample_offset < 0 || sample_offset >= Ts)))
    error ('ob_hit_crossing:InvalidSampleTime', ...
           'ob_hit_crossing: invalid sample_offset for Ts');
  endif
  c = double (offset);
  Ts = double (Ts);
  soff = double (sample_offset);

  % Classify u relative to threshold c into exact sign s in {-1, 0, +1}:
  %   ge = (u >= c) ? 1 : 0       (Switch at c, triggers ZC on rising/falling)
  %   le = (-u >= -c) ? 1 : 0     (Switch at -c)
  %   s  = ge - le                (+1 if u > c, 0 if u == c, -1 if u < c)
  % Previous sample sign s_prev = UnitDelay(s, initial = 0):
  %   rising  = (s_prev < 0) && (s >= 0)  <=> (-s_prev >= 0.5) * (s >= -0.5)
  %   falling = (s_prev > 0) && (s <= 0)  <=> (s_prev >= 0.5) * (-s >= -0.5)
  %   either  = rising + falling
  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.05, 0.50);
  [model, one] = ob_builder_block (model, 'Constant', 1, 'One', 0.14, 0.88);
  [model, zero] = ob_builder_block (model, 'Constant', 0, 'Zero', 0.14, 0.12);
  [model, neg_u] = ob_builder_block (model, 'Gain', -1, '-u', 0.14, 0.35, u);
  [model, ge] = ob_builder_block (model, 'Switch', c, 'u>=c', 0.26, 0.65, [one u zero]);
  [model, le] = ob_builder_block (model, 'Switch', -c, 'u<=c', 0.26, 0.35, [one neg_u zero]);
  [model, neg_le] = ob_builder_block (model, 'Gain', -1, '-le', 0.36, 0.35, le);
  [model, s] = ob_builder_block (model, 'Sum', [], 'sign', 0.45, 0.50, [ge neg_le]);
  [model, s_prev] = ob_builder_block (model, 'Unit Delay', 0, 'PrevSign', 0.56, 0.50, s);

  want_rise = any (strcmp (direction, {'rising', 'either'}));
  want_fall = any (strcmp (direction, {'falling', 'either'}));

  if (want_rise)
    [model, neg_sp] = ob_builder_block (model, 'Gain', -1, '-s_prev', 0.65, 0.72, s_prev);
    [model, was_neg] = ob_builder_block (model, 'Switch', 0.5, 'was_neg', 0.75, 0.78, [one neg_sp zero]);
    [model, now_ge0] = ob_builder_block (model, 'Switch', -0.5, 'now_ge0', 0.75, 0.62, [one s zero]);
    [model, rise_pulse] = ob_builder_block (model, 'Product', [], 'Rising', 0.85, 0.70, [was_neg now_ge0]);
  endif
  if (want_fall)
    [model, neg_s] = ob_builder_block (model, 'Gain', -1, '-s', 0.65, 0.28, s);
    [model, was_pos] = ob_builder_block (model, 'Switch', 0.5, 'was_pos', 0.75, 0.38, [one s_prev zero]);
    [model, now_le0] = ob_builder_block (model, 'Switch', -0.5, 'now_le0', 0.75, 0.22, [one neg_s zero]);
    [model, fall_pulse] = ob_builder_block (model, 'Product', [], 'Falling', 0.85, 0.30, [was_pos now_le0]);
  endif

  if (want_rise && want_fall)
    [model, out_sig] = ob_builder_block (model, 'Sum', [], 'Either', 0.91, 0.50, [rise_pulse fall_pulse]);
  elseif (want_rise)
    out_sig = rise_pulse;
  else
    out_sig = fall_pulse;
  endif
  [model, out_id] = ob_builder_block (model, 'Outport', 1, 'y', 0.97, 0.50, out_sig);

  if (Ts > 0)
    rates = zeros (numel (model.blocks), 2);
    rates(s_prev, :) = [Ts, soff];
    model.sample_times = rates;
    model = ob_hold_builder_output (model, out_id, 0, [Ts soff]);
  endif
endfunction
