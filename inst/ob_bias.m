function model = ob_bias (bias = 0)
% OB_BIAS  Build a Simulink-style Bias subsystem.
%   model = ob_bias ()
%   model = ob_bias (bias)
%
%   Adds a finite real scalar offset BIAS to every element of the input
%   signal while preserving scalar, vector, and matrix shapes.  Built from
%   native Constant and Sum blocks for full rk4, ode45, ode15s, strict C99
%   ob_codegen, and ob_accelerate support.
%
%   Inputs (optional):
%     bias  finite real scalar offset added to every input element (default 0)
%
%   Outputs:
%     model  virtual subsystem model (struct with fields blocks, edges and
%            execution) for the value of a Subsystem block: Inport 1 is u,
%            Outport 1 is u + bias.
%
%   Example:
%     % Add -1.5 to every element of a 2-by-2 matrix
%     b = ob_bias (-1.5);
%     m.blocks = struct ('type', {'Constant', 'Subsystem', 'Scope'}, ...
%                        'value', {[1 2; 3 4], b, []}, ...
%                        'name', {'u', 'Bias', 'y'}, ...
%                        'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 3);
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/bias.html

  if (nargin > 1)
    error ('ob_bias:Usage', 'ob_bias: supply at most one argument (bias)');
  endif
  if (! isnumeric (bias) || ! isreal (bias) || issparse (bias) ...
      || ! isscalar (bias) || ! isfinite (bias))
    error ('ob_bias:InvalidBias', 'ob_bias: bias must be a finite real scalar');
  endif

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.15, 0.60);
  [model, c] = ob_builder_block (model, 'Constant', double (bias), 'Bias', 0.15, 0.30);
  [model, s] = ob_builder_block (model, 'Sum', [], 'Add', 0.55, 0.50, [u c]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.88, 0.50, s);
endfunction
