function model = ob_discrete_filter (numerator, denominator, Ts = 0.1, x0 = [], offset = 0)
% OB_DISCRETE_FILTER  Build a Simulink-style Discrete Filter subsystem (powers of z^-1).
%   model = ob_discrete_filter (numerator, denominator)
%   model = ob_discrete_filter (numerator, denominator, Ts, x0, offset)
%
%   Builds a virtual subsystem realizing the rational discrete-time filter
%       H(z) = (b_0 + b_1 z^-1 + ... + b_p z^-p) /
%              (a_0 + a_1 z^-1 + ... + a_q z^-q)
%   in Direct Form II Transposed via ob_discrete_state_space.  The leading
%   denominator coefficient a_0 must be nonzero; coefficients are normalized
%   by a_0 so the output and initial state X0 match Octave's filter(b, a, u, x0)
%   exactly.
%
%   Inputs:
%     numerator    b = [b_0, b_1, ...], nonempty finite real vector in
%                  ascending powers of z^-1 (required)
%     denominator  a = [a_0, a_1, ...], nonempty finite real vector in
%                  ascending powers of z^-1 with a(1) ~= 0 (required)
%     Ts           sample period (default 0.1); 0 inherits the sample time
%     x0           initial filter state (default [], zeros): scalar or
%                  n-element vector matching Octave's filter zi, where
%                  n = max(numel(numerator), numel(denominator)) - 1
%     offset       sample-time offset, 0 <= offset < Ts (default 0)
%
%   Outputs:
%     model  virtual subsystem model (struct with fields blocks, edges,
%            execution and, when Ts > 0, sample_times) for the value of a
%            Subsystem block: Inport 1 is u, Outport 1 is y.
%
%   Example:
%     % First-order low-pass filter y[k] = 0.5*u[k] + 0.5*y[k-1]
%     H = ob_discrete_filter ([0.5], [1 -0.5], 0.1);
%     m.blocks = struct ('type', {'Step', 'Subsystem', 'Scope'}, ...
%                        'value', {[0 0 1], H, []}, ...
%                        'name', {'u', 'Filter', 'y'}, ...
%                        'x', {0.2, 0.5, 0.8}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:0.1:0.5);
%     y = ob_scope_data (result, 3);
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/discretefilter.html

  if (nargin < 2 || nargin > 5)
    error ('ob_discrete_filter:Usage', ...
           'ob_discrete_filter: supply numerator, denominator[, Ts, x0, offset]');
  endif
  b = filter_vec (numerator, 'numerator');
  a = filter_vec (denominator, 'denominator');
  if (a(1) == 0)
    error ('ob_discrete_filter:ZeroLeadingDenominator', ...
           'ob_discrete_filter: leading denominator coefficient a(1) must be nonzero');
  endif
  scale = a(1);
  b = b / scale;
  a = a / scale;
  if (any (! isfinite (b)) || any (! isfinite (a)))
    error ('ob_discrete_filter:InvalidCoefficients', ...
           'ob_discrete_filter: normalized coefficients must remain finite');
  endif

  n = max (numel (b), numel (a)) - 1;
  b = [b, zeros(1, n + 1 - numel (b))];
  a = [a, zeros(1, n + 1 - numel (a))];

  if (n == 0)
    if (! isempty (x0) && (! isnumeric (x0) || ! isreal (x0) || any (! isfinite (x0(:))) || any (x0(:) != 0)))
      error ('ob_discrete_filter:InvalidInitialState', ...
             'ob_discrete_filter: zero-order filter cannot have nonzero initial states');
    endif
    model = ob_discrete_state_space (zeros (0), zeros (0, 1), zeros (1, 0), b(1), Ts, [], offset);
    return;
  endif

  if (isempty (x0))
    init_state = zeros (n, 1);
  else
    if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || any (! isfinite (x0(:))))
      error ('ob_discrete_filter:InvalidInitialState', ...
             'ob_discrete_filter: x0 must be a finite real scalar or length-%d vector', n);
    endif
    if (isscalar (x0))
      init_state = repmat (double (x0), n, 1);
    elseif (isvector (x0) && numel (x0) == n)
      init_state = double (x0(:));
    else
      error ('ob_discrete_filter:InvalidInitialState', ...
             'ob_discrete_filter: x0 must be a scalar or vector of length %d', n);
    endif
  endif

  % Direct Form II Transposed state-space realization matching Octave filter():
  %   y[k]     = b(1)*u[k] + x_1[k]
  %   x_i[k+1] = (b(i+1) - a(i+1)*b(1))*u[k] - a(i+1)*x_1[k] + x_{i+1}[k]
  %   x_n[k+1] = (b(n+1) - a(n+1)*b(1))*u[k] - a(n+1)*x_1[k]
  A = zeros (n, n);
  A(:, 1) = -a(2:end)';
  if (n > 1)
    A(1:n-1, 2:n) = eye (n - 1);
  endif
  B = (b(2:end) - a(2:end) * b(1))';
  C = [1, zeros(1, n - 1)];
  D = b(1);
  model = ob_discrete_state_space (A, B, C, D, Ts, init_state, offset);
endfunction

function v = filter_vec (v, name)
  if (! isnumeric (v) || ! isreal (v) || issparse (v) || ! isvector (v) ...
      || isempty (v) || any (! isfinite (v(:))))
    error ('ob_discrete_filter:InvalidCoefficients', ...
           'ob_discrete_filter: %s must be a nonempty finite real vector', name);
  endif
  v = double (v(:)');
endfunction
