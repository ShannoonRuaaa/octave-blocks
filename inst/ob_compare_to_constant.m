function model = ob_compare_to_constant (op = '<=', const_val = 3)
% OB_COMPARE_TO_CONSTANT  Build a Simulink-style Compare To Constant subsystem.
%   model = ob_compare_to_constant ()
%   model = ob_compare_to_constant (op)
%   model = ob_compare_to_constant (op, const_val)
%
%   Compares the input u against a constant CONST_VAL using operator OP
%   ('==', '~=' / '!=', '<', '<=', '>=', or '>') and outputs 1 where the
%   relation holds and 0 elsewhere.  Built from native Constant and
%   ob_relational_operator for full solver, C99, and ob_accelerate parity.
%
%   Inputs (optional):
%     op         comparison operator (default '<=')
%     const_val  finite real scalar or array constant (default 3)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is 0/1 result).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Time', 'Subsystem', 'Scope'}, ...
%       'value', {[], ob_compare_to_constant('>', 2), []}, ...
%       'name', {'t', 'Compare To Constant', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:4);
%     y = ob_scope_data (result, 3);  % 0, 0, 0, 1, 1
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/comparetoconstant.html

  if (nargin > 2)
    error ('ob_compare_to_constant:Usage', ...
           'ob_compare_to_constant: supply at most two arguments (op, const_val)');
  endif
  if (! isnumeric (const_val) || ! isreal (const_val) || issparse (const_val) ...
      || isempty (const_val) || ! all (isfinite (const_val(:))))
    error ('ob_compare_to_constant:InvalidConstant', ...
           'ob_compare_to_constant: const_val must be a nonempty finite real array');
  endif

  rel = ob_relational_operator (op);
  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.12, 0.65);
  [model, c] = ob_builder_block (model, 'Constant', double (const_val), 'Const', 0.12, 0.30);
  [model, cmp] = ob_builder_block (model, 'Subsystem', rel, 'Compare', 0.52, 0.50, [u c]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.88, 0.50, cmp);
endfunction
