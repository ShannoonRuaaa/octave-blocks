function model = ob_reciprocal_sqrt ()
% OB_RECIPROCAL_SQRT  Build a Simulink-style Reciprocal Sqrt subsystem.
%   model = ob_reciprocal_sqrt ()
%
%   Computes 1 ./ sqrt(u) element-by-element using C-mapped Simulink adapters
%   and rdivide for full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs: No constructor arguments. Connect signals at the subsystem ports.
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is 1./sqrt(u)).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {[4; 16], ob_reciprocal_sqrt(), []}, ...
%       'name', {'u', 'Reciprocal Sqrt', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 3);  % 0.5 and 0.25
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/sqrt.html

  if (nargin > 0)
    error ('ob_reciprocal_sqrt:Usage', 'ob_reciprocal_sqrt: takes no input arguments');
  endif
  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.12, 0.35);
  [model, one] = ob_builder_block (model, 'Constant', 1, '1', 0.42, 0.72);
  [model, sq] = ob_builder_block (model, 'Function', [], 'ob_simulink_sqrt', 0.42, 0.35, u);
  [model, rc] = ob_builder_block (model, 'Function', [], 'rdivide', 0.68, 0.50, [one sq]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, rc);
endfunction
