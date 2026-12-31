function model = ob_slider_gain (gain = 1, low = 0, high = 2)
% OB_SLIDER_GAIN  Build a Simulink-style Slider Gain subsystem.
%   model = ob_slider_gain ()
%   model = ob_slider_gain (gain)
%   model = ob_slider_gain (gain, low, high)
%
%   Multiplies the input signal by a bounded scalar GAIN within [LOW, HIGH]
%   while preserving scalar, vector, and matrix shapes.  Built from a native
%   Gain block for full solver, C99 ob_codegen, and ob_accelerate support.
%
%   Inputs (optional):
%     gain  finite real scalar gain (default 1)
%     low   finite real scalar lower slider bound (default min(0, gain))
%     high  finite real scalar upper slider bound (default max(2, gain))
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is gain * u).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Time', 'Subsystem', 'Scope'}, ...
%       'value', {[], ob_slider_gain(1.5, 0, 2), []}, ...
%       'name', {'t', 'Slider Gain', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:0.5:2);
%     y = ob_scope_data (result, 3);  % 1.5 * t
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/slidergain.html

  if (nargin > 3)
    error ('ob_slider_gain:Usage', 'ob_slider_gain: supply at most three arguments (gain, low, high)');
  endif
  if (! isnumeric (gain) || ! isreal (gain) || issparse (gain) || ! isscalar (gain) || ! isfinite (gain))
    error ('ob_slider_gain:InvalidGain', 'ob_slider_gain: gain must be a finite real scalar');
  endif
  gain = double (gain);
  if (nargin < 2), low = min (0, gain); endif
  if (nargin < 3), high = max (2, gain); endif
  if (! isnumeric (low) || ! isreal (low) || issparse (low) || ! isscalar (low) || ! isfinite (low) ...
      || ! isnumeric (high) || ! isreal (high) || issparse (high) || ! isscalar (high) || ! isfinite (high) ...
      || low > high)
    error ('ob_slider_gain:InvalidBounds', 'ob_slider_gain: low and high must be finite real scalars with low <= high');
  endif
  if (gain < low || gain > high)
    error ('ob_slider_gain:GainOutOfRange', 'ob_slider_gain: gain must lie within [low, high]');
  endif

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.15, 0.50);
  [model, g] = ob_builder_block (model, 'Gain', gain, 'Gain', 0.50, 0.50, u);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.85, 0.50, g);
endfunction
