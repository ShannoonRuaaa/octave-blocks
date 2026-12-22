function model = ob_transfer_fcn_lead_or_lag (pole = 0.95, zero_val = 0.75, x0 = 0, sample_time = 1)
% OB_TRANSFER_FCN_LEAD_OR_LAG  Build a Simulink-style Transfer Fcn Lead or Lag subsystem.
%   model = ob_transfer_fcn_lead_or_lag ()
%   model = ob_transfer_fcn_lead_or_lag (pole, zero_val)
%   model = ob_transfer_fcn_lead_or_lag (pole, zero_val, x0, sample_time)
%
%   Implements the unity-DC-gain discrete lead/lag compensator
%       H(z) = ((1 - p) / (1 - z0)) * (1 - z0 * z^-1) / (1 - p * z^-1)
%   with initial previous input/output state x0.  Built on ob_discrete_filter
%   for full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     pole         finite real scalar pole p (default 0.95)
%     zero_val     finite real scalar zero z0 ~= 1 (default 0.75)
%     x0           finite real scalar initial condition (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is y).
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
      || ! isscalar (zero_val) || ! isfinite (zero_val) || zero_val == 1)
    error ('ob_transfer_fcn_lead_or_lag:InvalidZero', ...
           'ob_transfer_fcn_lead_or_lag: zero_val must be a finite real scalar not equal to 1');
  endif
  if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || ! isscalar (x0) || ! isfinite (x0))
    error ('ob_transfer_fcn_lead_or_lag:InvalidInitialCondition', ...
           'ob_transfer_fcn_lead_or_lag: x0 must be a finite real scalar');
  endif

  p = double (pole);
  z0 = double (zero_val);
  g = (1 - p) / (1 - z0);
  b = g * [1, -z0];
  a = [1, -p];
  % Steady-state DF-II-T state for constant input/output x0: w0 = (b2 - a2)*x0
  w0 = (b(2) - a(2)) * double (x0);
  model = ob_discrete_filter (b, a, sample_time, w0);
endfunction
