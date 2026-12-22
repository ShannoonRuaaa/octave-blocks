function [edges, rates, inputs] = ob_validate_model (model, complete = false, depth = 0)
  if (depth > 32), error ("ob_validate_model: subsystem nesting exceeds 32 levels"); endif
  if (! isstruct (model) || ! isscalar (model) ...
      || ! isfield (model, "blocks") || ! isfield (model, "edges") ...
      || ! isstruct (model.blocks))
    error ("ob_validate_model: expected a model with blocks and edges");
  endif
  if (! all (isfield (model.blocks, {"type", "value", "name", "x", "y"})))
    error ("ob_validate_model: blocks need type, value, name, x, and y fields");
  endif
  n = numel (model.blocks);
  edges = ob_edges (model);
  if (any (edges(:, [1 3])(:) > n))
    error ("ob_validate_model: connections must use valid block indices");
  endif
  % A duplicate canonical wire necessarily repeats a destination port.
  % Legacy two-column wires receive distinct port numbers during conversion.
  conflict = false;
  if (rows (edges) > 1 && columns (model.edges) == 4)
    dest = sortrows (edges(:, [3 4]));
    conflict = any (all (dest(2:end,:) == dest(1:end-1,:), 2));
  endif
  if ((conflict || columns (model.edges) == 2) ...
      && rows (unique (model.edges, "rows")) != rows (model.edges))
    error ("ob_validate_model: duplicate connections are not allowed");
  endif
  if (conflict)
    error ("ob_validate_model: each input port can have only one connection");
  endif
  input_counts = output_counts = minimums = zeros (1, n);
  for id = 1:n
    block = model.blocks(id);
    if (isfield (block, 'algebraic_initial') && ! isempty (block.algebraic_initial))
      guess = block.algebraic_initial;
      if (! isa (guess, 'double') || ! isreal (guess) || issparse (guess) ...
          || ndims (guess) > 2 || any (! isfinite (guess(:))))
        error ('ob_validate_model: %s algebraic_initial must be a finite real full double matrix', ob_block_label (model.blocks, id));
      endif
    endif
    if (! ischar (block.type) || rows (block.type) != 1 ...
        || ! ischar (block.name) || rows (block.name) > 1 ...
        || ! isnumeric (block.x) || ! isscalar (block.x) ...
        || ! isreal (block.x) || ! isfinite (block.x) ...
        || ! isnumeric (block.y) || ! isscalar (block.y) ...
        || ! isreal (block.y) || ! isfinite (block.y))
      error ("ob_validate_model: %s has invalid text or coordinates", ob_block_label (model.blocks, id));
    endif
    if (strcmp (block.type, "Subsystem"))
      try
        ob_validate_model (block.value, complete, depth + 1);
      catch err
        error ("ob_validate_model: subsystem %d (%s): %s", id, block.name, err.message);
      end_try_catch
    endif
    if (any (strcmp (block.type, {'Transport Delay', 'Limited Integrator'})))
      try
        ob_block_parameters (block);
      catch err
        error ("ob_validate_model: %s: %s", ob_block_label (model.blocks, id), err.message);
      end_try_catch
    endif
    try
      [input_counts(id), output_counts(id), minimums(id)] = ob_block_ports (block);
    catch err
      % The port query already validates the Function output count.
      if (strcmp (block.type, 'Function')), rethrow (err); endif
      error ("ob_validate_model: %s has unknown type '%s'", ob_block_label (model.blocks, id), block.type);
    end_try_catch
    if (strcmp (block.type, "Function") && ! isvarname (block.name))
      error ("ob_validate_model: %s needs a valid Octave function name", ob_block_label (model.blocks, id));
    endif
    if (any (strcmp (block.type, {"Constant", "Gain", "Step", "Unit Delay", ...
                                 "Integrator", "Discrete Integrator", "Rate Transition", "Inport", "Outport", ...
                                 "Saturation", "Dead Zone", "Switch"})))
      value = block.value;
      if (! isnumeric (value) || isempty (value) || ! isreal (value) ...
          || any (! isfinite (value(:))))
        error ("ob_validate_model: %s needs a nonempty finite real numeric value", ob_block_label (model.blocks, id));
      endif
      if (strcmp (block.type, "Step") && (! isvector (value) || numel (value) != 3))
        error ("ob_validate_model: %s value must be [time initial final]", ob_block_label (model.blocks, id));
      endif
      if (any (strcmp (block.type, {"Saturation", "Dead Zone"})) ...
          && (! isvector (value) || numel (value) != 2 || value(1) > value(2)))
        error ("ob_validate_model: %s value must be ordered [lower upper] limits", ob_block_label (model.blocks, id));
      endif
      if (strcmp (block.type, "Switch") && ! isscalar (value))
        error ("ob_validate_model: %s threshold must be a finite real scalar", ob_block_label (model.blocks, id));
      endif
      if (any (strcmp (block.type, {"Inport", "Outport"})) ...
          && (! isscalar (value) || value < 1 || value != fix (value)))
        error ("ob_validate_model: %s port number must be a positive integer", ob_block_label (model.blocks, id));
      endif
    endif
    if (any (strcmp (block.type, {"Goto", "From"})))
      tag = block.value;
      if (! ischar (tag) || rows (tag) != 1 || isempty (strtrim (tag)))
        error ("octave_blocks:InvalidGotoTag", ...
               "ob_validate_model: %s needs a nonempty tag string", ob_block_label (model.blocks, id));
      endif
    endif
  endfor
  for type = {"Inport", "Outport"}
    ids = find (strcmp ({model.blocks.type}, type{1}));
    numbers = sort ([model.blocks(ids).value]);
    if (! isequal (numbers(:)', 1:numel (ids)))
      error ("ob_validate_model: %s numbers must be unique and contiguous from 1", type{1});
    endif
  endfor
  % Local Goto/From tags are scoped strictly to the current diagram level.
  goto_ids = find (strcmp ({model.blocks.type}, "Goto"));
  goto_tags = cell (1, numel (goto_ids));
  for k = 1:numel (goto_ids)
    tag = model.blocks(goto_ids(k)).value;
    if (any (strcmp (goto_tags(1:k-1), tag)))
      error ("octave_blocks:DuplicateGotoTag", ...
             "ob_validate_model: duplicate local Goto tag '%s' on %s", ...
             tag, ob_block_label (model.blocks, goto_ids(k)));
    endif
    goto_tags{k} = tag;
  endfor
  from_ids = find (strcmp ({model.blocks.type}, "From"));
  for k = 1:numel (from_ids)
    tag = model.blocks(from_ids(k)).value;
    if (! any (strcmp (goto_tags, tag)))
      error ("octave_blocks:MissingGotoTag", ...
             "ob_validate_model: %s references missing local Goto tag '%s'", ...
             ob_block_label (model.blocks, from_ids(k)), tag);
    endif
  endfor
  % Find the first connection, in row order, to a missing port. Indexing the
  % row vectors by a column gives a row, so (:) keeps the comparison per row.
  out_bad = edges(:, 2) > output_counts(edges(:, 1))(:);
  in_bad = edges(:, 4) > input_counts(edges(:, 3))(:);
  k = find (out_bad | in_bad, 1);
  if (! isempty (k))
    if (out_bad(k))
      error ("ob_validate_model: %s output port %d does not exist", ob_block_label (model.blocks, edges(k, 1)), edges(k, 2));
    else
      error ("ob_validate_model: %s input port %d does not exist", ob_block_label (model.blocks, edges(k, 3)), edges(k, 4));
    endif
  endif
  if (n > 0 && complete)
    % Input ports are positive integers and unique per block, so a block's
    % ports are exactly 1:count when it has no wires or its largest port is
    % count. Screen all blocks at once, then report the first failing block.
    wired = top_port = zeros (1, n);
    if (! isempty (edges))
      in_targets = double (edges(:, 3));
      wired = accumarray (in_targets, 1, [n 1])';
      top_port = accumarray (in_targets, double (edges(:, 4)), [n 1], @max)';
    endif
    bad = find (wired < minimums | (wired > 0 & top_port != wired), 1);
    if (! isempty (bad))
      id = bad;
      ports = sort (edges(edges(:, 3) == id, 4))';
      count = numel (ports);
      % Name the first input port without a wire.
      missing = find (! ismember (1:max ([minimums(id) ports]), ports), 1);
      error (["ob_validate_model: %s has %d inputs; expected %g to %g with contiguous ports " ...
              "(input port %d is not connected)"], ob_block_label (model.blocks, id), count, ...
             minimums(id), input_counts(id), missing);
    endif
  endif
  rates = ob_sample_times (model);
  if (isfield (model, 'port_shapes'))
    shapes = model.port_shapes;
    if (! iscell (shapes) || ! isvector (shapes) || numel (shapes) > sum (strcmp ({model.blocks.type}, 'Inport')))
      error ('ob_validate_model: port_shapes must be a cell vector indexed by Inport number');
    endif
    for k = 1:numel (shapes)
      if (! isempty (shapes{k}))
        validateattributes (shapes{k}, {'numeric'}, {'size', [1 2], 'real', 'finite', 'positive', 'integer'}, ...
                            'ob_validate_model', 'port_shapes');
      endif
    endfor
  endif
  ob_execution_options (model);
  if (depth == 0)
    inputs = ob_model_inputs (model, complete);
  elseif (isfield (model, 'inputs') && ! isempty (model.inputs))
    error ('ob_validate_model: input datasets belong to the root model, not a subsystem');
  endif
endfunction
