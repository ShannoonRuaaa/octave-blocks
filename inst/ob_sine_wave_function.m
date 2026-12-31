function model = ob_sine_wave_function (amplitude = 1, bias = 0, frequency = 1, phase = 0)
% OB_SINE_WAVE_FUNCTION  Build a Simulink-style Sine Wave Function subsystem.
%   model = ob_sine_wave_function ()
%   model = ob_sine_wave_function (amplitude, bias, frequency, phase)
%
%   Evaluates amplitude * sin(frequency * u + phase) + bias on the input
%   signal u (unlike Sine Wave, which uses simulation time).  Built from
%   native Gain, Constant, Sum, and C-mapped sin Function blocks for full
%   solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     amplitude  finite real scalar amplitude (default 1)
%     bias       finite real scalar offset (default 0)
%     frequency  finite real scalar angular frequency in rad/unit (default 1)
%     phase      finite real scalar phase in radians (default 0)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Time', 'Subsystem', 'Scope'}, ...
%       'value', {[], ob_sine_wave_function(2, 1, 3, 0), []}, ...
%       'name', {'t', 'Sine Wave Function', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:0.1:2);
%     y = ob_scope_data (result, 3);  % 2 * sin(3*t) + 1
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/sinewavefunction.html

  if (nargin > 4)
    error ('ob_sine_wave_function:Usage', ...
           'ob_sine_wave_function: supply at most four arguments (amplitude, bias, frequency, phase)');
  endif
  vals = {amplitude, bias, frequency, phase};
  names = {'amplitude', 'bias', 'frequency', 'phase'};
  for k = 1:4
    v = vals{k};
    if (! isnumeric (v) || ! isreal (v) || issparse (v) || ! isscalar (v) || ! isfinite (v))
      error ('ob_sine_wave_function:InvalidParameter', ...
             'ob_sine_wave_function: %s must be a finite real scalar', names{k});
    endif
  endfor

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.08, 0.60);
  [model, w] = ob_builder_block (model, 'Gain', double (frequency), 'Freq', 0.24, 0.60, u);
  [model, ph] = ob_builder_block (model, 'Constant', double (phase), 'Phase', 0.24, 0.28);
  [model, arg] = ob_builder_block (model, 'Sum', [], 'Arg', 0.40, 0.50, [w ph]);
  [model, sn] = ob_builder_block (model, 'Function', [], 'sin', 0.54, 0.50, arg);
  [model, sc] = ob_builder_block (model, 'Gain', double (amplitude), 'Amp', 0.68, 0.50, sn);
  [model, bs] = ob_builder_block (model, 'Constant', double (bias), 'Bias', 0.68, 0.22);
  [model, y] = ob_builder_block (model, 'Sum', [], 'Out', 0.82, 0.50, [sc bs]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.94, 0.50, y);
endfunction
