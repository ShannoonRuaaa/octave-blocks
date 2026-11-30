function model = ob_discrete_transfer_function (numerator, denominator, Ts = 0.1, x0 = [], offset = 0)
% OB_DISCRETE_TRANSFER_FUNCTION  Build a Simulink-style Discrete Transfer Fcn.
%   model = ob_discrete_transfer_function (numerator, denominator)
%   model = ob_discrete_transfer_function (numerator, denominator, Ts, ...
%                                          x0, offset)
%
%   Builds a virtual subsystem realizing H(z) = NUM(z) / DEN(z) in
%   descending powers of z using Octave's built-in deconv() and compan()
%   plus ob_discrete_state_space().  Leading zeros are removed; the
%   numerator order must not exceed the denominator order.
%
%   Inputs:
%     numerator    NUM, real coefficient vector in descending powers of z
%                  (required; nonempty, finite)
%     denominator  DEN, real coefficient vector in descending powers of z
%                  (required; at least one nonzero coefficient)
%     Ts           sample period (default 0.1); 0 inherits the sample time
%     x0           n-by-1 initial state of the controllable companion
%                  realization, n the denominator order (default [], zeros)
%     offset       sample-time offset, 0 <= offset < Ts (default 0)
%
%   Outputs:
%     model  virtual subsystem model (struct with fields blocks, edges,
%            execution and, when Ts > 0, sample_times) for the value of a
%            Subsystem block: Inport 1 is u, Outport 1 is y.
%
%   Example:
%     % H(z) = 0.5 z / (z - 0.5) at Ts = 0.1, unit step response
%     H = ob_discrete_transfer_function ([0.5 0], [1 -0.5], 0.1);
%     m.blocks = struct ('type', {'Step', 'Subsystem', 'Scope'}, ...
%                        'value', {[0 0 1], H, []}, ...
%                        'name', {'u', 'H', 'y'}, ...
%                        'x', {0.2, 0.5, 0.8}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:0.1:1);
%     y = ob_scope_data (result, 3);   % 0.5, 0.75, 0.875, ...
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/discretetransferfcn.html

  if (nargin < 2 || nargin > 5)
    error ('ob_discrete_transfer_function: supply numerator, denominator[, Ts, x0, offset]');
  endif
  numerator = poly_vec (numerator, 'numerator');
  denominator = poly_vec (denominator, 'denominator');
  first = find (denominator != 0, 1);
  if (isempty (first))
    error ('ob_discrete_transfer_function: denominator must not be the zero polynomial');
  endif
  denominator = denominator(first:end);
  first_n = find (numerator != 0, 1);
  if (isempty (first_n)), numerator = 0; else numerator = numerator(first_n:end); endif
  n = numel (denominator) - 1;
  if (numel (numerator) > n + 1)
    error ('ob_discrete_transfer_function: numerator order must not exceed denominator order');
  endif
  scale = denominator(1);
  denominator /= scale;
  numerator /= scale;
  if (any (! isfinite (denominator)) || any (! isfinite (numerator)))
    error ('ob_discrete_transfer_function: normalized coefficients must remain finite');
  endif
  numerator = [zeros(1, n + 1 - numel (numerator)), numerator];
  [D, rem] = deconv (numerator, denominator);
  if (n == 0)
    model = ob_discrete_state_space (zeros (0), zeros (0, 1), zeros (1, 0), D, Ts, x0, offset);
  else
    A = rot90 (compan (denominator), 2);
    B = [zeros(n - 1, 1); 1];
    C = fliplr (rem(2:end));
    model = ob_discrete_state_space (A, B, C, D, Ts, x0, offset);
  endif
endfunction

function v = poly_vec (v, name)
  if (! isnumeric (v) || ! isreal (v) || issparse (v) || ! isvector (v) ...
      || isempty (v) || any (! isfinite (v(:))))
    error ('ob_discrete_transfer_function: %s must be a nonempty finite real vector', name);
  endif
  v = double (v(:)');
endfunction
