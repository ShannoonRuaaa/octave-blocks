function model = ob_pid_controller_2dof (P = 1, I = 0, D = 0, N = 100, b = 1, c = 1, options = struct ())
% OB_PID_CONTROLLER_2DOF  Build a Simulink-style 2-DOF PID Controller subsystem.
%   model = ob_pid_controller_2dof ()
%   model = ob_pid_controller_2dof (P, I, D, N, b, c)
%   model = ob_pid_controller_2dof (P, I, D, N, b, c, options)
%
%   Convenience builder for a two-degree-of-freedom PID controller with
%   separate setpoint (Inport 1, r) and measurement (Inport 2, y) inputs
%   and proportional/derivative setpoint weights B and C:
%       u(s) = P*(b*r - y) + I*(1/s)*(r - y) + D*(N / (1 + N/s))*(c*r - y)
%   Delegates to ob_pid_controller with options.two_dof = true, so it
%   inherits full rk4, ode45, ode15s, strict C99 ob_codegen, and
%   ob_accelerate support.
%
%   Inputs (all optional):
%     P        proportional gain (default 1)
%     I        integral gain (default 0)
%     D        derivative gain (default 0)
%     N        derivative filter coefficient (default 100; > 0 when D ~= 0)
%     b        proportional setpoint weight (default 1)
%     c        derivative setpoint weight (default 1)
%     options  optional scalar struct forwarded to ob_pid_controller
%              (form, domain, Ts, offset, x0_i, x0_d, limits, Kb)
%
%   Outputs:
%     model  virtual subsystem model for the value of a Subsystem block:
%            Inport 1 is setpoint r, Inport 2 is measurement y, Outport 1 is u.
%
%   Example:
%     % 2-DOF PID with reduced proportional/derivative setpoint weights
%     ctrl = ob_pid_controller_2dof (2, 1, 0.2, 20, 0.5, 0);
%     plant = ob_transfer_function (1, [1 1]);
%     m.blocks = struct ('type', {'Step', 'Subsystem', 'Subsystem', 'Scope'}, ...
%                        'value', {[0 0 1], ctrl, plant, []}, ...
%                        'name', {'r', 'PID2', 'Plant', 'y'}, ...
%                        'x', {0.1, 0.35, 0.65, 0.9}, 'y', {0.5, 0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1; 3 1 2 2; 3 1 4 1];
%     result = ob_run (m, 0:0.05:8);
%     y = ob_scope_data (result, 4);
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/pidcontroller2dof.html

  if (nargin > 7)
    error ('ob_pid_controller_2dof:Usage', ...
           'ob_pid_controller_2dof: supply P[, I, D, N, b, c, options]');
  endif
  if (! isstruct (options) || ! isscalar (options))
    error ('ob_pid_controller_2dof:InvalidOptions', ...
           'ob_pid_controller_2dof: options must be a scalar struct');
  endif
  opts = options;
  opts.two_dof = true;
  opts.b = b;
  opts.c = c;
  model = ob_pid_controller (P, I, D, N, opts);
endfunction
