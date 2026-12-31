function model = ob_unary_minus ()
% OB_UNARY_MINUS  Build a Simulink-style Unary Minus subsystem.
%   model = ob_unary_minus ()
%
%   Negates every element of the input signal (-u) while preserving scalar,
%   vector, and matrix shapes.  Built from a native Gain(-1) block for full
%   rk4, ode45, ode15s, strict C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs: No constructor arguments. Connect signals at the subsystem ports.
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is -u).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {[3; -4], ob_unary_minus(), []}, ...
%       'name', {'u', 'Unary Minus', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 3);  % -3 and 4
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/unaryminus.html

  if (nargin > 0)
    error ('ob_unary_minus:Usage', 'ob_unary_minus: takes no input arguments');
  endif
  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.15, 0.50);
  [model, g] = ob_builder_block (model, 'Gain', -1, '-u', 0.50, 0.50, u);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.85, 0.50, g);
endfunction
