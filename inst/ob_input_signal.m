function signal = ob_input_signal (t, values = [], shape = [], method = 'zoh', zero_after = false)
  % Validate and normalize an external input signal for a root Inport.
  %
  %   signal = ob_input_signal (t, values, shape, method, zero_after)
  %   signal = ob_input_signal (s)
  %
  % One row per sample; components reshape into the declared column-order
  % shape.  Assign the result to model.inputs{port} (see doc/INPUTS.md).
  %
  % Inputs:
  %   t       Sample times: a nonempty, finite, nondecreasing real
  %           vector. Equal times encode a jump from the first row at
  %           that time to the last. Alternatively a struct s with t and
  %           values and optional shape, method, zero_after and repeat_step.
  %           repeat_step repeats equally spaced zoh rows at that interval;
  %           t may differ from t(1) + k*repeat_step only by rounding.
  %   values  Full, finite, real double matrix with one row per time; each
  %           row is one complete sample flattened in column order.
  %   shape   [rows cols] of each sample; prod (shape) must equal
  %           columns (values) (default [1 columns(values)]).
  %   method  'zoh' (default, hold the preceding sample) or 'linear'.
  %   zero_after  Logical true returns zero strictly after the final knot.
  %
  % Outputs:
  %   signal  Struct with fields t (column vector), values, shape (row)
  %           and method, plus zero_after (only when true) and
  %           repeat_step (only when given in the struct form).
  %
  % Example:
  %   model = ob_example ();
  %   model.blocks(1).type = 'Inport';
  %   model.blocks(1).value = 1;
  %   model.inputs = {ob_input_signal([0 0.5 1], [0; 1; 0], [1 1], 'zoh')};
  %   result = ob_run (model, 0:0.1:1);
  %   plot (result.t, ob_scope_data (result, 3));
  %
  % See also: ob_input_value, ob_run.
  repeating = false;
  if (nargin == 1 && isstruct (t) && isscalar (t))
    input = t;
    if (! all (isfield (input, {'t', 'values'})) ...
        || ! all (ismember (fieldnames(input), {'t', 'values', 'shape', 'method', 'zero_after', 'repeat_step'})))
      error ('ob_input_signal: signal fields are t, values, shape, method, zero_after and repeat_step');
    endif
    t = input.t; values = input.values;
    if (isfield (input, 'shape')), shape = input.shape; endif
    if (isfield (input, 'method')), method = input.method; endif
    if (isfield (input, 'zero_after')), zero_after = input.zero_after; endif
    repeating = isfield (input, 'repeat_step');
  endif
  if (! isnumeric (t) || ! isreal (t) || ! isvector (t) || isempty (t) ...
      || any (! isfinite (t(:))))
    error ('ob_input_signal: times must be a nonempty finite real vector');
  endif
  t = full (double (t(:)));
  intervals = diff (t);
  if (any (intervals < 0) || any (! isfinite (intervals)))
    error ('ob_input_signal: times must be nondecreasing with finite intervals');
  endif
  if (! isa (values, 'double') || ! isreal (values) || issparse (values) ...
      || ndims (values) != 2 || isempty (values) || any (! isfinite (values(:))) ...
      || rows (values) != numel (t))
    error ('ob_input_signal: values must be a full finite real double matrix with one row per time');
  endif
  if (isempty (shape)), shape = [1 columns(values)]; endif
  if (! isnumeric (shape) || ! isreal (shape) || ! isvector (shape) ...
      || numel (shape) != 2 || any (! isfinite (shape)) ...
      || any (shape <= 0) || any (shape != fix (shape)) ...
      || prod (double(shape)) != columns (values))
    error ('ob_input_signal: shape must be [rows cols] matching the sample component count');
  endif
  if (! ischar (method) || rows (method) != 1 || ! any (strcmp (method, {'zoh', 'linear'})))
    error ('ob_input_signal: method must be zoh or linear');
  endif
  signal = struct ('t', t, 'values', values, 'shape', full(double(shape(:)')), 'method', method);
  if (! islogical (zero_after) || ! isscalar (zero_after))
    error ('ob_input_signal: zero_after must be a logical scalar');
  endif
  if (zero_after), signal.zero_after = true; endif
  if (repeating)
    step = input.repeat_step;
    uniform = false;
    if (isnumeric (step) && isreal (step) && isscalar (step) && isfinite (step) && step > 0)
      step = double (step);
      % Same per-sample clock tolerance as ob_input_value, so decimal
      % grids such as [0 .1 .2 .3] pass although 0.3 != 3*0.1. The
      % stored times stay as given.
      ticks = t(1) + (0:numel(t)-1)' * step;
      scale = max (realmin (), max (abs (t(1)), max (abs (t), abs (ticks))));
      slack = min (step / 16, 8 * eps (1) * scale);
      uniform = all (abs (t - ticks) <= slack);
    endif
    if (! uniform || zero_after || ! strcmp (method, 'zoh') || any (intervals <= 0))
      error ('ob_input_signal: repeat_step needs a uniformly spaced zoh signal without zero_after');
    endif
    signal.repeat_step = step;
  endif
endfunction
