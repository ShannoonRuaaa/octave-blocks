function model = ob_sum_of_elements ()
% OB_SUM_OF_ELEMENTS  Build a Simulink-style Sum of Elements subsystem.
%   model = ob_sum_of_elements ()
%
%   Sums all elements of the input scalar, vector, or matrix into a scalar
%   output using C-mapped vec and sum Function blocks for full solver,
%   C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs: No constructor arguments. Connect signals at the subsystem ports.
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is sum(u(:))).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {[1; 2; 3], ob_sum_of_elements(), []}, ...
%       'name', {'u', 'Sum of Elements', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 3);  % 6
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/sumofelements.html

  if (nargin > 0)
    error ('ob_sum_of_elements:Usage', 'ob_sum_of_elements: takes no input arguments');
  endif
  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.14, 0.50);
  [model, v] = ob_builder_block (model, 'Function', [], 'vec', 0.42, 0.50, u);
  [model, s] = ob_builder_block (model, 'Function', [], 'sum', 0.68, 0.50, v);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, s);
endfunction
