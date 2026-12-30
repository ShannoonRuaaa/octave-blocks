function model = ob_random_number (mean_val = 0, variance = 1, seed = 0, sample_time = 0.1)
% OB_RANDOM_NUMBER  Build a Simulink-style Gaussian Random Number source.
%   model = ob_random_number ()
%   model = ob_random_number (mean_val, variance)
%   model = ob_random_number (mean_val, variance, seed, sample_time)
%
%   Generates reproducible pseudo-random Gaussian samples with mean MEAN_VAL
%   and variance VARIANCE at discrete period SAMPLE_TIME via the Box-Muller
%   transform driven by two independent exact Park-Miller uniform streams.
%   Built purely from native blocks and C-mapped log/sqrt/cos Functions for
%   bit-identical Octave and C99 ob_accelerate parity.
%
%   Inputs (optional):
%     mean_val     finite real scalar mean (default 0)
%     variance     nonnegative finite real scalar variance (default 1)
%     seed         finite real scalar seed (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 0.1)
%
%   Outputs:
%     model  virtual subsystem model (no Inports, Outport 1 is y).
%
%   Example:
%     % Mean 5 and variance 4; seed 1 repeats the same samples
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Scope'}, ...
%       'value', {ob_random_number(5, 4, 1, 0.1), []}, ...
%       'name', {'Random Number', 'y'}, ...
%       'x', {0.5, 0.9}, 'y', {0.5, 0.5});
%     m.edges = [1 1 2 1];
%     result = ob_run (m, 0:0.1:100);
%     y = ob_scope_data (result, 2);
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/randomnumber.html

  if (nargin > 4)
    error ('ob_random_number:Usage', ...
           'ob_random_number: supply at most four arguments (mean_val, variance, seed, sample_time)');
  endif
  if (! isnumeric (mean_val) || ! isreal (mean_val) || issparse (mean_val) ...
      || ! isscalar (mean_val) || ! isfinite (mean_val))
    error ('ob_random_number:InvalidMean', 'ob_random_number: mean_val must be a finite real scalar');
  endif
  if (! isnumeric (variance) || ! isreal (variance) || issparse (variance) ...
      || ! isscalar (variance) || ! isfinite (variance) || variance < 0)
    error ('ob_random_number:InvalidVariance', 'ob_random_number: variance must be a nonnegative finite real scalar');
  endif
  if (! isnumeric (seed) || ! isreal (seed) || issparse (seed) || ! isscalar (seed) || ! isfinite (seed))
    error ('ob_random_number:InvalidSeed', 'ob_random_number: seed must be a finite real scalar');
  endif

  u1_sub = ob_uniform_random_number (0, 1, double (seed), sample_time);
  u2_sub = ob_uniform_random_number (0, 1, double (seed) + 7919, sample_time);
  sigma = sqrt (double (variance));

  model = ob_builder_block ();
  [model, u1] = ob_builder_block (model, 'Subsystem', u1_sub, 'U1', 0.10, 0.72);
  [model, u2] = ob_builder_block (model, 'Subsystem', u2_sub, 'U2', 0.10, 0.28);
  [model, lg] = ob_builder_block (model, 'Function', [], 'log', 0.26, 0.72, u1);
  [model, m2] = ob_builder_block (model, 'Gain', -2, '-2*log', 0.40, 0.72, lg);
  [model, rad] = ob_builder_block (model, 'Function', [], 'ob_simulink_sqrt', 0.54, 0.72, m2);
  [model, ang] = ob_builder_block (model, 'Gain', 2 * pi, '2pi*U2', 0.30, 0.28, u2);
  [model, cs] = ob_builder_block (model, 'Function', [], 'cos', 0.50, 0.28, ang);
  [model, z] = ob_builder_block (model, 'Product', [], 'Z', 0.66, 0.50, [rad cs]);
  [model, sc] = ob_builder_block (model, 'Gain', sigma, 'Sigma', 0.78, 0.50, z);
  [model, mu] = ob_builder_block (model, 'Constant', double (mean_val), 'Mean', 0.78, 0.22);
  [model, y] = ob_builder_block (model, 'Sum', [], 'Out', 0.88, 0.50, [sc mu]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.96, 0.50, y);
endfunction
