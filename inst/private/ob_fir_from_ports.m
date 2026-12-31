function body = ob_fir_from_ports (spec, inputs = {})
  % Build the native filter after the command API has resolved its ports.
  % Standalone blocks and native mode retain explicit dimensions.
  external = strcmpi (spec.source, 'Input port');
  frame = spec.frame;
  taps = spec.taps;
  initial = spec.initial;
  shape = [];
  row_weights = false;
  if (nargin > 1)
    if (numel (inputs) != 1 + external || any (cellfun (@isempty, inputs)))
      error ('ob_simulink:RoutingShape', 'Discrete FIR Filter needs known input dimensions');
    endif
    shape = inputs{1};
    if (spec.framed)
      if (isempty (frame)), frame = shape; endif
      if (! isequal (double (frame(:).'), shape))
        error ('octave_blocks:PortShape', 'FIR FrameSize must match input dimensions');
      endif
      shape = [frame(2) 1];
    endif
    if (external)
      if (all (inputs{2} > 1))
        error ('ob_simulink:InvalidParameter', 'Discrete FIR Filter coefficients must be a vector');
      endif
      taps = zeros (1, prod (inputs{2}));
      row_weights = inputs{2}(2) > 1;
    endif
  elseif (spec.framed && isempty (frame))
    error ('ob_simulink:InvalidParameter', 'Set FrameSize to [samples channels] for frame processing');
  endif
  if (! isscalar (initial))
    n = numel (taps) - 1;
    if (n < 1 || isempty (initial) || ndims (initial) > 2 ...
        || mod (numel (initial), n) != 0 || (! isvector (initial) && rows (initial) != n))
      error ('ob_simulink:InvalidParameter', ...
             'Discrete FIR Filter needs one InitialStates row per delay and one column per channel');
    endif
    initial = num2cell (reshape (initial, n, []).', 1);
    if (! isempty (shape))
      for k = 1:n
        if (isscalar (initial{k}))
          initial{k} = repmat (initial{k}, shape);
        elseif (numel (initial{k}) == prod (shape))
          initial{k} = reshape (initial{k}, shape);
        else
          error ('ob_simulink:InvalidParameter', 'FIR history must match the input channels');
        endif
      endfor
    endif
  elseif (! isempty (shape))
    initial = repmat (initial, shape);
  endif
  body = ob_discrete_fir (taps, spec.period, initial, spec.offset, spec.source, frame);
  if (spec.period > 0 && ob_r2026b ())
    % Simulink publishes zero, not the filtered history, before the first hit.
    hold = find (strcmp ({body.blocks.type}, 'Rate Transition'));
    body.blocks(hold).value = zeros (size (body.blocks(hold).value));
  endif
  if (row_weights)
    % The native selectors consume a column. Normalize once for all taps.
    body.port_shapes{2} = inputs{2};
    edges = find (body.edges(:,1) == 2);
    [body, id] = ob_builder_block (body, 'Function', [], 'vec', .08, .36, 2);
    body.edges(edges,1) = id;
    if (isfield (body, 'sample_times')), body.sample_times(id,:) = 0; endif
  endif
endfunction
