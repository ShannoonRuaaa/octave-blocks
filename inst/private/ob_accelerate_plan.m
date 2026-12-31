function [plan, compiled] = ob_accelerate_plan (model, options, translations)
  % The accelerator's front end: what ob_accelerate covers, and its plan.
  %
  %   [plan, compiled] = ob_accelerate_plan (model, options, translations)
  %
  % Reject what the exporters or this gateway do not cover before
  % generating or compiling anything, and choose the exporter.  translations
  % (ob_accelerate_translations) marks the Functions without a C mapping
  % that translate_functions may compile to C (plan.translations).  compiled
  % (requested by the engine) holds ob_compile_model's flat, signal_map
  % and paths.  Shared by accelerate = true and accelerate = 'engine' (the
  % same errors, identifiers and texts for both).
  %
  % plan: exporter ('flat' or 'typed'), ids and names (the Function blocks
  % without a C mapping, in flat id order: the host call order), and
  % translations (struct array id, name, expression, inputs, digest).
  persistent mapping
  if (isempty (mapping)), mapping = @ob_c_function; endif
  if (! isstruct (model) || ! isscalar (model) || ! isfield (model, 'blocks') ...
      || ! isstruct (model.blocks) || ! isfield (model.blocks, 'type'))
    error ('octave_blocks:accelerate_argument', 'ob_accelerate: expected a model struct with blocks');
  endif
  if (nargout > 1)
    [flat, signal_map, paths] = ob_compile_model (model);
    compiled = struct ('flat', {flat}, 'signal_map', {signal_map}, 'paths', {paths});
  else
    flat = ob_compile_model (model);
  endif
  types = {flat.blocks.type};
  if (isempty (types))
    unsupported ('the model has no blocks');
  endif
  typed = any (strcmp (types, 'Conditional Subsystem') | strcmp (types, 'Multiple Function') ...
               | strcmp (types, 'Function Output')) ...
          || ob_has_continuous_control (model) || options.zero_crossings;
  plan = struct ('exporter', 'flat', 'ids', zeros (1, 0), 'names', {{}}, ...
                 'translations', struct ('id', {}, 'name', {}, 'expression', {}, ...
                                         'inputs', {}, 'digest', {}));
  if (any (strcmp (options.solver, {'ode1','ode2','ode3','ode5'})) && ! isfield (options,'fixed_step_codegen'))
    unsupported ('set fixed_step_codegen to true to compile %s',options.solver);
  endif
  if (typed)
    plan.exporter = 'typed';
    return;
  endif
  if (any (strcmp (options.solver, {'ode23', 'ode45', 'ode15s'})) && ! (isa (options.reltol, 'double') ...
      && isa (options.abstol, 'double') && isa (options.maxstep, 'double')))
    % ob_run takes the Dormand-Prince path that the C port reproduces only
    % for double settings; otherwise Octave's ode45 runs in their class.
    unsupported ('%s C export needs double reltol, abstol and maxstep', options.solver);
  endif
  % Function blocks without a C mapping (ob_c_function) call Octave.
  ids = find (strcmp (types, 'Function'));
  if (isempty (ids)), return; endif
  counts = accumarray (flat.edges(:,3), 1, [numel(types) 1]);
  for id = ids
    name = flat.blocks(id).name;
    try
      mapping (name, counts(id));
    catch
      if (! ischar (name) || ! isvarname (name))
        unsupported ('Function block %d has no valid function name', id);
      endif
      plan.ids(end+1) = id;
      plan.names{end+1} = name;
      % A translation whose declared inputs match the block's.
      k = find (strcmp ({translations.name}, name), 1);
      if (! isempty (k) && translations(k).ok && translations(k).inputs == counts(id))
        plan.translations(end+1) = struct ('id', id, 'name', name, ...
                                           'expression', translations(k).expression, ...
                                           'inputs', counts(id), 'digest', translations(k).digest);
      endif
    end_try_catch
  endfor
endfunction

function unsupported (varargin)
  error ('octave_blocks:accelerate_unsupported', '%s', ...
         ['ob_accelerate: model is outside the accelerated C subset: ' sprintf(varargin{:})]);
endfunction
