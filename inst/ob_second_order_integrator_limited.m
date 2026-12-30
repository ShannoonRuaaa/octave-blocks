function model = ob_second_order_integrator_limited (x0 = 0, dxdt0 = 0, lower_x = -Inf, upper_x = Inf, lower_dxdt = -Inf, upper_dxdt = Inf)
% OB_SECOND_ORDER_INTEGRATOR_LIMITED  Build a Simulink-style Integrator, Second-Order Limited subsystem.
%   model = ob_second_order_integrator_limited ()
%   model = ob_second_order_integrator_limited (x0, dxdt0, lower_x, upper_x, lower_dxdt, upper_dxdt)
%
%   Integrates d^2x/dt^2 = u twice with optional saturation bounds on both
%   velocity dx/dt in [LOWER_DXDT, UPPER_DXDT] and position x in
%   [LOWER_X, UPPER_X].  Outport 1 is x and Outport 2 is dx/dt.  Built from
%   two native Limited Integrator blocks for full rk4, ode45, ode15s, C99
%   ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     x0          finite real scalar initial position (default 0)
%     dxdt0       finite real scalar initial velocity (default 0)
%     lower_x     real scalar lower bound on x (default -Inf)
%     upper_x     real scalar upper bound on x > lower_x (default Inf)
%     lower_dxdt  real scalar lower bound on dx/dt (default -Inf)
%     upper_dxdt  real scalar upper bound on dx/dt > lower_dxdt (default Inf)
%
%   Example:
%     % Constant acceleration with the position limited to [0, 1]
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope', 'Scope'}, ...
%       'value', {1, ...
%                 ob_second_order_integrator_limited(0, 0, 0, 1), [], []}, ...
%       'name', {'d2x', 'Second-Order Limited', 'x', 'dxdt'}, ...
%       'x', {0.1, 0.5, 0.9, 0.9}, 'y', {0.5, 0.5, 0.3, 0.7});
%     m.edges = [1 1 2 1; 2 1 3 1; 2 2 4 1];
%     result = ob_run (m, 0:0.1:3);
%     x = ob_scope_data (result, 3);  % position, stops at 1
%     dxdt = ob_scope_data (result, 4);  % velocity
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is d^2x/dt^2, Outport 1 is x,
%            Outport 2 is dx/dt).

  if (nargin > 6)
    error ('ob_second_order_integrator_limited:Usage', ...
           'ob_second_order_integrator_limited: supply at most six arguments');
  endif
  if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || ! isscalar (x0) || ! isfinite (x0) ...
      || ! isnumeric (dxdt0) || ! isreal (dxdt0) || issparse (dxdt0) || ! isscalar (dxdt0) || ! isfinite (dxdt0))
    error ('ob_second_order_integrator_limited:InvalidInitialCondition', ...
           'ob_second_order_integrator_limited: x0 and dxdt0 must be finite real scalars');
  endif
  bnds = {lower_x, upper_x, lower_dxdt, upper_dxdt};
  for k = 1:4
    b = bnds{k};
    if (! isnumeric (b) || ! isreal (b) || issparse (b) || ! isscalar (b) || isnan (b))
      error ('ob_second_order_integrator_limited:InvalidBounds', ...
             'ob_second_order_integrator_limited: bounds must be real non-NaN scalars');
    endif
  endfor
  lx = double (lower_x); ux = double (upper_x);
  lv = double (lower_dxdt); uv = double (upper_dxdt);
  if (lx >= ux || lv >= uv)
    error ('ob_second_order_integrator_limited:InvalidBounds', ...
           'ob_second_order_integrator_limited: lower bounds must be strictly less than upper bounds');
  endif

  x0 = min (max (double (x0), lx), ux);
  dxdt0 = min (max (double (dxdt0), lv), uv);

  v_spec = struct ('initial', dxdt0, 'lower', lv, 'upper', uv, 'reset', 'none');
  x_spec = struct ('initial', x0, 'lower', lx, 'upper', ux, 'reset', 'none');

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'd2x/dt2', 0.10, 0.50);
  [model, v] = ob_builder_block (model, 'Limited Integrator', v_spec, 'dx/dt', 0.36, 0.50, u);
  [model, x] = ob_builder_block (model, 'Limited Integrator', x_spec, 'x', 0.64, 0.65, v);
  model = ob_builder_block (model, 'Outport', 1, 'x', 0.90, 0.65, x);
  model = ob_builder_block (model, 'Outport', 2, 'dx/dt', 0.90, 0.30, v);
endfunction
