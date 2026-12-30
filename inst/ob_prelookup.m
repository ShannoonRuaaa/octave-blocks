function model = ob_prelookup (breakpoints = [0 1 2 3])
% OB_PRELOOKUP  Build a Simulink-style Prelookup subsystem.
%   model = ob_prelookup ()
%   model = ob_prelookup (breakpoints)
%
%   Computes the 0-based interval index k (Outport 1) and linear fraction f
%   in [0, 1] (Outport 2) for scalar input u against strictly increasing
%   BREAKPOINTS, with clipping at both ends so k + f lies in [0, M-1]
%   (M = numel(breakpoints)).  Built from ob_lookup_table_1d, C-mapped floor,
%   Gain, and Sum for full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     breakpoints  strictly increasing finite real vector of length >= 2
%                  (default [0 1 2 3])
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is 0-based
%            index k, Outport 2 is fraction f).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope', 'Scope'}, ...
%       'value', {15, ob_prelookup([0 10 20]), [], []}, ...
%       'name', {'u', 'Prelookup', 'k', 'f'}, ...
%       'x', {0.1, 0.5, 0.9, 0.9}, 'y', {0.5, 0.5, 0.3, 0.7});
%     m.edges = [1 1 2 1; 2 1 3 1; 2 2 4 1];
%     result = ob_run (m, 0:1);
%     k = ob_scope_data (result, 3);  % index 1
%     f = ob_scope_data (result, 4);  % fraction 0.5
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/prelookup.html

  if (nargin > 1)
    error ('ob_prelookup:Usage', 'ob_prelookup: supply at most one argument (breakpoints)');
  endif
  if (! isnumeric (breakpoints) || ! isreal (breakpoints) || issparse (breakpoints) ...
      || ! isvector (breakpoints) || numel (breakpoints) < 2 ...
      || ! all (isfinite (breakpoints)) || any (diff (double (breakpoints(:)')) <= 0))
    error ('ob_prelookup:InvalidBreakpoints', ...
           'ob_prelookup: breakpoints must be a strictly increasing finite real vector of length >= 2');
  endif
  bp = double (breakpoints(:)');
  m = numel (bp);

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.08, 0.50);
  [model, pos] = ob_builder_block (model, 'Subsystem', ob_lookup_table_1d (bp, 0:(m - 1)), 'Pos', 0.30, 0.50, u);
  [model, k_raw] = ob_builder_block (model, 'Function', [], 'floor', 0.52, 0.70, pos);
  [model, k] = ob_builder_block (model, 'Saturation', [0, m - 2], 'ClampK', 0.68, 0.70, k_raw);
  [model, neg_k] = ob_builder_block (model, 'Gain', -1, '-k', 0.68, 0.42, k);
  [model, f] = ob_builder_block (model, 'Sum', [], 'Frac', 0.80, 0.30, [pos neg_k]);
  model = ob_builder_block (model, 'Outport', 1, 'k', 0.92, 0.70, k);
  model = ob_builder_block (model, 'Outport', 2, 'f', 0.92, 0.30, f);
endfunction
