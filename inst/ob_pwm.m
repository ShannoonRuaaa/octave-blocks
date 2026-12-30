function model = ob_pwm (period = 1, amplitude = 1, carrier = 'sawtooth')
% OB_PWM  Build a Simulink-style Pulse-Width Modulator (PWM) subsystem.
%   model = ob_pwm ()
%   model = ob_pwm (period)
%   model = ob_pwm (period, amplitude, carrier)
%
%   Compares the normalized duty-cycle input u in [0, 1] against a periodic
%   carrier in [0, 1] with period PERIOD ('sawtooth' or 'triangle') and
%   outputs AMPLITUDE when u > carrier and 0 otherwise.  Built from native
%   Time, Gain, Sum, Switch, and C-mapped floor/abs Functions for full
%   solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     period     positive finite real carrier period (default 1)
%     amplitude  finite real scalar high-level output (default 1)
%     carrier    'sawtooth' (default) or 'triangle'
%
%   Example:
%     % On for the first 25% of each period
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {0.25, ob_pwm(1, 5), []}, ...
%       'name', {'duty', 'Pulse-Width Modulator', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:0.1:0.9);
%     y = ob_scope_data (result, 3);  % 5, 5, 5, then 0
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is duty u, Outport 1 is PWM y).

  if (nargin > 3)
    error ('ob_pwm:Usage', 'ob_pwm: supply at most three arguments (period, amplitude, carrier)');
  endif
  if (! isnumeric (period) || ! isreal (period) || issparse (period) ...
      || ! isscalar (period) || ! isfinite (period) || period <= 0)
    error ('ob_pwm:InvalidPeriod', 'ob_pwm: period must be a positive finite real scalar');
  endif
  if (! isnumeric (amplitude) || ! isreal (amplitude) || issparse (amplitude) ...
      || ! isscalar (amplitude) || ! isfinite (amplitude))
    error ('ob_pwm:InvalidAmplitude', 'ob_pwm: amplitude must be a finite real scalar');
  endif
  if (! ischar (carrier) || ! any (strcmpi (carrier, {'sawtooth', 'triangle'})))
    error ('ob_pwm:InvalidCarrier', 'ob_pwm: carrier must be ''sawtooth'' or ''triangle''');
  endif

  T = double (period);
  amp = double (amplitude);
  eps_tol = 64 * eps;

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'duty', 0.06, 0.78);
  [model, tm] = ob_builder_block (model, 'Time', [], 't', 0.06, 0.30);
  [model, norm_t] = ob_builder_block (model, 'Gain', 1 / T, 't/T', 0.18, 0.30, tm);
  [model, eps_c] = ob_builder_block (model, 'Constant', eps_tol, 'eps', 0.18, 0.12);
  [model, shifted] = ob_builder_block (model, 'Sum', [], 't/T+eps', 0.28, 0.22, [norm_t eps_c]);
  [model, cyc] = ob_builder_block (model, 'Function', [], 'floor', 0.38, 0.22, shifted);
  [model, neg_cyc] = ob_builder_block (model, 'Gain', -1, '-cyc', 0.48, 0.22, cyc);
  [model, phase] = ob_builder_block (model, 'Sum', [], 'phase', 0.58, 0.30, [norm_t neg_cyc]);
  if (strcmpi (carrier, 'sawtooth'))
    carr = phase;
  else
    [model, p2] = ob_builder_block (model, 'Gain', 2, '2*ph', 0.64, 0.30, phase);
    [model, cm1] = ob_builder_block (model, 'Constant', -1, '-1', 0.64, 0.12);
    [model, s1] = ob_builder_block (model, 'Sum', [], '2ph-1', 0.70, 0.24, [p2 cm1]);
    [model, ab] = ob_builder_block (model, 'Function', [], 'abs', 0.76, 0.24, s1);
    [model, neg_ab] = ob_builder_block (model, 'Gain', -1, '-abs', 0.80, 0.24, ab);
    [model, c1] = ob_builder_block (model, 'Constant', 1, '1', 0.80, 0.10);
    [model, carr] = ob_builder_block (model, 'Sum', [], 'tri', 0.84, 0.24, [c1 neg_ab]);
  endif
  [model, cmp] = ob_builder_block (model, 'Subsystem', ob_relational_operator ('>'), 'u>carr', 0.78, 0.62, [u carr]);
  [model, y] = ob_builder_block (model, 'Gain', amp, 'Amp', 0.88, 0.62, cmp);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.96, 0.62, y);
endfunction
