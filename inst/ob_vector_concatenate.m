function model = ob_vector_concatenate (widths = [1 1])
% OB_VECTOR_CONCATENATE  Build a Simulink-style Vector Concatenate subsystem.
%   model = ob_vector_concatenate ()
%   model = ob_vector_concatenate (widths)
%
%   Concatenates N = numel(WIDTHS) scalar or column-vector inputs into a
%   single column vector of length sum(WIDTHS).  Delegates to ob_mux for
%   native Gain/Sum lowering and full solver, C99, and ob_accelerate parity.
%
%   Inputs (optional):
%     widths  nonempty vector of positive integer input widths (default [1 1])
%
%   Outputs:
%     model  virtual subsystem model (Inports 1..N are inputs, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {1, [2; 3], ob_vector_concatenate([1 2]), []}, ...
%       'name', {'u1', 'u2', 'Vector Concatenate', 'y'}, ...
%       'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.3, 0.7, 0.5, 0.5});
%     m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 4);  % 1, 2 and 3
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/vectorconcatenate.html

  if (nargin > 1)
    error ('ob_vector_concatenate:Usage', ...
           'ob_vector_concatenate: supply at most one argument (widths)');
  endif
  if (! isnumeric (widths) || ! isreal (widths) || issparse (widths) ...
      || ! isvector (widths) || isempty (widths) || ! all (isfinite (widths)) ...
      || any (widths < 1) || any (fix (widths) != widths))
    error ('ob_vector_concatenate:InvalidWidths', ...
           'ob_vector_concatenate: widths must be a nonempty vector of positive integers');
  endif
  model = ob_mux (double (widths(:)'));
endfunction
