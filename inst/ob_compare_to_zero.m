function model = ob_compare_to_zero (op = '<=')
% OB_COMPARE_TO_ZERO  Build a Simulink-style Compare To Zero subsystem.
%   model = ob_compare_to_zero ()
%   model = ob_compare_to_zero (op)
%
%   Compares the input u against 0 using operator OP ('==', '~=' / '!=',
%   '<', '<=', '>=', or '>') and outputs 1 where the relation holds and 0
%   elsewhere.  Built from ob_compare_to_constant(op, 0) for full solver,
%   C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     op  comparison operator (default '<=')
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is 0/1 result).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {[-1; 0; 2], ob_compare_to_zero('>'), []}, ...
%       'name', {'u', 'Compare To Zero', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 3);  % 0, 0 and 1
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/comparetozero.html

  if (nargin > 1)
    error ('ob_compare_to_zero:Usage', 'ob_compare_to_zero: supply at most one argument (op)');
  endif
  model = ob_compare_to_constant (op, 0);
endfunction
