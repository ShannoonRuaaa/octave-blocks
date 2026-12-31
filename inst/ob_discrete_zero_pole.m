function model = ob_discrete_zero_pole (zeros_val = [1], poles_val = [0 0.5], gain_val = 1, sample_time = 1, x0 = [])
% OB_DISCRETE_ZERO_POLE  Build a Simulink-style Discrete Zero-Pole subsystem.
%   model = ob_discrete_zero_pole ()
%   model = ob_discrete_zero_pole (zeros_val, poles_val, gain_val)
%   model = ob_discrete_zero_pole (zeros_val, poles_val, gain_val, sample_time, x0)
%
%   Realizes the discrete transfer function
%       H(z) = gain_val * prod(z - zeros_val) / prod(z - poles_val)
%   by converting the zeros, poles, and gain to polynomial coefficients in
%   descending powers of z and delegating to ob_discrete_transfer_function.
%   Supports complex conjugate pairs with real polynomial coefficients.
%
%   Inputs (optional):
%     zeros_val    finite vector of zeros, or [] (default [1])
%     poles_val    nonempty finite vector of poles (default [0 0.5])
%     gain_val     finite real scalar gain (default 1)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%     x0           initial state vector (default zeros)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is y).
%
%   Example:
%     % H(z) = 0.5 / (z - 0.5)
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {1, ob_discrete_zero_pole([], 0.5, 0.5, 1), []}, ...
%       'name', {'u', 'Discrete Zero-Pole', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:3);
%     y = ob_scope_data (result, 3);  % 0, 0.5, 0.75, 0.875
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/discretezeropole.html

  if (nargin > 5)
    error ('ob_discrete_zero_pole:Usage', ...
           'ob_discrete_zero_pole: supply at most five arguments (zeros, poles, gain, sample_time, x0)');
  endif
  if (! isnumeric (zeros_val) || issparse (zeros_val) || (! isempty (zeros_val) && ! isvector (zeros_val)) ...
      || ! all (isfinite (zeros_val(:))))
    error ('ob_discrete_zero_pole:InvalidZeros', 'ob_discrete_zero_pole: zeros must be a finite vector or []');
  endif
  if (! isnumeric (poles_val) || issparse (poles_val) || (! isempty (poles_val) && ! isvector (poles_val)) ...
      || ! all (isfinite (poles_val(:))))
    error ('ob_discrete_zero_pole:InvalidPoles', 'ob_discrete_zero_pole: poles must be a finite vector or []');
  endif
  if (numel (zeros_val) > numel (poles_val))
    error ('ob_discrete_zero_pole:Improper', ...
           'ob_discrete_zero_pole: number of zeros must not exceed number of poles');
  endif
  if (! isnumeric (gain_val) || ! isreal (gain_val) || issparse (gain_val) ...
      || ! isscalar (gain_val) || ! isfinite (gain_val))
    error ('ob_discrete_zero_pole:InvalidGain', 'ob_discrete_zero_pole: gain must be a finite real scalar');
  endif

  num = double (gain_val) * poly (double (zeros_val(:)));
  den = poly (double (poles_val(:)));
  if (max (abs (imag (num))) > 1e-10 * max (1, max (abs (num))) ...
      || max (abs (imag (den))) > 1e-10 * max (1, max (abs (den))))
    error ('ob_discrete_zero_pole:ComplexCoefficients', ...
           'ob_discrete_zero_pole: complex zeros and poles must occur in conjugate pairs');
  endif
  num = real (num);
  den = real (den);

  if (isempty (x0))
    model = ob_discrete_transfer_function (num, den, sample_time);
  else
    model = ob_discrete_transfer_function (num, den, sample_time, x0);
  endif
endfunction
