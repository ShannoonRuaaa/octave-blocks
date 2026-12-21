function model = ob_lookup_table_1d (breakpoints, table_data, extrapolate = 'clip')
% OB_LOOKUP_TABLE_1D  Build a Simulink-style 1-D Lookup Table subsystem.
%   model = ob_lookup_table_1d (breakpoints, table_data)
%   model = ob_lookup_table_1d (breakpoints, table_data, extrapolate)
%
%   The returned subsystem realizes a piecewise-linear 1-D lookup table
%   using Constant, Gain, Sum, Saturation and Switch blocks. Each segment starts
%   from its own table value, so errors from earlier segments cannot
%   accumulate at later breakpoints.
%
%   Because the realization uses only native primitives, it automatically
%   supports RK4/ode45/ode15s, exact zero-crossing detection at every
%   breakpoint (via Switch guards), matrix inputs, and strict C99
%   export via ob_codegen without external C runtime helpers.
%
%   EXTRAPOLATE: 'clip' (default, clamp outside [x_1, x_M]) or 'linear'
%   (extend the first and last segment slopes outside the breakpoint range).
%
%   Inputs:
%     breakpoints  x_1 < x_2 < ... < x_M, a finite real vector with M >= 2
%                  strictly increasing values (required)
%     table_data   y_1 ... y_M, a finite real vector with one value per
%                  breakpoint (required)
%     extrapolate  'clip' (default) or 'linear', as described above
%
%   Outputs:
%     model  virtual subsystem model (struct with fields blocks, edges and
%            execution) for the value of a Subsystem block: Inport 1 is u,
%            Outport 1 is f(u), element by element.
%
%   Example:
%     lut = ob_lookup_table_1d ([0 1 2], [0 1 4]);
%     m.blocks = struct ('type', {'Time', 'Subsystem', 'Scope'}, ...
%                        'value', {[], lut, []}, ...
%                        'name', {'t', 'Lookup', 'y'}, ...
%                        'x', {0.2, 0.5, 0.8}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:0.5:3);
%     y = ob_scope_data (result, 3);   % 0, 0.5, 1, 2.5, 4, 4, 4
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/1dlookuptable.html

  if (nargin < 2 || nargin > 3)
    error ('ob_lookup_table_1d: supply breakpoints, table_data[, extrapolate]');
  endif
  if (! isnumeric (breakpoints) || ! isreal (breakpoints) || ! isvector (breakpoints) ...
      || numel (breakpoints) < 2 || any (! isfinite (breakpoints)))
    error ('ob_lookup_table_1d: breakpoints must be a finite real vector with at least 2 points');
  endif
  if (! isnumeric (table_data) || ! isreal (table_data) || ! isvector (table_data) ...
      || numel (table_data) != numel (breakpoints) || any (! isfinite (table_data)))
    error ('ob_lookup_table_1d: table_data must be a finite real vector matching breakpoints length');
  endif
  if (! ischar (extrapolate) || ! any (strcmp (extrapolate, {'clip', 'linear'})))
    error ('ob_lookup_table_1d: extrapolate must be "clip" or "linear"');
  endif

  bp = double (breakpoints(:)');
  td = double (table_data(:)');
  dx = diff (bp);
  if (any (dx <= 0) || any (! isfinite(dx)))
    error ('ob_lookup_table_1d: breakpoints must be strictly increasing');
  endif
  slopes = diff (td) ./ dx;
  if (any (! isfinite(slopes)))
    error ('ob_lookup_table_1d: segment slopes must remain finite');
  endif
  n_seg = numel (dx);

  blocks = struct ('type', {}, 'value', {}, 'name', {}, 'x', {}, 'y', {});
  edges = zeros (0, 4);

  function id = add_block (type, value, name, x, y)
    id = numel (blocks) + 1;
    blocks(id) = struct ('type', type, 'value', value, 'name', name, 'x', x, 'y', y);
  endfunction

  function wire (src, dst, dst_port)
    if (nargin < 3), dst_port = 1; endif
    edges(end + 1, :) = [src 1 dst dst_port];
  endfunction

  id_u = add_block ('Inport', 1, 'u', 0.06, 0.50);
  % Match the shape of u, including at the clipped endpoints.
  zero = add_block ('Gain', 0, 'Shaped zero', 0.16, 0.92);
  wire (id_u, zero);
  clip = strcmp (extrapolate, 'clip');
  for k = 1:numel (bp)
    y = 0.85 - 0.7 * (k-1) / n_seg;
    base = add_block ('Constant', td(k), sprintf ('y%d', k), 0.42, y);
    delta = zero;
    if (k <= n_seg || ! clip)
      % Each branch is evaluated even when its Switch selects another.
      % Bound the operand before subtracting to prevent remote segments
      % overflowing on a finite input in the clipped range.
      lo = bp(k); hi = bp(min(k+1,end));
      if (! clip && k == 1), lo = -realmax (); endif
      if (k > n_seg), hi = realmax (); endif
      bounded = add_block ('Saturation', [lo hi], 'Segment domain', 0.12, y);
      wire (id_u, bounded);
      offset = add_block ('Constant', -bp(k), sprintf ('-x%d', k), 0.13, y);
      shift = add_block ('Sum', [], 'Offset', 0.23, y);
      wire (bounded, shift); wire (offset, shift, 2);
      delta = add_block ('Gain', slopes(min(k,n_seg)), 'Slope', 0.33, y);
      wire (shift, delta);
    endif
    segment = add_block ('Sum', [], 'Local value', 0.54, y);
    wire (base, segment); wire (delta, segment, 2);
    if (k == 1)
      if (! clip), selected = segment; continue; endif
      selected = add_block ('Sum', [], 'Lower clip', 0.55, 0.95);
      wire (base, selected); wire (zero, selected, 2);
    endif
    next = add_block ('Switch', bp(k), sprintf ('Break%d', k), 0.72, y);
    wire (segment, next); wire (id_u, next, 2); wire (selected, next, 3);
    selected = next;
  endfor
  id_out = add_block ('Outport', 1, 'y', 0.92, 0.50);
  wire (selected, id_out);
  model = struct ('blocks', blocks, 'edges', edges, ...
                  'execution', struct ('mode', 'virtual'));
endfunction
