function model = ob_product_of_elements (width = 2)
% OB_PRODUCT_OF_ELEMENTS  Build a Simulink-style Product of Elements subsystem.
%   model = ob_product_of_elements ()
%   model = ob_product_of_elements (width)
%
%   Multiplies all elements of a fixed-width column vector input (width-by-1)
%   into a scalar output using native Gain selectors and Product blocks for
%   full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     width  positive integer vector width (default 2)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is prod(u)).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {[2; 3; 4], ob_product_of_elements(3), []}, ...
%       'name', {'u', 'Product of Elements', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 3);  % 24
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/productofelements.html

  if (nargin > 1)
    error ('ob_product_of_elements:Usage', 'ob_product_of_elements: supply at most one argument (width)');
  endif
  if (! isnumeric (width) || ! isreal (width) || issparse (width) ...
      || ! isscalar (width) || ! isfinite (width) || width < 1 || fix (width) != width)
    error ('ob_product_of_elements:InvalidWidth', 'ob_product_of_elements: width must be a positive integer');
  endif
  w = double (width);

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.08, 0.50);
  if (w == 1)
    [model, acc] = ob_builder_block (model, 'Gain', 1, 'Pass', 0.50, 0.50, u);
  else
    e1 = zeros (1, w); e1(1) = 1;
    [model, acc] = ob_builder_block (model, 'Gain', e1, 'u1', 0.25, 0.80, u);
    for k = 2:w
      ek = zeros (1, w); ek(k) = 1;
      yp = 0.80 - 0.60 * (k - 1) / max (1, w - 1);
      [model, uk] = ob_builder_block (model, 'Gain', ek, sprintf ('u%d', k), 0.25, yp, u);
      [model, acc] = ob_builder_block (model, 'Product', [], sprintf ('Mul%d', k), 0.45 + 0.35 * (k - 1) / max (1, w - 1), yp, [acc uk]);
    endfor
  endif
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.92, 0.50, acc);
endfunction
