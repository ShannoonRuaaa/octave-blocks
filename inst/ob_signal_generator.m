function model = ob_signal_generator (waveform = 'sine', amplitude = 1, frequency = 1, units = 'rad/sec')
% OB_SIGNAL_GENERATOR  Build a Simulink-style Signal Generator source.
%   model = ob_signal_generator ()
%   model = ob_signal_generator (waveform)
%   model = ob_signal_generator (waveform, amplitude, frequency, units)
%
%   Generates a periodic 'sine', 'square', or 'sawtooth' waveform using
%   simulation time without requiring a lookup table.  Built from native
%   Time, Constant, Gain, Sum, sin/abs/floor Function, and Switch primitives
%   for full rk4, ode45, ode15s, strict C99 ob_codegen, and ob_accelerate
%   support.
%
%   Waveforms (with cyclic frequency f_Hz = frequency when units = 'Hertz',
%   or f_Hz = frequency / (2*pi) when units = 'rad/sec'):
%     'sine'     : amplitude * sin(2*pi * f_Hz * t)
%     'square'   : +amplitude for 0 <= frac(f_Hz * t) < 0.5,
%                  -amplitude for 0.5 <= frac(f_Hz * t) < 1
%     'sawtooth' : amplitude * (2 * frac(f_Hz * t) - 1), ramping linearly
%                  from -amplitude at phase 0 toward +amplitude before wrapping
%
%   Inputs (all optional):
%     waveform   'sine' (default), 'square', or 'sawtooth'
%     amplitude  finite real scalar or 2-D array (default 1)
%     frequency  nonnegative finite real scalar (default 1)
%     units      'rad/sec' (default) or 'Hertz'
%
%   Outputs:
%     model  virtual subsystem model (struct with fields blocks, edges and
%            execution) for the value of a Subsystem block: no Inports,
%            Outport 1 is the generated waveform y.
%
%   Example:
%     % 2 Hz square wave with amplitude 3
%     sg = ob_signal_generator ('square', 3, 2, 'Hertz');
%     m.blocks = struct ('type', {'Subsystem', 'Scope'}, ...
%                        'value', {sg, []}, 'name', {'SigGen', 'y'}, ...
%                        'x', {0.2, 0.8}, 'y', {0.5, 0.5});
%     m.edges = [1 1 2 1];
%     result = ob_run (m, 0:0.125:1);
%     y = ob_scope_data (result, 2);
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/signalgenerator.html

  if (nargin > 4)
    error ('ob_signal_generator:Usage', ...
           'ob_signal_generator: supply waveform[, amplitude, frequency, units]');
  endif
  if (! ischar (waveform) || ! any (strcmp (waveform, {'sine', 'square', 'sawtooth'})))
    error ('ob_signal_generator:InvalidWaveform', ...
           'ob_signal_generator: waveform must be ''sine'', ''square'', or ''sawtooth''');
  endif
  if (! isnumeric (amplitude) || ! isreal (amplitude) || issparse (amplitude) ...
      || isempty (amplitude) || ndims (amplitude) > 2 || any (! isfinite (amplitude(:))))
    error ('ob_signal_generator:InvalidAmplitude', ...
           'ob_signal_generator: amplitude must be a nonempty finite real array');
  endif
  if (! isnumeric (frequency) || ! isreal (frequency) || ! isscalar (frequency) ...
      || ! isfinite (frequency) || frequency < 0)
    error ('ob_signal_generator:InvalidFrequency', ...
           'ob_signal_generator: frequency must be a nonnegative finite real scalar');
  endif
  if (! ischar (units) || ! any (strcmp (units, {'rad/sec', 'Hertz'})))
    error ('ob_signal_generator:InvalidUnits', ...
           'ob_signal_generator: units must be ''rad/sec'' or ''Hertz''');
  endif

  amp = double (amplitude);
  freq = double (frequency);
  if (strcmp (units, 'Hertz'))
    f_hz = freq;
    omega = 2 * pi * freq;
  else
    omega = freq;
    f_hz = freq / (2 * pi);
  endif

  model = ob_builder_block ();
  if (strcmp (waveform, 'sine'))
    [model, t] = ob_builder_block (model, 'Time', [], 't', 0.10, 0.50);
    [model, wt] = ob_builder_block (model, 'Gain', omega, 'omega*t', 0.32, 0.50, t);
    [model, s] = ob_builder_block (model, 'Function', [], 'sin', 0.54, 0.50, wt);
    [model, y] = ob_builder_block (model, 'Gain', amp, 'Amplitude', 0.76, 0.50, s);
    model = ob_builder_block (model, 'Outport', 1, 'y', 0.94, 0.50, y);
    return;
  endif

  if (f_hz == 0)
    val = amp;
    if (strcmp (waveform, 'sawtooth')), val = -amp; endif
    [model, c] = ob_builder_block (model, 'Constant', val, 'DC', 0.45, 0.50);
    model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, c);
    return;
  endif

  % Cycle phase in [0, 1) with ULP tolerance at cycle and half-cycle edges:
  %   x = f_hz * t
  %   tol = 8 * eps * (|x| + 1)
  %   cycle = floor(x + tol)
  %   phase = clamp(x - cycle, 0, 1)
  [model, t] = ob_builder_block (model, 'Time', [], 't', 0.05, 0.50);
  [model, x] = ob_builder_block (model, 'Gain', f_hz, 'cycles', 0.15, 0.50, t);
  [model, ax] = ob_builder_block (model, 'Function', [], 'abs', 0.25, 0.80, x);
  [model, one] = ob_builder_block (model, 'Constant', 1, 'margin', 0.25, 0.94);
  [model, ax1] = ob_builder_block (model, 'Sum', [], '|x|+1', 0.35, 0.86, [ax one]);
  [model, tol] = ob_builder_block (model, 'Gain', 8 * eps, 'tol', 0.45, 0.86, ax1);
  [model, xt] = ob_builder_block (model, 'Sum', [], 'x+tol', 0.52, 0.55, [x tol]);
  [model, cycle] = ob_builder_block (model, 'Function', [], 'floor', 0.60, 0.55, xt);
  [model, neg_c] = ob_builder_block (model, 'Gain', -1, '-cycle', 0.68, 0.55, cycle);
  [model, raw_p] = ob_builder_block (model, 'Sum', [], 'phase', 0.74, 0.40, [x neg_c]);
  [model, phase] = ob_builder_block (model, 'Saturation', [0 1], 'Clamp', 0.80, 0.40, raw_p);

  if (strcmp (waveform, 'square'))
    [model, half] = ob_builder_block (model, 'Constant', -0.5, '-0.5', 0.74, 0.18);
    [model, p_half] = ob_builder_block (model, 'Sum', [], 'phase-0.5', 0.80, 0.22, [phase half]);
    [model, edge_ctrl] = ob_builder_block (model, 'Sum', [], 'edge', 0.85, 0.32, [p_half tol]);
    [model, pos_a] = ob_builder_block (model, 'Constant', amp, '+A', 0.85, 0.75);
    [model, neg_a] = ob_builder_block (model, 'Constant', -amp, '-A', 0.85, 0.10);
    [model, y] = ob_builder_block (model, 'Switch', 0, 'Square', 0.91, 0.45, [neg_a edge_ctrl pos_a]);
  else
    % sawtooth: amp * (2 * phase - 1)
    [model, two_p] = ob_builder_block (model, 'Gain', 2, '2*phase', 0.85, 0.40, phase);
    [model, m1] = ob_builder_block (model, 'Constant', -1, '-1', 0.85, 0.20);
    [model, norm_saw] = ob_builder_block (model, 'Sum', [], '2*phase-1', 0.90, 0.40, [two_p m1]);
    [model, y] = ob_builder_block (model, 'Gain', amp, 'Amplitude', 0.94, 0.40, norm_saw);
  endif
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.98, 0.45, y);
endfunction
