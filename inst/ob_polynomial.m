function model = ob_polynomial (coeffs = [1 0])
% OB_POLYNOMIAL  Build a Simulink-style Polynomial evaluation subsystem.
%   model = ob_polynomial ()
%   model = ob_polynomial (coeffs)
%
%   Evaluates the polynomial
%       y = c(1)*u^(n-1) + c(2)*u^(n-2) + ... + c(n)
%   element-by-element using Horner's scheme built from native Gain, Sum,
%   Constant, and Product blocks for full solver, C99 ob_codegen, and
%   ob_accelerate parity.
%
%   Inputs (optional):
%     coeffs  nonempty finite real vector of coefficients in descending
%             powers of u (default [1 0], i.e. y = u)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is polyval(coeffs, u)).
%
%   Example:
%     % t^2 - 1
%     m.blocks = struct ( ...
%       'type', {'Time', 'Subsystem', 'Scope'}, ...
%       'value', {[], ob_polynomial([1 0 -1]), []}, ...
%       'name', {'t', 'Polynomial', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:3);
%     y = ob_scope_data (result, 3);  % -1, 0, 3, 8
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/polynomial.html

  if (nargin > 1)
    error ('ob_polynomial:Usage', 'ob_polynomial: supply at most one argument (coeffs)');
  endif
  if (! isnumeric (coeffs) || ! isreal (coeffs) || issparse (coeffs) ...
      || ! isvector (coeffs) || isempty (coeffs) || ! all (isfinite (coeffs)))
    error ('ob_polynomial:InvalidCoeffs', 'ob_polynomial: coeffs must be a nonempty finite real vector');
  endif
  c = double (coeffs(:)');
  n = numel (c);

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.08, 0.50);
  if (n == 1)
    [model, z] = ob_builder_block (model, 'Gain', 0, '0*u', 0.35, 0.65, u);
    [model, k] = ob_builder_block (model, 'Constant', c(1), 'c0', 0.35, 0.30);
    [model, acc] = ob_builder_block (model, 'Sum', [], 'Add', 0.65, 0.50, [z k]);
  else
    [model, acc] = ob_builder_block (model, 'Gain', c(1), 'c1*u', 0.22, 0.60, u);
    [model, k2] = ob_builder_block (model, 'Constant', c(2), 'c2', 0.22, 0.30);
    [model, acc] = ob_builder_block (model, 'Sum', [], 'Horner1', 0.34, 0.50, [acc k2]);
    for idx = 3:n
      xp = 0.34 + 0.52 * (idx - 2) / max (1, n - 2);
      [model, prod_id] = ob_builder_block (model, 'Function', [], 'times', xp - 0.08, 0.60, [acc u]);
      [model, ck] = ob_builder_block (model, 'Constant', c(idx), sprintf ('c%d', idx), xp - 0.08, 0.25);
      [model, acc] = ob_builder_block (model, 'Sum', [], sprintf ('Horner%d', idx - 1), xp, 0.50, [prod_id ck]);
    endfor
  endif
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.93, 0.50, acc);
endfunction
