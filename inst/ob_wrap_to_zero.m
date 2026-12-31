function model = ob_wrap_to_zero (threshold = 1)
% OB_WRAP_TO_ZERO  Build a Simulink-style Wrap To Zero subsystem.
%   model = ob_wrap_to_zero ()
%   model = ob_wrap_to_zero (threshold)
%
%   Outputs u when u <= THRESHOLD and 0 when u > THRESHOLD, element-by-element.
%   Built from native Constant, Gain, ob_compare_to_constant, and Switch
%   blocks for full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     threshold  finite real scalar threshold (default 1)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is wrapped y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Time', 'Subsystem', 'Scope'}, ...
%       'value', {[], ob_wrap_to_zero(2), []}, ...
%       'name', {'t', 'Wrap To Zero', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:4);
%     y = ob_scope_data (result, 3);  % 0, 1, 2, 0, 0
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/wraptozero.html

  if (nargin > 1)
    error ('ob_wrap_to_zero:Usage', 'ob_wrap_to_zero: supply at most one argument (threshold)');
  endif
  if (! isnumeric (threshold) || ! isreal (threshold) || issparse (threshold) ...
      || ! isscalar (threshold) || ! isfinite (threshold))
    error ('ob_wrap_to_zero:InvalidThreshold', 'ob_wrap_to_zero: threshold must be a finite real scalar');
  endif

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.10, 0.60);
  [model, ok] = ob_builder_block (model, 'Subsystem', ob_compare_to_constant ('<=', double (threshold)), 'Leq', 0.40, 0.50, u);
  [model, z] = ob_builder_block (model, 'Gain', 0, '0*u', 0.36, 0.22, u);
  [model, c0] = ob_builder_block (model, 'Constant', 0, '0', 0.36, 0.08);
  [model, zero_sig] = ob_builder_block (model, 'Sum', [], 'Zero', 0.52, 0.16, [z c0]);
  [model, sw] = ob_builder_block (model, 'Switch', 0.5, 'Wrap', 0.72, 0.50, [u ok zero_sig]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, sw);
endfunction
