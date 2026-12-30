function model = ob_transfer_fcn_real_zero (zero_val = 0.75, x0 = 0, sample_time = 1)
% OB_TRANSFER_FCN_REAL_ZERO  Build a Simulink-style Transfer Fcn Real Zero subsystem.
%   model = ob_transfer_fcn_real_zero ()
%   model = ob_transfer_fcn_real_zero (zero_val)
%   model = ob_transfer_fcn_real_zero (zero_val, x0, sample_time)
%
%   Implements the discrete real-zero filter
%       y[k] = u[k] - z0 * u[k-1],   u[-1] = x0
%   with transfer function H(z) = 1 - z0 * z^-1.  Built on ob_discrete_filter
%   for full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     zero_val     finite real scalar zero z0 (default 0.75)
%     x0           finite real scalar initial previous input u[-1] (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {1, ob_transfer_fcn_real_zero(0.5), []}, ...
%       'name', {'u', 'Transfer Fcn Real Zero', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:2);
%     y = ob_scope_data (result, 3);  % 1, 0.5, 0.5
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/transferfcnrealzero.html

  if (nargin > 3)
    error ('ob_transfer_fcn_real_zero:Usage', ...
           'ob_transfer_fcn_real_zero: supply at most three arguments (zero_val, x0, sample_time)');
  endif
  if (! isnumeric (zero_val) || ! isreal (zero_val) || issparse (zero_val) ...
      || ! isscalar (zero_val) || ! isfinite (zero_val))
    error ('ob_transfer_fcn_real_zero:InvalidZero', ...
           'ob_transfer_fcn_real_zero: zero_val must be a finite real scalar');
  endif
  if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || ! isscalar (x0) || ! isfinite (x0))
    error ('ob_transfer_fcn_real_zero:InvalidInitialCondition', ...
           'ob_transfer_fcn_real_zero: x0 must be a finite real scalar');
  endif

  z0 = double (zero_val);
  model = ob_discrete_filter ([1, -z0], 1, sample_time, -z0 * double (x0));
endfunction
