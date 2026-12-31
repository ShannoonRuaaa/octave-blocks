function model = ob_transfer_fcn_lead_or_lag (pole = 0.95, zero_val = 0.75, x0 = 0, sample_time = 1)
% OB_TRANSFER_FCN_LEAD_OR_LAG  Build a Simulink-style Transfer Fcn Lead or Lag subsystem.
%   model = ob_transfer_fcn_lead_or_lag ()
%   model = ob_transfer_fcn_lead_or_lag (pole, zero_val)
%   model = ob_transfer_fcn_lead_or_lag (pole, zero_val, x0, sample_time)
%
%   Implements the Simulink discrete lead/lag compensator with unit instantaneous
%   gain and DC gain (1 - z0) / (1 - p):
%       H(z) = (1 - z0 * z^-1) / (1 - p * z^-1)
%       y[k] = u[k] - z0 * u[k-1] + p * y[k-1]
%   with initial previous output y[-1] = x0 (u[-1] = 0).  Built on
%   ob_discrete_filter for full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     pole         finite real scalar pole p (default 0.95)
%     zero_val     finite real scalar zero z0 (default 0.75)
%     x0           finite real scalar initial previous output y[-1] (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {1, ob_transfer_fcn_lead_or_lag(0.5, 0.25), []}, ...
%       'name', {'u', 'Transfer Fcn Lead or Lag', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:2);
%     y = ob_scope_data (result, 3);  % 1, 1.25, 1.375
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/transferfcnleadorlag.html

  if (nargin > 4)
    error ('ob_transfer_fcn_lead_or_lag:Usage', ...
           'ob_transfer_fcn_lead_or_lag: supply at most four arguments (pole, zero_val, x0, sample_time)');
  endif
  if (! isnumeric (pole) || ! isreal (pole) || issparse (pole) || ! isscalar (pole) || ! isfinite (pole))
    error ('ob_transfer_fcn_lead_or_lag:InvalidPole', 'ob_transfer_fcn_lead_or_lag: pole must be a finite real scalar');
  endif
  if (! isnumeric (zero_val) || ! isreal (zero_val) || issparse (zero_val) ...
      || ! isscalar (zero_val) || ! isfinite (zero_val))
    error ('ob_transfer_fcn_lead_or_lag:InvalidZero', ...
           'ob_transfer_fcn_lead_or_lag: zero_val must be a finite real scalar');
  endif
  if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || ! isscalar (x0) || ! isfinite (x0))
    error ('ob_transfer_fcn_lead_or_lag:InvalidInitialCondition', ...
           'ob_transfer_fcn_lead_or_lag: x0 must be a finite real scalar');
  endif

  p = double (pole);
  z0 = double (zero_val);
  b = [1, -z0];
  a = [1, -p];
  w0 = p * double (x0);
  model = ob_discrete_filter (b, a, sample_time, w0);
endfunction
