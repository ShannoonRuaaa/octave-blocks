function model = ob_derivative (tau = 1e-3, u0 = 0)
% OB_DERIVATIVE  Build a Simulink-style filtered continuous Derivative subsystem.
%   model = ob_derivative ()
%   model = ob_derivative (tau)
%   model = ob_derivative (tau, u0)
%
%   Realizes the proper continuous derivative approximation
%       H(s) = s / (tau * s + 1)
%   in state-space form:
%       dx/dt = (u - x) / tau,   x(t0) = u0
%       y     = (u - x) / tau
%   Built from native Integrator, Gain, and Sum blocks so it runs cleanly
%   with rk4, ode45, ode15s, strict C99 ob_codegen, and ob_accelerate.
%
%   Inputs (optional):
%     tau  positive finite real filter time constant (default 1e-3)
%     u0   finite real initial state x(t0) matching u(t0) (default 0)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is du/dt estimate).
%
%   Example:
%     % The slope of a ramp, after the filter settles
%     m.blocks = struct ( ...
%       'type', {'Time', 'Subsystem', 'Scope'}, ...
%       'value', {[], ob_derivative(0.01), []}, ...
%       'name', {'t', 'Derivative', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:0.001:0.2);
%     y = ob_scope_data (result, 3);  % approaches 1
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/derivative.html

  if (nargin > 2)
    error ('ob_derivative:Usage', 'ob_derivative: supply at most two arguments (tau, u0)');
  endif
  if (! isnumeric (tau) || ! isreal (tau) || issparse (tau) || ! isscalar (tau) || ! isfinite (tau) || tau <= 0)
    error ('ob_derivative:InvalidTau', 'ob_derivative: tau must be a positive finite real scalar');
  endif
  if (! isnumeric (u0) || ! isreal (u0) || issparse (u0) || isempty (u0) || ! all (isfinite (u0(:))))
    error ('ob_derivative:InvalidInitialCondition', 'ob_derivative: u0 must be a nonempty finite real array');
  endif

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.08, 0.65);
  [model, integ] = ob_builder_block (model, 'Integrator', double (u0), 'State', 0.45, 0.25);
  [model, neg_x] = ob_builder_block (model, 'Gain', -1, '-x', 0.28, 0.35, integ);
  [model, err] = ob_builder_block (model, 'Sum', [], 'u-x', 0.45, 0.60, [u neg_x]);
  [model, y] = ob_builder_block (model, 'Gain', 1 / double (tau), '1/tau', 0.68, 0.60, err);
  model.edges = [model.edges; y 1 integ 1];
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.60, y);
endfunction
