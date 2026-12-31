function model = ob_transfer_fcn_first_order (pole = 0.95, x0 = 0, sample_time = 1)
% OB_TRANSFER_FCN_FIRST_ORDER  Build a Simulink-style Transfer Fcn First Order subsystem.
%   model = ob_transfer_fcn_first_order ()
%   model = ob_transfer_fcn_first_order (pole)
%   model = ob_transfer_fcn_first_order (pole, x0, sample_time)
%
%   Implements the unity-DC-gain discrete first-order lag
%       y[k] = (1 - a) * u[k] + a * y[k-1],   y[-1] = x0
%   with transfer function H(z) = (1 - a) / (1 - a * z^-1), where a = POLE.
%   Built on ob_discrete_filter for full C99 ob_codegen and ob_accelerate parity.
%
%   Inputs (optional):
%     pole         finite real scalar pole a (default 0.95)
%     x0           finite real scalar initial output y[-1] (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {1, ob_transfer_fcn_first_order(0.5, 0, 1), []}, ...
%       'name', {'u', 'Transfer Fcn First Order', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:2);
%     y = ob_scope_data (result, 3);  % 0.5, 0.75, 0.875
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/transferfcnfirstorder.html

  if (nargin > 3)
    error ('ob_transfer_fcn_first_order:Usage', ...
           'ob_transfer_fcn_first_order: supply at most three arguments (pole, x0, sample_time)');
  endif
  if (! isnumeric (pole) || ! isreal (pole) || issparse (pole) || ! isscalar (pole) || ! isfinite (pole))
    error ('ob_transfer_fcn_first_order:InvalidPole', 'ob_transfer_fcn_first_order: pole must be a finite real scalar');
  endif
  if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || ! isscalar (x0) || ! isfinite (x0))
    error ('ob_transfer_fcn_first_order:InvalidInitialCondition', ...
           'ob_transfer_fcn_first_order: x0 must be a finite real scalar');
  endif

  a = double (pole);
  model = ob_discrete_filter (1 - a, [1, -a], sample_time, a * double (x0));
endfunction
