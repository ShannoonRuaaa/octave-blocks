function model = ob_repeating_sequence (rep_seq_t = [0 2], rep_seq_y = [0 2])
% OB_REPEATING_SEQUENCE  Build a Simulink-style Repeating Sequence source.
%   model = ob_repeating_sequence ()
%   model = ob_repeating_sequence (rep_seq_t, rep_seq_y)
%
%   Generates a scalar piecewise-linear periodic waveform with period
%   P = rep_seq_t(end) from time vector REP_SEQ_T and output vector REP_SEQ_Y.
%   At exact period boundaries (t = k*P), the phase wraps to 0 and outputs
%   rep_seq_y(1), matching Simulink's Repeating Sequence block.
%
%   Built from native Time, Gain, Sum, Constant, abs/floor Function,
%   Saturation and ob_lookup_table_1d primitives for full rk4, ode45, ode15s,
%   strict C99 ob_codegen, and ob_accelerate support.
%
%   Inputs (all optional):
%     rep_seq_t  strictly increasing finite real vector starting at 0 with
%                at least 2 time points (default [0 2])
%     rep_seq_y  finite real output vector matching length(rep_seq_t)
%                (default [0 2])
%
%   Outputs:
%     model  virtual subsystem model (struct with fields blocks, edges and
%            execution) for the value of a Subsystem block: no Inports,
%            Outport 1 is the periodic waveform y.
%
%   Example:
%     % Unit-period triangle wave peaking at 1 at t = 0.5
%     tri = ob_repeating_sequence ([0 0.5 1], [0 1 0]);
%     m.blocks = struct ('type', {'Subsystem', 'Scope'}, ...
%                        'value', {tri, []}, 'name', {'Tri', 'y'}, ...
%                        'x', {0.2, 0.8}, 'y', {0.5, 0.5});
%     m.edges = [1 1 2 1];
%     result = ob_run (m, 0:0.25:2);
%     y = ob_scope_data (result, 2)   % [0; 0.5; 1; 0.5; 0; 0.5; 1; 0.5; 0]
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/repeatingsequence.html

  if (nargin > 2)
    error ('ob_repeating_sequence:Usage', ...
           'ob_repeating_sequence: supply rep_seq_t and rep_seq_y');
  endif
  if (! isnumeric (rep_seq_t) || ! isreal (rep_seq_t) || issparse (rep_seq_t) ...
      || ! isvector (rep_seq_t) || numel (rep_seq_t) < 2 || any (! isfinite (rep_seq_t)))
    error ('ob_repeating_sequence:InvalidTimeGrid', ...
           'ob_repeating_sequence: rep_seq_t must be a finite real vector with at least 2 points');
  endif
  if (! isnumeric (rep_seq_y) || ! isreal (rep_seq_y) || issparse (rep_seq_y) ...
      || ! isvector (rep_seq_y) || any (! isfinite (rep_seq_y)))
    error ('ob_repeating_sequence:InvalidOutputValues', ...
           'ob_repeating_sequence: rep_seq_y must be a finite real vector');
  endif
  t_vec = double (rep_seq_t(:)');
  y_vec = double (rep_seq_y(:)');
  if (numel (t_vec) != numel (y_vec))
    error ('ob_repeating_sequence:MismatchedVectors', ...
           'ob_repeating_sequence: rep_seq_t (%d) and rep_seq_y (%d) must have the same length', ...
           numel (t_vec), numel (y_vec));
  endif
  if (t_vec(1) != 0)
    error ('ob_repeating_sequence:InvalidTimeGrid', ...
           'ob_repeating_sequence: rep_seq_t must start at 0');
  endif
  if (any (diff (t_vec) <= 0))
    error ('ob_repeating_sequence:InvalidTimeGrid', ...
           'ob_repeating_sequence: rep_seq_t must be strictly increasing');
  endif
  period = t_vec(end);
  if (! isfinite (period) || period <= 0)
    error ('ob_repeating_sequence:InvalidTimeGrid', ...
           'ob_repeating_sequence: period rep_seq_t(end) must be positive and finite');
  endif

  % Wrap simulation time t into [0, period) with ULP tolerance at period boundaries:
  %   x = t / period
  %   tol = 8 * eps * (|x| + 1)
  %   cycle = floor(x + tol)
  %   tau = clamp(t - period * cycle, 0, period)
  model = ob_builder_block ();
  [model, t] = ob_builder_block (model, 'Time', [], 't', 0.05, 0.50);
  [model, x] = ob_builder_block (model, 'Gain', 1 / period, 'cycles', 0.16, 0.50, t);
  [model, ax] = ob_builder_block (model, 'Function', [], 'abs', 0.26, 0.78, x);
  [model, one] = ob_builder_block (model, 'Constant', 1, 'margin', 0.26, 0.92);
  [model, ax1] = ob_builder_block (model, 'Sum', [], '|x|+1', 0.36, 0.84, [ax one]);
  [model, tol] = ob_builder_block (model, 'Gain', 8 * eps, 'tol', 0.45, 0.84, ax1);
  [model, xt] = ob_builder_block (model, 'Sum', [], 'x+tol', 0.52, 0.58, [x tol]);
  [model, cycle] = ob_builder_block (model, 'Function', [], 'floor', 0.60, 0.58, xt);
  [model, neg_p] = ob_builder_block (model, 'Gain', -period, '-P*cycle', 0.68, 0.58, cycle);
  [model, raw_tau] = ob_builder_block (model, 'Sum', [], 't - P*cycle', 0.76, 0.42, [t neg_p]);
  [model, tau] = ob_builder_block (model, 'Saturation', [0 period], 'Clamp', 0.83, 0.42, raw_tau);
  lut = ob_lookup_table_1d (t_vec, y_vec, 'clip');
  [model, y] = ob_builder_block (model, 'Subsystem', lut, 'Table', 0.90, 0.42, tau);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.97, 0.42, y);
endfunction
