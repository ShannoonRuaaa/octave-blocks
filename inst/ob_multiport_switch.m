function [model, keys] = ob_multiport_switch (n_data_ports = 3, data_port_order = 'One-based contiguous', default_port = 'Last data port', indices = {})
% OB_MULTIPORT_SWITCH  Build a Simulink-style Multiport Switch subsystem.
%   [model, keys] = ob_multiport_switch (n_data_ports, data_port_order,
%                                        default_port, indices)
%
%   [MODEL, KEYS] = OB_MULTIPORT_SWITCH([N[, ORDER[, DEFAULT[, INDICES]]]])
%   routes one of N >= 2 data inputs to the output.  Inport 1 is the
%   control, Inports 2..N+1 are the data inputs and, when DEFAULT is
%   'Additional data port', Inport N+2 is the default data input.
%
%   With ORDER = 'Specify indices', INDICES gives one group of integers per
%   data port (Simulink's DataPortIndices):
%     ob_multiport_switch (3, 'Specify indices', 'additional', {[-3 2], 0, [-1 4]})
%   A control whose truncation toward zero is in group k selects data port
%   k: here -3 and 2 select the first port, 0 the second, -1 and 4 the
%   third.  Rules:
%     - N must equal the number of groups (at least two).  INDICES is a
%       cell vector of groups, or a numeric vector with one index per port.
%     - Each group is a nonempty vector of finite real integers with
%       magnitude below flintmax; negative values and 0 are allowed.
%     - An index may appear only once across all groups: duplicates within
%       a group and overlaps between groups are rejected.
%     - A truncated control that is in no group selects the default port
%       (the last data port, or Inport N+2 with 'Additional data port').
%   INDICES is used only with 'Specify indices'; passing nonempty INDICES
%   with a contiguous ORDER is an error.  Errors in the index groups carry
%   the identifier ob_multiport_switch:InvalidIndices; a non-integer N keeps
%   the identifier of Octave's validateattributes.
%
%   Contiguous ORDER is 'One-based contiguous' (default) or 'Zero-based contiguous'
%   (also 'one-based'/'zero-based', or a logical scalar that is true for
%   zero-based; numbers are rejected).  As in Simulink, a fractional control is truncated toward
%   zero (Simulink warns "Non integer control signal truncated"): control
%   2.7 selects data port 2 and, zero-based, control -0.5 selects data port
%   0.  A control whose truncation is outside the data port range selects
%   the default port: the last data port (DEFAULT = 'Last data port',
%   Simulink's default) or the extra Inport N+2 (DEFAULT = 'Additional data
%   port').
%
%   Data inputs must share one shape (scalar, vector or matrix).  The
%   control is finite and real: a scalar selects one data input, and a
%   control of the data shape selects element-wise, as in Simulink (control
%   [1;3] with data [10;11], [20;21], [30;31] gives [10;31]).  Sample time
%   is inherited.
%   Built from native Switch blocks for ob_run, zero crossings, strict C99
%   ob_codegen and ob_accelerate parity.
%
%   Differences from Simulink: DiagnosticForDefault = 'Error' (the library
%   default) stops a Simulink simulation when the control leaves the data
%   port range; this subsystem always behaves as 'None' and routes the
%   default port. With the model parameter OctaveMultiportDiagnostics set
%   to 'on', the sim command applies DiagnosticForDefault to recorded
%   samples for root and virtual diagrams (doc/SIMULINK_API.md).
%   A NaN control is rejected by ob_run (Switch inputs must be
%   finite).  Inputs = 1 (Index Vector mode) is not
%   supported.
%
%   Inputs (all optional):
%     n_data_ports     number of data inputs N, an integer >= 2 (default 3)
%     data_port_order  ORDER: 'One-based contiguous' (default),
%                      'Zero-based contiguous' or 'Specify indices'
%     default_port     DEFAULT: 'Last data port' (default) or 'Additional
%                      data port' (also 'last' or 'additional')
%     indices          INDICES for 'Specify indices': a cell vector of N
%                      disjoint integer groups, or a numeric vector of N
%                      distinct integers (default {}, none)
%
%   Outputs:
%     model  virtual subsystem model (fields blocks, edges and execution)
%            for the value of a Subsystem block: Inport 1 is the control,
%            Inports 2..N+1 the data inputs, Inport N+2 the default input
%            (with 'Additional data port'), Outport 1 is y.
%     keys   row vector of the truncated control values that select a data
%            port rather than the default port: base + (0:N-1) for a
%            contiguous ORDER (base 1 or 0), or the groups of INDICES
%            concatenated in port order.  sim uses it for its
%            DiagnosticForDefault check.
%
%   Example:
%     % Control t selects 10, 20 or 30 (one-based; 30 outside 1 <= t < 4)
%     m.blocks = struct ( ...
%       'type', {'Time', 'Constant', 'Constant', 'Constant', ...
%                'Subsystem', 'Scope'}, ...
%       'value', {[], 10, 20, 30, ob_multiport_switch(3), []}, ...
%       'name', {'control', 'a', 'b', 'c', 'Switch', 'y'}, ...
%       'x', {0.1, 0.1, 0.1, 0.1, 0.5, 0.9}, ...
%       'y', {0.9, 0.7, 0.5, 0.3, 0.5, 0.5});
%     m.edges = [1 1 5 1; 2 1 5 2; 3 1 5 3; 4 1 5 4; 5 1 6 1];
%     result = ob_run (m, 0:0.5:4);
%     y = ob_scope_data (result, 6)'    % 30 30 10 10 20 20 30 30 30
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/multiportswitch.html

  indexed = ischar (data_port_order) && strcmpi (strtrim (data_port_order), 'Specify indices');
  if (indexed && isnumeric (n_data_ports) && isscalar (n_data_ports) && n_data_ports < 2)
    % The command API passes one data port per DataPortIndices group.
    error ('ob_multiport_switch:InvalidIndices', ...
           'ob_multiport_switch: Specify indices needs at least two data ports, one index group each');
  endif
  validateattributes (n_data_ports, {'numeric'}, {'scalar', 'real', 'finite', 'integer', '>=', 2}, ...
                      'ob_multiport_switch', 'n_data_ports');
  n = double (n_data_ports);
  if (indexed)
    [keys, ports] = port_indices (indices, n);
    base = 1;
  else
    if (! isempty (indices))
      error ('ob_multiport_switch:InvalidIndices', ...
             ['ob_multiport_switch: called with too many inputs. ' ...
              'Nonempty indices apply only to data_port_order ''Specify indices''']);
    endif
    base = port_base (data_port_order);
    if (nargout > 1), keys = base + (0:n-1); endif
  endif
  additional = default_mode (default_port);

  model = ob_builder_block ();
  [model, ctrl] = ob_builder_block (model, 'Inport', 1, 'control', 0.06, 0.92);
  data = zeros (1, n);
  for k = 1:n
    [model, data(k)] = ob_builder_block (model, 'Inport', k + 1, sprintf ('data %d', k - 1 + base), ...
                                         0.06, 0.80 - 0.66 * (k - 1) / max (1, n - 1));
  endfor
  fallback = data(n);
  if (additional)
    [model, fallback] = ob_builder_block (model, 'Inport', n + 2, 'default', 0.06, 0.06);
  endif
  if (indexed)
    model = indexed_switch (model, ctrl, data, fallback, keys, ports);
    return;
  endif
  if (additional)
    % control >= base + n is above the range: route the default port.
    [model, chain] = ob_builder_block (model, 'Switch', base + n, 'above range', 0.30, 0.50, ...
                                       [fallback ctrl data(n)]);
  else
    chain = data(n);
  endif
  % Fold the ports from the top: control >= base + k keeps the upper
  % selection, otherwise data port k (truncation of a positive control).
  for k = n-1:-1:1
    [model, chain] = ob_builder_block (model, 'Switch', base + k, sprintf ('port %d', k - 1 + base), ...
                                       0.30 + 0.45 * (n - k) / n, 0.50, [chain ctrl data(k)]);
  endfor
  % Below the range, also the default port: fix(control) < 1 means
  % control < 1 (one-based); fix(control) < 0 means control <= -1
  % (zero-based), tested as -control >= 1.
  if (base == 1)
    [model, guard] = ob_builder_block (model, 'Switch', 1, 'below range', 0.82, 0.50, [chain ctrl fallback]);
  else
    [model, negated] = ob_builder_block (model, 'Gain', -1, '-control', 0.70, 0.88, ctrl);
    [model, guard] = ob_builder_block (model, 'Switch', 1, 'below range', 0.82, 0.50, [fallback negated chain]);
  endif
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.94, 0.50, guard);
endfunction

function [keys, ports] = port_indices (indices, n)
  if (isnumeric (indices) && isvector (indices)), indices = num2cell (indices); endif
  if (! iscell (indices) || ! isvector (indices) || numel (indices) != n)
    error ('ob_multiport_switch:InvalidIndices', ...
           'ob_multiport_switch: Specify indices requires one group per data port');
  endif
  groups = cell (1, n);
  for k = 1:n
    group = indices{k};
    if (! isnumeric (group) || isempty (group) || ! isvector (group) || ! isreal (group) ...
        || ! all (isfinite (group)) || any (group != fix (group)))
      error ('ob_multiport_switch:InvalidIndices', ...
             'ob_multiport_switch: indices group %d must be a nonempty vector of finite real integers', k);
    endif
    groups{k} = full (double (group(:)'));
    if (any (abs (groups{k}) >= flintmax))
      error ('ob_multiport_switch:InvalidIndices', ...
             'ob_multiport_switch: index magnitude must be less than flintmax');
    endif
  endfor
  keys = [groups{:}];
  if (numel (unique (keys)) != numel (keys))
    error ('ob_multiport_switch:InvalidIndices', ...
           'ob_multiport_switch: indices must be unique across all groups');
  endif
  ports = repelem (1:n, cellfun (@numel, groups));
endfunction

function model = indexed_switch (model, ctrl, data, fallback, keys, ports)
  % Start at truncation zero, then walk outwards in each direction.
  % Negative keys compare -control so -k is included but -k-1 is excluded.
  center = fallback;
  zero = find (keys == 0);
  if (! isempty (zero)), center = data(ports(zero)); endif
  chain = center;
  for direction = [1 -1]
    magnitude = direction * keys;
    % Only entry and exit thresholds can change a selection. A gap of
    % any size needs just one transition back to the fallback.
    positive = magnitude(magnitude > 0);
    boundaries = unique ([1 positive positive+1]);
    [listed, positions] = ismember (boundaries, magnitude);
    targets = repmat (fallback, size (boundaries));
    targets(listed) = data(ports(positions(listed)));
    changes = find (targets != [center targets(1:end-1)]);
    if (isempty (changes)), continue; endif
    input = ctrl;
    if (direction < 0)
      [model, input] = ob_builder_block (model, 'Gain', -1, '-control', 0.20, 0.90, ctrl);
    endif
    for j = changes
      target = targets(j);
      x = 0.25 + 0.30 * (direction < 0) + 0.30 * j / numel (boundaries);
      [model, chain] = ob_builder_block (model, 'Switch', boundaries(j), ...
          sprintf ('index %g', direction * boundaries(j)), x, 0.50, [target input chain]);
    endfor
  endfor
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.94, 0.50, chain);
endfunction

function base = port_base (order)
  % Only a logical scalar is a flag (true = zero-based): the number 1 would
  % read as "one-based" next to Simulink's setting names, so it is rejected.
  if (islogical (order) && isscalar (order))
    base = double (! order);
    return;
  endif
  if (! ischar (order) || ! isrow (order))
    error ('ob_multiport_switch:InvalidOrder', ['ob_multiport_switch: data_port_order must be ' ...
           '''One-based contiguous'', ''Zero-based contiguous'', ''Specify indices'' or a logical scalar']);
  endif
  switch (lower (strtrim (order)))
    case {'one-based contiguous', 'one-based'}, base = 1;
    case {'zero-based contiguous', 'zero-based'}, base = 0;
    otherwise
      error ('ob_multiport_switch:InvalidOrder', ['ob_multiport_switch: data_port_order must be ' ...
             '''One-based contiguous'', ''Zero-based contiguous'' or ''Specify indices''']);
  endswitch
endfunction

function additional = default_mode (port)
  if (! ischar (port) || ! isrow (port))
    error ('ob_multiport_switch:InvalidDefault', ...
           'ob_multiport_switch: default_port must be ''Last data port'' or ''Additional data port''');
  endif
  switch (lower (strtrim (port)))
    case {'last data port', 'last'}, additional = false;
    case {'additional data port', 'additional'}, additional = true;
    otherwise
      error ('ob_multiport_switch:InvalidDefault', ...
             'ob_multiport_switch: default_port must be ''Last data port'' or ''Additional data port''');
  endswitch
endfunction
