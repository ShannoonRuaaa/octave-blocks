function model = ob_uniform_random_number (min_val = -1, max_val = 1, seed = 0, sample_time = 0.1)
% OB_UNIFORM_RANDOM_NUMBER  Build a Simulink-style Uniform Random Number source.
%   model = ob_uniform_random_number ()
%   model = ob_uniform_random_number (min_val, max_val)
%   model = ob_uniform_random_number (min_val, max_val, seed, sample_time)
%
%   Generates reproducible pseudo-random samples uniformly distributed on
%   (MIN_VAL, MAX_VAL) at discrete period SAMPLE_TIME using an exact double-
%   precision Park-Miller Lehmer generator (m = 2147483647, a = 16807).
%   Built purely from native Unit Delay, Gain, Sum, Constant, and C-mapped
%   floor Function blocks for bit-identical Octave and C99 ob_accelerate parity.
%
%   Inputs (optional):
%     min_val      finite real scalar minimum (default -1)
%     max_val      finite real scalar maximum > min_val (default 1)
%     seed         finite real scalar seed (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 0.1)
%
%   Outputs:
%     model  virtual subsystem model (no Inports, Outport 1 is y).
%
%   Example:
%     % Seed 1 gives the same samples in every run
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Scope'}, ...
%       'value', {ob_uniform_random_number(0, 10, 1, 0.1), []}, ...
%       'name', {'Uniform Random Number', 'y'}, ...
%       'x', {0.5, 0.9}, 'y', {0.5, 0.5});
%     m.edges = [1 1 2 1];
%     result = ob_run (m, 0:0.1:10);
%     y = ob_scope_data (result, 2);  % between 0 and 10
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/uniformrandomnumber.html

  if (nargin > 4)
    error ('ob_uniform_random_number:Usage', ...
           'ob_uniform_random_number: supply at most four arguments (min_val, max_val, seed, sample_time)');
  endif
  if (! isnumeric (min_val) || ! isreal (min_val) || issparse (min_val) || ! isscalar (min_val) || ! isfinite (min_val) ...
      || ! isnumeric (max_val) || ! isreal (max_val) || issparse (max_val) || ! isscalar (max_val) || ! isfinite (max_val) ...
      || min_val >= max_val)
    error ('ob_uniform_random_number:InvalidBounds', ...
           'ob_uniform_random_number: min_val and max_val must be finite real scalars with min_val < max_val');
  endif
  if (! isnumeric (seed) || ! isreal (seed) || issparse (seed) || ! isscalar (seed) || ! isfinite (seed))
    error ('ob_uniform_random_number:InvalidSeed', 'ob_uniform_random_number: seed must be a finite real scalar');
  endif
  if (! isnumeric (sample_time) || ! isreal (sample_time) || issparse (sample_time) ...
      || ! any (numel (sample_time) == [1 2]) || ! all (isfinite (sample_time)))
    error ('ob_uniform_random_number:InvalidSampleTime', ...
           'ob_uniform_random_number: sample_time must be a positive period Ts or [Ts offset]');
  endif
  ts = double (sample_time(:)');
  if (numel (ts) == 1), ts = [ts 0]; endif
  if (ts(1) <= 0 || ts(2) < 0 || ts(2) >= ts(1))
    error ('ob_uniform_random_number:InvalidSampleTime', ...
           'ob_uniform_random_number: require Ts > 0 and 0 <= offset < Ts');
  endif

  m = 2147483647;
  a = 16807;
  s0 = mod (abs (floor (double (seed))) + 12345, m - 1) + 1;
  % Warm up one step so adjacent seeds decorrelate immediately.
  s0 = mod (a * s0, m);
  if (s0 == 0), s0 = 1; endif

  lo = double (min_val);
  hi = double (max_val);

  model = ob_builder_block ();
  [model, ud] = ob_builder_block (model, 'Unit Delay', s0, 'State', 0.16, 0.50);
  [model, prod_as] = ob_builder_block (model, 'Gain', a, 'a*s', 0.30, 0.65, ud);
  [model, quot_in] = ob_builder_block (model, 'Gain', 1 / m, 'as/m', 0.42, 0.35, prod_as);
  [model, fl] = ob_builder_block (model, 'Function', [], 'floor', 0.54, 0.35, quot_in);
  [model, neg_mq] = ob_builder_block (model, 'Gain', -m, '-m*q', 0.66, 0.35, fl);
  [model, s_next] = ob_builder_block (model, 'Sum', [], 'Mod', 0.78, 0.55, [prod_as neg_mq]);
  model.edges = [model.edges; s_next 1 ud 1];
  [model, scaled] = ob_builder_block (model, 'Gain', (hi - lo) / m, 'Scale', 0.62, 0.85, ud);
  [model, offset] = ob_builder_block (model, 'Constant', lo, 'Min', 0.62, 0.95);
  [model, y] = ob_builder_block (model, 'Sum', [], 'Out', 0.80, 0.88, [scaled offset]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.94, 0.88, y);

  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(ud, :) = ts;
endfunction
