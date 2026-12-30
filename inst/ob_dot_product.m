function model = ob_dot_product ()
% OB_DOT_PRODUCT  Build a Simulink-style Dot Product subsystem.
%   model = ob_dot_product ()
%
%   Computes the real inner product sum(u1(:) .* u2(:)) of two equal-sized
%   real vector inputs.  Built from native Product and C-mapped vec/sum
%   Function blocks for full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs: No constructor arguments. Connect signals at the subsystem ports.
%
%   Outputs:
%     model  virtual subsystem model (Inports 1 and 2 are u1 and u2,
%            Outport 1 is scalar dot(u1, u2)).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {[1; 2; 3], [4; 5; 6], ob_dot_product(), []}, ...
%       'name', {'u1', 'u2', 'Dot Product', 'y'}, ...
%       'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.3, 0.7, 0.5, 0.5});
%     m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 4);  % 32
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/dotproduct.html

  if (nargin > 0)
    error ('ob_dot_product:Usage', 'ob_dot_product: takes no input arguments');
  endif
  model = ob_builder_block ();
  [model, u1] = ob_builder_block (model, 'Inport', 1, 'u1', 0.10, 0.65);
  [model, u2] = ob_builder_block (model, 'Inport', 2, 'u2', 0.10, 0.35);
  [model, p] = ob_builder_block (model, 'Function', [], 'times', 0.36, 0.50, [u1 u2]);
  [model, v] = ob_builder_block (model, 'Function', [], 'vec', 0.56, 0.50, p);
  [model, s] = ob_builder_block (model, 'Function', [], 'sum', 0.74, 0.50, v);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, s);
endfunction
