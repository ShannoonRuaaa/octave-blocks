function model = ob_assignment (indices = 1, output_length = 2)
% OB_ASSIGNMENT  Build a Simulink-style Assignment subsystem for fixed indices.
%   model = ob_assignment (indices, output_length)
%
%   Replaces elements at one-based fixed INDICES of Inport 1 (Y0, an
%   OUTPUT_LENGTH-by-1 column vector) with the elements of Inport 2 (U, a
%   numel(INDICES)-by-1 vector or scalar).  Built from native Gain and Sum
%   blocks for full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     indices        unique 1-based positive integer indices in 1..output_length (default 1)
%     output_length  positive integer length of Y0 (default max(2, max(indices)))
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is Y0, Inport 2 is U, Outport 1 is Y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {[1; 2; 3], [10; 30], ob_assignment([1 3], 3), []}, ...
%       'name', {'Y0', 'U', 'Assignment', 'y'}, ...
%       'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.3, 0.7, 0.5, 0.5});
%     m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 4);  % 10, 2 and 30
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/assignment.html

  if (nargin > 2)
    error ('ob_assignment:Usage', 'ob_assignment: supply at most two arguments (indices, output_length)');
  endif
  if (! isnumeric (indices) || ! isreal (indices) || issparse (indices) ...
      || ! isvector (indices) || isempty (indices) || ! all (isfinite (indices)) ...
      || any (indices < 1) || any (fix (indices) != indices))
    error ('ob_assignment:InvalidIndices', 'ob_assignment: indices must be a nonempty vector of positive integers');
  endif
  idx = double (indices(:)');
  if (numel (unique (idx)) != numel (idx))
    error ('ob_assignment:DuplicateIndices', 'ob_assignment: indices must be unique');
  endif
  if (nargin < 2)
    output_length = max (2, max (idx));
  endif
  if (! isnumeric (output_length) || ! isreal (output_length) || issparse (output_length) ...
      || ! isscalar (output_length) || ! isfinite (output_length) ...
      || output_length < 1 || fix (output_length) != output_length)
    error ('ob_assignment:InvalidLength', 'ob_assignment: output_length must be a positive integer');
  endif
  L = double (output_length);
  if (any (idx > L))
    error ('ob_assignment:IndexOutOfRange', 'ob_assignment: indices exceed output_length (%d)', L);
  endif

  M_keep = eye (L);
  M_keep(idx, :) = 0;
  M_put = zeros (L, numel (idx));
  for k = 1:numel (idx)
    M_put(idx(k), k) = 1;
  endfor

  model = ob_builder_block ();
  [model, y0] = ob_builder_block (model, 'Inport', 1, 'Y0', 0.10, 0.70);
  [model, u]  = ob_builder_block (model, 'Inport', 2, 'U',  0.10, 0.30);
  [model, kept] = ob_builder_block (model, 'Gain', M_keep, 'Keep', 0.42, 0.70, y0);
  [model, ins]  = ob_builder_block (model, 'Gain', M_put,  'Put',  0.42, 0.30, u);
  [model, y]    = ob_builder_block (model, 'Sum', [], 'Assign', 0.72, 0.50, [kept ins]);
  model = ob_builder_block (model, 'Outport', 1, 'Y', 0.90, 0.50, y);
endfunction
