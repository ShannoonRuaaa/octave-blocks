function model = ob_selector (indices, input_width = [], orientation = 'column')
% OB_SELECTOR  Build a Simulink-style Selector subsystem for fixed vector indices.
%   model = ob_selector (indices)
%   model = ob_selector (indices, input_width)
%   model = ob_selector (indices, input_width, orientation)
%
%   Extracts, reorders, and repeats channels from a vector signal using
%   one-based fixed indices.  Because the column and scalar forms use only a
%   native Gain matrix, they automatically support rk4, ode45, ode15s, strict
%   C99 ob_codegen, and ob_accelerate.  Dynamic index ports are not supported.
%
%   Inputs:
%     indices      nonempty finite real vector of one-based integer indices
%                  (required; each index must be >= 1 and <= input_width)
%     input_width  positive integer input vector length M (default [],
%                  meaning max(indices))
%     orientation  'column' (default; M-by-1 input -> K-by-1 output, or
%                  scalar when K = 1) or 'row' (1-by-M or M-by-1 input ->
%                  1-by-K output, or scalar when K = 1)
%
%   Outputs:
%     model  virtual subsystem model (struct with fields blocks, edges and
%            execution) for the value of a Subsystem block: Inport 1 is the
%            input vector u, Outport 1 is the selected output y.
%
%   Example:
%     % Select [u(3); u(1); u(3)] from a 3-element column vector
%     sel = ob_selector ([3 1 3], 3);
%     m.blocks = struct ('type', {'Constant', 'Subsystem', 'Scope'}, ...
%                        'value', {[10; 20; 30], sel, []}, ...
%                        'name', {'u', 'Selector', 'y'}, ...
%                        'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 3)   % [30 10 30] at each sample
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/selector.html

  if (nargin < 1 || nargin > 3)
    error ('ob_selector:Usage', 'ob_selector: supply indices[, input_width, orientation]');
  endif
  if (! isnumeric (indices) || ! isreal (indices) || issparse (indices) ...
      || isempty (indices) || ! isvector (indices) ...
      || any (! isfinite (indices)) || any (indices != fix (indices)) || any (indices < 1))
    error ('ob_selector:InvalidIndex', ...
           'ob_selector: indices must be a nonempty vector of positive one-based integers');
  endif
  idx = double (indices(:)');
  if (isempty (input_width))
    m = max (idx);
  else
    if (! isnumeric (input_width) || ! isreal (input_width) || ! isscalar (input_width) ...
        || ! isfinite (input_width) || input_width != fix (input_width) || input_width < 1)
      error ('ob_selector:InvalidWidth', ...
             'ob_selector: input_width must be a positive integer');
    endif
    m = double (input_width);
    if (any (idx > m))
      error ('ob_selector:InvalidIndex', ...
             'ob_selector: index %d exceeds input_width (%d)', max (idx), m);
    endif
  endif
  if (! ischar (orientation) || ! any (strcmp (orientation, {'column', 'row'})))
    error ('ob_selector:InvalidOrientation', ...
           'ob_selector: orientation must be ''column'' or ''row''');
  endif

  identity = eye (m);
  selector_matrix = identity(idx, :);

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.10, 0.50);
  if (strcmp (orientation, 'row'))
    [model, u_col] = ob_builder_block (model, 'Function', [], 'vec', 0.30, 0.50, u);
    [model, g] = ob_builder_block (model, 'Gain', selector_matrix, 'Select', 0.52, 0.50, u_col);
    if (numel (idx) > 1)
      [model, out_sig] = ob_builder_block (model, 'Function', [], 'transpose', 0.74, 0.50, g);
    else
      out_sig = g;
    endif
  else
    [model, out_sig] = ob_builder_block (model, 'Gain', selector_matrix, 'Select', 0.50, 0.50, u);
  endif
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, out_sig);
endfunction
