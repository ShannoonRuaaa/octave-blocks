function model = ob_backlash (width = 1, initial_output = 0, Ts = 0, offset = 0)
% OB_BACKLASH  Build a Simulink-style Backlash (mechanical play) subsystem.
%   model = ob_backlash (width, initial_output, Ts, offset)
%
%   MODEL = OB_BACKLASH([WIDTH[, INITIAL_OUTPUT[, Ts[, OFFSET]]]]) models
%   play of total width WIDTH >= 0 centred on the output:
%       y = y_prev + deadzone_[-WIDTH/2, WIDTH/2](u - y_prev)
%   The output holds while u stays within WIDTH/2 of it, follows u - WIDTH/2
%   once u pushes past the upper edge and u + WIDTH/2 past the lower edge.
%   The defaults are Simulink's: BacklashWidth = 1, InitialOutput = 0 and
%   SampleTime = -1 (inherited).  Set Ts = 0 (or -1) to inherit the rate,
%   or Ts > 0 with 0 <= OFFSET < Ts for a discrete block whose output is
%   held between sample hits. Before a positive offset the held output is
%   zero. INITIAL_OUTPUT sets the internal play state for the first hit.
%
%   WIDTH may be a scalar or a vector of channel widths. A scalar
%   INITIAL_OUTPUT expands to match a vector WIDTH. When both are
%   nonscalar they must have identical shapes. For a vector or matrix
%   signal with scalar WIDTH, supply an INITIAL_OUTPUT of the signal shape
%   so the Unit Delay has the correct size before the first sample.
%   A nonscalar WIDTH or INITIAL_OUTPUT also fixes the signal's
%   orientation: the input must be a scalar or have exactly that shape.
%   Use a column such as [0; 0.5; 1] for a column signal (an ob_mux
%   output). A row WIDTH with a column input broadcasts to a matrix and
%   stops the run at the internal Unit Delay.
%
%   With an inherited rate the play state advances once per ob_run output
%   (or integration) step, like Simulink under a fixed-step solver at that
%   step.  A coarse output grid can therefore miss input reversals that a
%   variable-step Simulink run resolves: give ob_run a grid fine enough for
%   the input.  The inherited-rate block uses a static or dynamic Dead Zone, whose
%   zero-crossing guards mark the band edges (Simulink's ZeroCross = on).
%   With Ts > 0 the band is computed from abs, max, sign and times Functions
%   instead, so the discrete block registers no zero-crossing guards, as in
%   Simulink.  Built from native primitives (Unit Delay, Dead Zone or
%   Functions, Sum) for full Octave, strict C99 ob_codegen and
%   ob_accelerate parity.
%
%   Inputs (all optional):
%     width           total play width, a nonnegative scalar or vector (default 1)
%     initial_output  starting play state y_prev; with a scalar WIDTH its
%                     shape fixes the signal shape (default 0)
%     Ts              sample time: 0 or -1 inherits the rate, Ts > 0
%                     samples and holds the output (default 0)
%     offset          sample-time offset, 0 <= offset < Ts; must be 0 when
%                     the rate is inherited (default 0)
%
%   Outputs:
%     model  virtual subsystem model (fields blocks, edges, execution and,
%            for Ts > 0, sample_times) for the value of a Subsystem block:
%            Inport 1 is the input u, Outport 1 the output y.
%
%   Example:
%     % A sine driving play of width 0.5
%     m.blocks = struct ( ...
%       'type', {'Time', 'Function', 'Subsystem', 'Scope'}, ...
%       'value', {[], [], ob_backlash(0.5), []}, ...
%       'name', {'t', 'sin', 'Backlash', 'y'}, ...
%       'x', {0.1, 0.3, 0.6, 0.9}, 'y', {0.5, 0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1];
%     result = ob_run (m, 0:0.01:10);
%     y = ob_scope_data (result, 4);
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/backlash.html

  validateattributes (width, {'numeric'}, {'nonempty', 'vector', 'real', 'finite', 'nonnegative'}, 'ob_backlash', 'width');
  validateattributes (initial_output, {'numeric'}, {'nonempty', '2d', 'real', 'finite'}, ...
                      'ob_backlash', 'initial_output');
  [Ts, offset] = ob_builder_rate ('ob_backlash', Ts, offset);
  half = full (double (width)) / 2;
  y0 = full (double (initial_output));
  if (! isscalar (half))
    if (isscalar (y0))
      y0 = repmat (y0, size (half));
    elseif (! isequal (size (half), size (y0)))
      error ('ob_backlash: vector width and nonscalar initial_output must have the same shape');
    endif
  endif

  B = @ob_builder_block;
  model = B ();
  [model, u] = B (model, 'Inport', 1, 'u', 0.08, 0.60);
  [model, prev] = B (model, 'Unit Delay', y0, 'y_prev', 0.55, 0.20);
  [model, neg] = B (model, 'Gain', -1, '-y_prev', 0.25, 0.20, prev);
  [model, gap] = B (model, 'Sum', [], 'u - y_prev', 0.38, 0.60, [u neg]);
  if (Ts > 0)
    % A sampled band has no zero-crossing guards. The binary max avoids
    % overflowing a large positive excess by doubling it before halving.
    [model, mag] = B (model, 'Function', [], 'abs', 0.44, 0.75, gap);
    [model, ch] = B (model, 'Constant', -half, '-width/2', 0.44, 0.90);
    [model, excess] = B (model, 'Sum', [], '|g| - width/2', 0.50, 0.80, [mag ch]);
    [model, c0] = B (model, 'Constant', 0, '0', 0.55, 0.45);
    [model, pos] = B (model, 'Function', [], 'max', 0.60, 0.80, [excess c0]);
    [model, sgn] = B (model, 'Function', [], 'sign', 0.50, 0.35, gap);
    [model, signed] = B (model, 'Function', [], 'times', 0.66, 0.60, [sgn pos]);
    [model, play] = B (model, 'Sum', [], 'Deadband', 0.70, 0.55, [signed c0]);
  elseif (! isscalar (half))
    % Reuse the dynamic block's elementwise switches for both band edges.
    [model, upper] = B (model, 'Constant', half, 'width/2', 0.44, 0.85);
    [model, lower] = B (model, 'Constant', -half, '-width/2', 0.44, 0.35);
    [model, play] = B (model, 'Subsystem', ob_dead_zone_dynamic (), 'Deadband', ...
                       0.59, 0.60, [upper gap lower]);
  else
    [model, play] = B (model, 'Dead Zone', [-half, half], 'Deadband', 0.55, 0.60, gap);
  endif
  [model, y] = B (model, 'Sum', [], 'y', 0.74, 0.60, [play prev]);
  model.edges(end+1, :) = [y 1 prev 1];
  [model, out] = B (model, 'Outport', 1, 'out', 0.92, 0.60, y);
  if (Ts > 0)
    rates = zeros (numel (model.blocks), 2);
    rates(prev, :) = [Ts, offset];
    model.sample_times = rates;
    model = ob_hold_builder_output (model, out, zeros (size (y0)), [Ts offset]);
  endif
endfunction
