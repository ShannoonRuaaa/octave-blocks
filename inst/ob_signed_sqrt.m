function model = ob_signed_sqrt ()
% OB_SIGNED_SQRT  Build a Simulink-style Signed Sqrt subsystem.
%   model = ob_signed_sqrt ()
%
%   Computes sign(u) .* sqrt(abs(u)) element-by-element using C-mapped
%   native Function and Product blocks for full solver, C99 ob_codegen,
%   and ob_accelerate parity.
%
%   Inputs: No constructor arguments. Connect signals at the subsystem ports.
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is sign(u).*sqrt(abs(u))).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {[-9; 16], ob_signed_sqrt(), []}, ...
%       'name', {'u', 'Signed Sqrt', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 3);  % -3 and 4
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/sqrt.html

  if (nargin > 0)
    error ('ob_signed_sqrt:Usage', 'ob_signed_sqrt: takes no input arguments');
  endif
  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.10, 0.50);
  [model, sg] = ob_builder_block (model, 'Function', [], 'sign', 0.36, 0.70, u);
  [model, ab] = ob_builder_block (model, 'Function', [], 'abs', 0.30, 0.30, u);
  [model, sq] = ob_builder_block (model, 'Function', [], 'ob_simulink_sqrt', 0.52, 0.30, ab);
  [model, y] = ob_builder_block (model, 'Function', [], 'times', 0.72, 0.50, [sg sq]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, y);
endfunction
