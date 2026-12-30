function model = ob_band_limited_white_noise (noise_power = 0.1, sample_time = 0.1, seed = 23341)
% OB_BAND_LIMITED_WHITE_NOISE  Build a Simulink-style Band-Limited White Noise source.
%   model = ob_band_limited_white_noise ()
%   model = ob_band_limited_white_noise (noise_power, sample_time)
%   model = ob_band_limited_white_noise (noise_power, sample_time, seed)
%
%   Generates discrete Gaussian white noise with power spectral density
%   NOISE_POWER sampled at SAMPLE_TIME (variance = NOISE_POWER / Ts, mean = 0).
%   Built on ob_random_number for full C99 ob_codegen and ob_accelerate parity.
%
%   Inputs (optional):
%     noise_power  nonnegative finite real scalar PSD height (default 0.1)
%     sample_time  positive discrete period Ts or [Ts offset] (default 0.1)
%     seed         finite real scalar seed (default 23341)
%
%   Outputs:
%     model  virtual subsystem model (no Inports, Outport 1 is y).
%
%   Example:
%     % Variance 0.1 / 0.1 = 1
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Scope'}, ...
%       'value', {ob_band_limited_white_noise(0.1, 0.1, 1), []}, ...
%       'name', {'Band-Limited White Noise', 'y'}, ...
%       'x', {0.5, 0.9}, 'y', {0.5, 0.5});
%     m.edges = [1 1 2 1];
%     result = ob_run (m, 0:0.1:100);
%     y = ob_scope_data (result, 2);
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/bandlimitedwhitenoise.html

  if (nargin > 3)
    error ('ob_band_limited_white_noise:Usage', ...
           'ob_band_limited_white_noise: supply at most three arguments (noise_power, sample_time, seed)');
  endif
  if (! isnumeric (noise_power) || ! isreal (noise_power) || issparse (noise_power) ...
      || ! isscalar (noise_power) || ! isfinite (noise_power) || noise_power < 0)
    error ('ob_band_limited_white_noise:InvalidNoisePower', ...
           'ob_band_limited_white_noise: noise_power must be a nonnegative finite real scalar');
  endif
  if (! isnumeric (sample_time) || ! isreal (sample_time) || issparse (sample_time) ...
      || ! any (numel (sample_time) == [1 2]) || ! all (isfinite (sample_time)))
    error ('ob_band_limited_white_noise:InvalidSampleTime', ...
           'ob_band_limited_white_noise: sample_time must be a positive period Ts or [Ts offset]');
  endif
  ts = double (sample_time(:)');
  if (numel (ts) == 1), ts = [ts 0]; endif
  if (ts(1) <= 0 || ts(2) < 0 || ts(2) >= ts(1))
    error ('ob_band_limited_white_noise:InvalidSampleTime', ...
           'ob_band_limited_white_noise: require Ts > 0 and 0 <= offset < Ts');
  endif

  variance = double (noise_power) / ts(1);
  model = ob_random_number (0, variance, seed, ts);
endfunction
