function options = ob_execution_options (model, check_body = true)
  % A child model declares how its enclosing Subsystem may execute.
  count = sum (strcmp ({model.blocks.type}, 'Outport'));
  options = struct ('mode', 'virtual', 'states', 'held', 'outputs', 'held', ...
                    'initial_outputs', {repmat({0}, 1, count)}, 'initial_control', 0, ...
                    'control', 'sampled');
  if (isfield (model, 'execution'))
    supplied = model.execution;
    if (! isstruct (supplied) || ! isscalar (supplied) ...
        || any (! ismember (fieldnames(supplied), fieldnames(options))))
      error ('ob_execution_options: execution must be a scalar struct with supported fields');
    endif
    for field = fieldnames (supplied)'
      options.(field{1}) = supplied.(field{1});
    endfor
  endif
  options.mode = ob_execution_mode (model);
  if (! ischar (options.control) || ! any (strcmp (options.control, {'sampled','continuous'})))
    error ('ob_execution_options: control must be sampled or continuous');
  endif
  if (ob_is_resettable_mode(options.mode) && !strcmp(options.control,'sampled'))
    error ('ob_execution_options: resettable subsystems currently require sampled reset');
  endif
  if (strcmp (options.mode, 'virtual'))
    % Conditional output contracts do not constrain a virtual interface.
    options.states = options.outputs = 'held';
    options.initial_outputs = repmat ({0}, 1, count);
    options.initial_control = 0;
    options.control = 'sampled';
    return;
  endif
  if (! ischar (options.states) || ! any (strcmp (options.states, {'held','reset'})))
    error ('ob_execution_options: states and outputs must be held or reset');
  endif
  % outputs is one policy for every numbered Outport, or a cell with one
  % policy per Outport in port order (Simulink's per-Outport
  % OutputWhenDisabled).  The value is kept as given so it round-trips.
  if (iscell (options.outputs))
    if (numel (options.outputs) != count ...
        || ! all (cellfun (@(p) ischar (p) && any (strcmp (p, {'held','reset'})), options.outputs)))
      error ('ob_execution_options: outputs must be held or reset, or a cell with one held/reset per numbered Outport');
    endif
    options.outputs = reshape (options.outputs, 1, []);
  elseif (! ischar (options.outputs) || ! any (strcmp (options.outputs, {'held','reset'})))
    error ('ob_execution_options: states and outputs must be held or reset');
  endif
  if (! any (strcmp (options.mode, {'virtual','enabled'})) ...
      && ! ob_is_combined_mode (options.mode) ...
      && (! strcmp (options.states, 'held') || ! all (strcmp (options.outputs, 'held'))))
    error ('ob_execution_options: triggered subsystems require held states and outputs');
  endif
  if (! iscell (options.initial_outputs) || numel (options.initial_outputs) != count)
    error ('ob_execution_options: initial_outputs needs one cell per numbered Outport');
  endif
  options.initial_outputs = options.initial_outputs(:)';
  for port = 1:count
    value = options.initial_outputs{port};
    if (! isnumeric (value) || ! isreal (value) || isempty (value) ...
        || ndims (value) > 2 || any (! isfinite (value(:))))
      error ('ob_execution_options: initial output %d must be a finite real numeric matrix', port);
    endif
    options.initial_outputs{port} = full (double (value));
  endfor
  % initial_control is the prior trigger value (its sign matters), or
  % 'compatibility': Simulink's default InitialTriggerSignalState, under
  % which the first evaluation records the sample without triggering.
  if (ischar (options.initial_control))
    if (! strcmp (options.initial_control, 'compatibility'))
      error ('ob_execution_options: initial_control must be a finite real scalar or ''compatibility''');
    endif
    if (ob_is_resettable_mode (options.mode))
      error ('ob_execution_options: initial_control ''compatibility'' applies to trigger modes, not resettable subsystems');
    endif
  else
    if (! isnumeric (options.initial_control) || ! isreal (options.initial_control) ...
        || ! isscalar (options.initial_control) || ! isfinite (options.initial_control))
      error ('ob_execution_options: initial_control must be a finite real scalar or ''compatibility''');
    endif
    options.initial_control = double (options.initial_control);
  endif
  if (check_body && ! strcmp (options.mode, 'virtual'))
    require_body (model, strcmp (options.mode, 'enabled'), ob_is_resettable_mode (options.mode));
  endif
endfunction

function require_body (model, continuous, resettable)
  if (! continuous && any (ismember ({model.blocks.type}, {'Integrator', 'Limited Integrator'})))
    if (resettable), error ('ob_execution_options: resettable bodies require discrete blocks'); endif
    error ('ob_execution_options: triggered bodies require discrete blocks; continuous Integrator is not supported');
  endif
  rates = ob_sample_times (model);
  if (! continuous && ! resettable && any (rates(:) != 0))
    error ('ob_execution_options: blocks inside a triggered body must inherit its execution clock');
  endif
  for id = reshape (find (strcmp ({model.blocks.type}, 'Subsystem')), 1, [])
    child = model.blocks(id).value;
    mode = ob_execution_mode (child);
    child_options = ob_execution_options (child, false);
    if (resettable && (ob_is_combined_mode (mode) || ! strcmp (child_options.control, 'sampled')))
      error ('ob_execution_options: resettable bodies require sampled descendants with a single control port');
    endif
    if (! continuous && strcmp (child_options.control, 'continuous'))
      error ('ob_execution_options: continuous controls cannot execute inside a triggered body');
    endif
    % A nested trigger has its own event clock even under a resettable
    % ancestor. Descendants must inherit that clock throughout its body.
    follows_parent = any (strcmp (mode, {'virtual','enabled'}));
    require_body (child, continuous && follows_parent, ...
                  (resettable && follows_parent) || ((continuous || resettable) && ob_is_resettable_mode (mode)));
  endfor
endfunction
