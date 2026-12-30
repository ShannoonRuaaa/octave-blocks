function model = ob_lookup_table_2d (bp1, bp2, table_data)
% OB_LOOKUP_TABLE_2D  Build a Simulink-style 2-D Lookup Table subsystem.
%   model = ob_lookup_table_2d (bp1, bp2, table_data)
%
%   Realizes bilinear interpolation with explicit clipping on both axes
%   for two scalar inputs u1 (row breakpoint axis BP1) and u2 (column
%   breakpoint axis BP2), where TABLE_DATA(i, j) is the value at
%   (BP1(i), BP2(j)).  Matches Octave's interp2 (bp2, bp1, table_data,
%   clamp(u2), clamp(u1), 'linear').
%
%   Built from native primitives (ob_lookup_table_1d, Saturation, Gain,
%   Sum, Product, Switch) for full rk4, ode45, ode15s, zero-crossing
%   detection, strict C99 ob_codegen, and ob_accelerate support.
%
%   Inputs:
%     bp1         strictly increasing finite real vector of length M >= 2
%                 (row axis, Inport 1)
%     bp2         strictly increasing finite real vector of length N >= 2
%                 (column axis, Inport 2)
%     table_data  finite real M-by-N matrix where table_data(i, j) corresponds
%                 to (bp1(i), bp2(j))
%
%   Outputs:
%     model  virtual subsystem model (struct with fields blocks, edges and
%            execution) for the value of a Subsystem block: Inport 1 is u1,
%            Inport 2 is u2, Outport 1 is f(u1, u2).
%
%   Example:
%     % Nonsquare 2-by-3 lookup table
%     lut = ob_lookup_table_2d ([0 1], [0 10 20], [1 2 4; 5 8 12]);
%     m.blocks = struct ('type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
%                        'value', {0.5, 15, lut, []}, ...
%                        'name', {'u1', 'u2', 'LUT2D', 'y'}, ...
%                        'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.7, 0.3, 0.5, 0.5});
%     m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 4)   % 6.5
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/2dlookuptable.html

  if (nargin != 3)
    error ('ob_lookup_table_2d:Usage', ...
           'ob_lookup_table_2d: supply bp1, bp2, and table_data');
  endif
  if (! isnumeric (bp1) || ! isreal (bp1) || issparse (bp1) ...
      || ! isvector (bp1) || numel (bp1) < 2 || any (! isfinite (bp1)))
    error ('ob_lookup_table_2d:InvalidBreakpoints', ...
           'ob_lookup_table_2d: bp1 must be a finite real vector with at least 2 points');
  endif
  if (! isnumeric (bp2) || ! isreal (bp2) || issparse (bp2) ...
      || ! isvector (bp2) || numel (bp2) < 2 || any (! isfinite (bp2)))
    error ('ob_lookup_table_2d:InvalidBreakpoints', ...
           'ob_lookup_table_2d: bp2 must be a finite real vector with at least 2 points');
  endif
  bp1 = double (bp1(:)');
  bp2 = double (bp2(:)');
  if (any (diff (bp1) <= 0) || any (! isfinite (diff (bp1))))
    error ('ob_lookup_table_2d:InvalidBreakpoints', ...
           'ob_lookup_table_2d: bp1 must be strictly increasing');
  endif
  if (any (diff (bp2) <= 0) || any (! isfinite (diff (bp2))))
    error ('ob_lookup_table_2d:InvalidBreakpoints', ...
           'ob_lookup_table_2d: bp2 must be strictly increasing');
  endif
  M = numel (bp1);
  N = numel (bp2);
  if (! isnumeric (table_data) || ! isreal (table_data) || issparse (table_data) ...
      || ndims (table_data) != 2 || ! isequal (size (table_data), [M N]) ...
      || any (! isfinite (table_data(:))))
    error ('ob_lookup_table_2d:InvalidTable', ...
           'ob_lookup_table_2d: table_data must be a finite real %d-by-%d matrix', M, N);
  endif
  T = double (table_data);
  dx2 = diff (bp2);

  model = ob_builder_block ();
  [model, u1] = ob_builder_block (model, 'Inport', 1, 'u1', 0.04, 0.70);
  [model, u2] = ob_builder_block (model, 'Inport', 2, 'u2', 0.04, 0.25);

  % Step 1: evaluate N 1-D clipped lookups along bp1 (one per column of table_data).
  col_vals = zeros (1, N);
  for j = 1:N
    y_pos = 0.88 - 0.72 * (j - 1) / max (1, N - 1);
    col_lut = ob_lookup_table_1d (bp1, T(:, j)', 'clip');
    [model, col_vals(j)] = ob_builder_block (model, 'Subsystem', col_lut, ...
                                             sprintf ('Col%d', j), 0.25, y_pos, u1);
  endfor

  % Step 2: interpolate across bp2 with explicit clipping at bp2(1) and bp2(N).
  selected = col_vals(1);
  for k = 1:(N - 1)
    y_pos = 0.85 - 0.70 * (k - 1) / max (1, N - 1);
    [model, u2_clamped] = ob_builder_block (model, 'Saturation', [bp2(k) bp2(k+1)], ...
                                            sprintf ('Dom2_%d', k), 0.42, y_pos, u2);
    [model, neg_x] = ob_builder_block (model, 'Constant', -bp2(k), sprintf ('-bp2_%d', k), 0.42, y_pos - 0.06);
    [model, shift] = ob_builder_block (model, 'Sum', [], sprintf ('Shift2_%d', k), 0.50, y_pos, [u2_clamped neg_x]);
    [model, alpha] = ob_builder_block (model, 'Gain', 1 / dx2(k), sprintf ('Alpha%d', k), 0.58, y_pos, shift);
    [model, neg_vk] = ob_builder_block (model, 'Gain', -1, sprintf ('-v%d', k), 0.50, y_pos + 0.05, col_vals(k));
    [model, dv] = ob_builder_block (model, 'Sum', [], sprintf ('dv%d', k), 0.58, y_pos + 0.05, [col_vals(k+1) neg_vk]);
    [model, interp_delta] = ob_builder_block (model, 'Product', [], sprintf ('a*dv%d', k), 0.66, y_pos, [alpha dv]);
    [model, seg_val] = ob_builder_block (model, 'Sum', [], sprintf ('Seg2_%d', k), 0.74, y_pos, [col_vals(k) interp_delta]);
    [model, next_sel] = ob_builder_block (model, 'Switch', bp2(k), sprintf ('Break2_%d', k), 0.82, y_pos, ...
                                          [seg_val u2 selected]);
    selected = next_sel;
  endfor
  % Upper clip for u2 >= bp2(N): select col_vals(N).
  [model, final_sel] = ob_builder_block (model, 'Switch', bp2(N), 'UpperClip2', 0.90, 0.50, ...
                                         [col_vals(N) u2 selected]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.96, 0.50, final_sel);
endfunction
