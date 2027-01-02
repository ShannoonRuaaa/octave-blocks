function varargout = ob_simulink (command, varargin)
  % OB_SIMULINK  Simulink-style programmatic modelling commands.
  %   ob_simulink (COMMAND, ARG1, ARG2, ...)
  %   [OUT1, ...] = ob_simulink (COMMAND, ARG1, ARG2, ...)
  %
  %   Implements new_system, load_system, open_system, save_system,
  %   close_system, bdclose, bdIsLoaded, add_block, delete_block, add_line,
  %   delete_line, set_param, get_param, find_system and sim on top of
  %   Octave Blocks models.  Run ob_simulink_setup () (after pkg load
  %   octave-blocks; in a source checkout, ob_setup ('simulink') does it)
  %   to put the package's simulink folder on the path and call these
  %   commands by their Simulink names.  Without it, call them through
  %   ob_simulink, e.g. ob_simulink ('new_system', 'demo').
  %
  %   Inputs:
  %     COMMAND  one of the command names above, or an Octave Blocks
  %              extra: 'get_model' ([model, config, options] behind a
  %              loaded system), 'list' (cell of loaded system names),
  %              'linmod' ([A,B,C,D] for a loaded system, optional x,u),
  %              'dataset' (rebuild a Dataset-like struct whose function
  %              handles were removed, from its Name and Elements fields),
  %              'library_paths' (cell of the simulink/... paths add_block
  %              accepts) or 'library_block' ([block, params] =
  %              ob_simulink ('library_block', path, name, 'Param', value,
  %              ...): the realized block add_block would create, for
  %              insertion into another model).
  %     ARG1, ARG2, ...  the arguments of that command, as documented in
  %              its help (help add_block, help sim, ...).
  %
  %   Outputs:
  %     OUT1, ...  the outputs of that command (for example the path from
  %              add_block, or the simulation output struct from sim).
  %
  %   Errors carry ob_simulink:* identifiers (NotFound, NameInUse,
  %   InvalidName, UnknownParameter, InvalidParameter, UnsupportedBlock,
  %   UnsupportedSolver, UnsavedChanges, Usage, ...); see SIMULINK_API.md.
  %
  %   Example:
  %     ob_simulink_setup ();
  %     new_system ('demo');
  %     add_block ('simulink/Sources/Sine Wave', 'demo/Sine');
  %     add_block ('simulink/Continuous/Integrator', 'demo/Int');
  %     add_block ('simulink/Sinks/Out1', 'demo/Out1');
  %     add_line ('demo', 'Sine/1', 'Int/1');
  %     add_line ('demo', 'Int/1', 'Out1/1');
  %     set_param ('demo', 'StopTime', '5');
  %     out = sim ('demo');  plot (out.tout, out.yout);
  %     % the same calls without the wrappers:
  %     out = ob_simulink ('sim', 'demo', 'StopTime', '2');
  %     ob_simulink ('bdclose', 'demo');
  %
  %   With set_param (name, 'SaveFormat', 'Dataset'), out.yout (root
  %   Outports) and out.logsout (Scopes) are Dataset-like structs:
  %     out.yout.numElements, out.yout.getElementNames ()
  %     e = out.yout.getElement (1);    % or getElement ('name'), get (1)
  %     plot (e.Values.Time, e.Values.Data);
  %   Each element has Name, PropagatedName, BlockPath, PortType, PortIndex
  %   and Values (Name, Time, Data, IsTimeFirst, Length).
  %
  %   Before opening systems, ob_simulink ('compatibility', 'R2026b')
  %   selects the optional session-wide block and solver behavior.
  %   Use 'native' to restore defaults or omit the value to query it.
  %   Systems live in a session registry keyed by name.  See SIMULINK_API.md
  %   for the supported library blocks, parameters and differences.
  % Catalog operations never need to load the open model registry.
  persistent catalog profile presets
  if (! ischar (command)), error ('ob_simulink:Usage', 'ob_simulink: command must be a name'); endif
  if (any (strcmp (command, {'library_paths', 'library_block', 'register_preset', 'clear_presets'})))
    if (isempty (presets)), presets = struct ('path', {}, 'source', {}, 'args', {}); endif
    switch (command)
      case 'clear_presets'
        presets = [];
      case 'register_preset'
        if (numel (varargin) < 2 || mod (numel (varargin), 2) ...
            || ! ischar (varargin{1}) || isempty (regexp (varargin{1}, '^User/[^/]+/[^/]+$', 'once')) ...
            || any (strcmp (varargin{1}, {presets.path})) ...
            || ! ischar (varargin{2}) || ! any (strcmp (varargin{2}, library_paths ())))
          error ('ob_simulink:Usage', 'Expected a unique User/Category/Name, source path and parameter pairs');
        endif
        library_insert (varargin{2}, 'Preview', varargin{3:end});
        presets(end+1) = struct ('path', varargin{1}, 'source', varargin{2}, 'args', {varargin(3:end)});
      case 'library_paths'
        mode = ob_r2026b ();
        if (isempty (catalog) || profile != mode)
          catalog = library_paths ();
          % Built-in aliases are command syntax. Only library paths can be inserted.
          catalog = catalog(strncmp (catalog, 'simulink/', 9));
          % Virtual bus elements are resolved from named lines by add_block.
          % The standalone editor cannot construct those two blocks.
          bus = regexp (catalog, '/Bus (Creator|Selector)$', 'once');
          catalog = catalog(cellfun (@isempty, bus));
          profile = mode;
        endif
        varargout{1} = [catalog {presets.path}];
      case 'library_block'
        if (! isempty (presets) && ! isempty (varargin) && ischar (varargin{1}))
          id = find (strcmp (varargin{1}, {presets.path}), 1);
          if (! isempty (id))
            if (numel (varargin) < 2 || isempty (varargin{2}))
              varargin{2} = regexprep (varargin{1}, '^.*/', '');
            endif
            varargin = [{presets(id).source, varargin{2}} presets(id).args varargin(3:end)];
          endif
        endif
        [varargout{1:max(1, nargout)}] = library_insert (varargin{:});
    endswitch
    return;
  endif
  % The root object lives for the Octave session, even when the path is
  % rescanned during an accelerator build. No figure is created.
  registry = '__octave_blocks_open_systems__';
  systems = upgrade_systems (getappdata (0, registry));
  varargout = {};
  switch (command)
    case 'compatibility'
      if (! isempty (varargin))
        if (numel (varargin) != 1 || ! ischar (varargin{1}) ...
            || ! any (strcmpi (varargin{1}, {'native', 'R2026b'})))
          error ('ob_simulink:InvalidParameter', 'Expected native or R2026b');
        endif
        enabled = strcmpi (varargin{1}, 'R2026b');
        if (! isempty (systems) && enabled != ob_r2026b ())
          error ('ob_simulink:Usage', 'Close open systems before changing compatibility');
        endif
        setappdata (0, '__octave_blocks_r2026b__', enabled);
      endif
      if (ob_r2026b ()), varargout = {'R2026b'};
      else varargout = {'native'}; endif
    case 'start_simulink'
      setappdata (0, '__octave_blocks_simulink_started__', true);
    case 'isSimulinkStarted'
      started = getappdata (0, '__octave_blocks_simulink_started__');
      varargout{1} = (! isempty (started) && logical (started)) || ! isempty (systems);
    case 'slCharacterEncoding'
      enc = getappdata (0, '__octave_blocks_encoding__');
      if (isempty (enc)), enc = 'UTF-8'; endif
      if (! isempty (varargin))
        if (! ischar (varargin{1}) || isempty (varargin{1}))
          error ('ob_simulink:InvalidParameter', 'slCharacterEncoding: encoding must be a nonempty string');
        endif
        enc = varargin{1};
        setappdata (0, '__octave_blocks_encoding__', enc);
      endif
      varargout{1} = enc;
    case 'new_system'
      name = system_name (varargin{1});
      if (! isempty (find_entry (systems, name)))
        error ('ob_simulink:NameInUse', 'new_system: a system named ''%s'' is already loaded', name);
      endif
      bd_type = 'model';
      if (numel (varargin) >= 2 && ischar (varargin{2}))
        if (any (strcmpi (varargin{2}, {'model', 'library', 'subsystem'})))
          bd_type = lower (varargin{2});
        else
          error ('ob_simulink:InvalidParameter', 'new_system: type must be ''Model'', ''Library'', or ''Subsystem''');
        endif
      endif
      systems(end+1) = new_entry (name, empty_model (), default_params (), '', bd_type);
      setappdata (0, '__octave_blocks_simulink_started__', true);
      set_current_system (name);
      if (nargout > 0), varargout{1} = name; endif
    case {'load_system', 'load_template'}
      file = varargin{1};
      [folder, name, extension] = fileparts (file);
      if (isempty (extension)), file = [file '.mat']; extension = '.mat'; endif
      if (any (strcmpi (extension, {'.slx', '.mdl'})))
        error ('ob_simulink:UnsupportedFile', 'load_system: Simulink .slx/.mdl files are not supported; use an Octave Blocks .mat model');
      endif
      index = find_entry (systems, name);
      if (isempty (index))
        if (! exist (file, 'file')) && exist ([name '.mat'], 'file'), file = [name '.mat']; endif
        [model, config, options] = ob_load_model (file);
        params = params_from_settings (default_params (), config, options);
        [model, params] = stored_params (model, params);
        model = restore_ports (model);
        % Saved From Workspace blocks are root Inports; store the placeholder.
        for id = from_workspace_ids (model), model.blocks(id).type = 'Constant'; model.blocks(id).value = 0; endfor
        if (strcmp (command, 'load_template')), file = ''; endif
        systems(end+1) = new_entry (name, model, params, file, 'model');
      endif
      setappdata (0, '__octave_blocks_simulink_started__', true);
      set_current_system (name);
      if (nargout > 0), varargout{1} = name; endif
    case 'open_system'
      index = require_entry (systems, varargin{1});
      % A model still being wired opens; sim reports what is missing.
      model = realize_entry (systems(index), false, true, true);
      [config, options] = run_settings (systems(index).params, model);
      [model, options] = prepare_solver (model, options, systems(index).params.ZeroCrossControl);
      try
        % Workspace data for From Workspace and ExternalInput, when defined.
        model = external_inputs (model, systems(index).params, config, varargin{1});
      catch
        % Allow editing a model before its workspace inputs are defined.
      end_try_catch
      model.simulink_params = systems(index).params;
      model.simulink_params.NativeSnapshot = struct ('config', config, 'options', options);
      varargout{1} = octave_blocks (model);
      if (nargout == 0), varargout = {}; endif
    case 'close_system'
      if (isempty (varargin)), error ('ob_simulink:Usage', 'close_system: name the system to close'); endif
      parts = split_path (varargin{1});
      name = root_name (varargin{1});
      index = find_entry (systems, name);
      % A block path only closes that block's window; the system stays loaded.
      if (isempty (index) || numel (parts) > 1), return; endif
      if (numel (varargin) > 1)
        option = varargin{2};
        if (ischar (option) && ! any (strcmpi (option, {'0', '1', 'on', 'off', 'true', 'false'})))
          systems(index) = save_entry (systems(index), option);
        elseif (is_true (option))
          systems(index) = save_entry (systems(index), systems(index).file);
        endif
      elseif (systems(index).dirty)
        % Like Simulink, a modified system is never discarded silently.
        error ('ob_simulink:UnsavedChanges', ['close_system: Unable to close the model ''%s'' because it has been changed. ' ...
                'To save changes, use close_system(''%s'',1). To discard changes, use close_system(''%s'',0).'], ...
               name, name, name);
      endif
      systems(index) = [];
    case 'bdclose'
      if (isempty (varargin) || strcmp (varargin{1}, 'all'))
        systems = systems([]);
      else
        index = find_entry (systems, root_name (varargin{1}));
        if (! isempty (index)), systems(index) = []; endif
      endif
    case 'template_snapshot'
      % Export a copy without redirecting subsequent saves or clearing dirty.
      index = require_entry (systems, varargin{1});
      save_entry (systems(index), varargin{2});
    case 'save_system'
      index = require_entry (systems, varargin{1});
      file = systems(index).file;
      if (numel (varargin) > 1), file = varargin{2}; endif
      if (isempty (file)), file = [systems(index).name '.mat']; endif
      systems(index) = save_entry (systems(index), file);
      if (nargout > 0), varargout{1} = file; endif
    case 'bdIsLoaded'
      varargout{1} = ! isempty (find_entry (systems, system_name (varargin{1})));
    case 'bdIsDirty'
      idx = require_entry (systems, varargin{1});
      varargout{1} = logical (systems(idx).dirty);
    case 'bdIsLibrary'
      idx = require_entry (systems, varargin{1});
      varargout{1} = strcmp (systems(idx).bd_type, 'library');
    case 'bdIsSubsystem'
      idx = require_entry (systems, varargin{1});
      varargout{1} = strcmp (systems(idx).bd_type, 'subsystem');
    case 'bdroot'
      if (isempty (varargin))
        cur = get_current_system (systems);
        if (isempty (cur)), varargout{1} = ''; else varargout{1} = root_name (cur); endif
      elseif (isnumeric (varargin{1}))
        hs = varargin{1};
        out_h = zeros (size (hs));
        for k = 1:numel (hs)
          p = path_from_arg (systems, hs(k));
          out_h(k) = get_block_handle (systems, root_name (p));
        endfor
        varargout{1} = out_h;
      else
        p = path_from_arg (systems, varargin{1});
        if (iscell (p))
          varargout{1} = cellfun (@root_name, p, 'UniformOutput', false);
        else
          varargout{1} = root_name (p);
        endif
      endif
    case 'gcs'
      varargout{1} = get_current_system (systems);
    case 'gcb'
      varargout{1} = get_current_block (systems);
    case 'gcbh'
      cur = get_current_block (systems);
      if (isempty (cur)), varargout{1} = -1;
      else varargout{1} = get_block_handle (systems, cur); endif
    case 'getSimulinkBlockHandle'
      varargout{1} = get_block_handle (systems, varargin{1});
    case 'getfullname'
      varargout{1} = path_from_arg (systems, varargin{1});
    case 'allBlockDiagrams'
      varargout{1} = all_block_diagrams (systems, varargin{:});
    case 'slIsFileChangedOnDisk'
      idx = require_entry (systems, varargin{1});
      f = systems(idx).file;
      if (isempty (f) || ! exist (f, 'file'))
        varargout{1} = false;
      else
        [info, err] = stat (f);
        varargout{1} = (err == 0) && (info.mtime > systems(idx).file_mtime + 1e-6);
      endif
    case 'add_block'
      try
        [systems, path] = add_block (systems, varargin{:});
      catch err
        rethrow (identified (err));
      end_try_catch
      systems = mark_dirty (systems, path);
      set_current_block (path);
      if (nargout > 0), varargout{1} = path; endif
    case 'delete_block'
      p = path_from_arg (systems, varargin{1});
      systems = delete_block (systems, p);
      systems = mark_dirty (systems, p);
    case 'add_line'
      systems = edit_line (systems, true, varargin{:});
      systems = mark_dirty (systems, varargin{1});
      if (nargout > 0), varargout{1} = [varargin{1} ':' varargin{2} '->' varargin{3}]; endif
    case 'delete_line'
      systems = edit_line (systems, false, varargin{:});
      systems = mark_dirty (systems, varargin{1});
    case 'set_param'
      p = path_from_arg (systems, varargin{1});
      try
        systems = set_param (systems, p, varargin{2:end});
      catch err
        rethrow (identified (err));
      end_try_catch
    case 'get_param'
      p = path_from_arg (systems, varargin{1});
      varargout{1} = get_param (systems, p, varargin{2});
    case 'add_param'
      p = path_from_arg (systems, varargin{1});
      systems = add_user_param (systems, p, varargin{2:end});
    case 'delete_param'
      p = path_from_arg (systems, varargin{1});
      systems = delete_user_param (systems, p, varargin{2:end});
    case 'replace_block'
      [systems, replaced] = replace_blocks (systems, varargin{:});
      if (nargout > 0), varargout{1} = replaced; endif
    case 'addterms'
      systems = add_terms (systems, path_from_arg (systems, varargin{1}));
    case 'connectBlocks'
      systems = connect_blocks (systems, varargin{:});
    case 'deleteContents'
      systems = delete_contents (systems, path_from_arg (systems, varargin{1}));
    case 'createSubsystem'
      [systems, sub_path] = create_subsystem (systems, varargin{:});
      if (nargout > 0), varargout{1} = sub_path; endif
    case 'expandSubsystem'
      systems = expand_subsystem (systems, path_from_arg (systems, varargin{1}));
    case 'find_system'
      varargout{1} = find_system (systems, varargin{:});
    case 'findBlocks'
      varargout{1} = find_blocks (systems, varargin{:});
    case 'findBlocksOfType'
      varargout{1} = find_blocks_of_type (systems, varargin{:});
    case 'arrangeSystem'
      systems = arrange_system (systems, path_from_arg (systems, varargin{1}));
    case 'getExecutionOrder'
      varargout{1} = get_execution_order (systems, path_from_arg (systems, varargin{1}));
    case 'getSampleTimes'
      varargout{1} = get_sample_times (systems, path_from_arg (systems, varargin{1}));
    case 'MDLInfo'
      varargout{1} = mdl_info (varargin{1});
    case 'attachConfigSet'
      systems = attach_config_set (systems, varargin{:});
    case 'detachConfigSet'
      [systems, cs] = detach_config_set (systems, varargin{:});
      if (nargout > 0), varargout{1} = cs; endif
    case 'getActiveConfigSet'
      varargout{1} = get_active_config_set (systems, varargin{1});
    case 'setActiveConfigSet'
      systems = set_active_config_set (systems, varargin{1}, varargin{2});
    case 'getConfigSet'
      varargout{1} = get_config_set (systems, varargin{1}, varargin{2});
    case 'getConfigSets'
      varargout{1} = get_config_sets (systems, varargin{1});
    case 'sim'
      if (! isempty (varargin) && (isa (varargin{1}, 'Simulink.SimulationInput') ...
          || (isstruct (varargin{1}) && isfield (varargin{1}, 'ModelName') && isfield (varargin{1}, 'BlockParameters'))))
        varargout{1} = simulate_input_array (systems, varargin{:});
      else
        try
          [varargout{1:max(1, nargout)}] = simulate (systems, nargout, varargin{:});
        catch err
          rethrow (identified (err));
        end_try_catch
      endif
    case 'parsim'
      varargout{1} = simulate_input_array (systems, varargin{:});
    case 'getAlgebraicLoops'
      varargout{1} = get_algebraic_loops (systems, path_from_arg (systems, varargin{1}));
    case 'getInitialState'
      varargout{1} = get_initial_state (systems, path_from_arg (systems, varargin{1}));
    case 'getChecksum'
      varargout{1} = get_model_checksum (systems, path_from_arg (systems, varargin{1}), false);
    case 'getSubSystemChecksum'
      varargout{1} = get_model_checksum (systems, path_from_arg (systems, varargin{1}), true);
    case {'buildRapidAcceleratorTarget', 'slbuild'}
      varargout{1} = build_accel_target (systems, path_from_arg (systems, varargin{1}), varargin{2:end});
    case 'linmod'
      index = require_entry (systems, varargin{1});
      graph = ob_linmod_model (realize_entry (systems(index)));
      args = varargin(2:end);
      method = 'linmod';
      if (! isempty (args) && ischar (args{end}) && strcmpi (args{end}, 'v5'))
        method = 'v5'; args(end) = [];
      endif
      if (numel (args) > 2), error ('ob_simulink:Usage', 'linmod expects model, optional states and inputs, and optional v5'); endif
      args(end+1:2) = {[]};
      sys = ob_linearize (graph, args{:}, 'Method', method);
      varargout = {sys.A, sys.B, sys.C, sys.D};
    case 'dlinmod'
      [varargout{1:max(1, nargout)}] = dlinmod_system (systems, varargin{:});
    case {'trim', 'findop'}
      [varargout{1:max(1, nargout)}] = findop_system (systems, command, varargin{:});
    case 'get_model'
      % Octave Blocks model and run settings behind a loaded system.
      index = require_entry (systems, varargin{1});
      % The model holds the workspace data that sim would load (ExternalInput,
      % From Workspace) and counts its sample times as sim does.
      [varargout{1:3}] = executable_model (systems(index), varargin{1});
    case 'list'
      varargout{1} = {systems.name};
    case 'dataset'
      % Rebuild a Dataset-like struct (with its access functions) from one
      % whose handles were removed, e.g. to save it in a MAT file.
      ds = varargin{1};
      if (! isstruct (ds) || ! isscalar (ds) || ! all (isfield (ds, {'Name', 'Elements'})))
        error ('ob_simulink:Usage', 'ob_simulink: dataset needs a struct with Name and Elements fields');
      endif
      varargout{1} = dataset_struct (ds.Name, ds.Elements);
    case 'dataset_element'
      % Target of a Dataset's getElement/get handles: a public entry point,
      % so the handles still resolve after clear functions or save/load.
      varargout{1} = dataset_lookup (varargin{:});
    otherwise
      error ('ob_simulink:Usage', 'ob_simulink: unknown command ''%s''', command);
  endswitch
  % Commit successful edits only. A simulation or query may have invoked
  % another command, so never overwrite its live edits with our snapshot.
  if (any (strcmp (command, {'new_system', 'load_system', 'load_template', 'close_system', ...
      'bdclose', 'save_system', 'add_block', 'delete_block', 'add_line', ...
      'delete_line', 'set_param', 'add_param', 'delete_param', 'replace_block', ...
      'addterms', 'connectBlocks', 'deleteContents', 'createSubsystem', ...
      'expandSubsystem', 'arrangeSystem', 'attachConfigSet', 'detachConfigSet', ...
      'setActiveConfigSet'})))
    if (! isempty (systems))
      setappdata (0, registry, systems);
    elseif (isappdata (0, registry))
      rmappdata (0, registry);
    endif
  endif
endfunction

%% ---------------------------------------------------------------- registry

function systems = upgrade_systems (systems)
  if (isempty (systems))
    systems = struct ('name', {}, 'model', {}, 'params', {}, 'file', {}, 'dirty', {}, ...
                      'bd_type', {}, 'file_mtime', {}, 'user_params', {}, ...
                      'config_sets', {}, 'active_config', {});
    return;
  endif
  for k = 1:numel (systems)
    if (! isfield (systems, 'bd_type') || isempty (systems(k).bd_type)), systems(k).bd_type = 'model'; endif
    if (! isfield (systems, 'file_mtime') || isempty (systems(k).file_mtime)), systems(k).file_mtime = 0; endif
    if (! isfield (systems, 'user_params') || ! isstruct (systems(k).user_params)), systems(k).user_params = struct (); endif
    if (! isfield (systems, 'config_sets') || isempty (systems(k).config_sets))
      systems(k).config_sets = {make_config_set('Configuration', systems(k).params)};
    endif
    if (! isfield (systems, 'active_config') || isempty (systems(k).active_config))
      systems(k).active_config = 'Configuration';
    endif
  endfor
endfunction

function entry = new_entry (name, model, params, file, bd_type = 'model')
  mtime = 0;
  if (! isempty (file) && exist (file, 'file'))
    [st, err] = stat (file);
    if (err == 0), mtime = st.mtime; endif
  endif
  entry = struct ('name', name, 'model', model, 'params', params, 'file', file, ...
                  'dirty', false, 'bd_type', bd_type, 'file_mtime', mtime, ...
                  'user_params', struct (), 'config_sets', {{make_config_set('Configuration', params)}}, ...
                  'active_config', 'Configuration');
endfunction

function systems = mark_dirty (systems, path)
  % Any modifying command marks its system dirty until save_system.
  if (iscell (path))
    for k = 1:numel (path), systems = mark_dirty (systems, path{k}); endfor
    return;
  endif
  index = find_entry (systems, root_name (path));
  if (! isempty (index)), systems(index).dirty = true; endif
endfunction

function model = empty_model ()
  model.blocks = struct ('type', {}, 'value', {}, 'name', {}, 'x', {}, 'y', {});
  model.edges = zeros (0, 4);
endfunction

function params = default_params ()
  % Simulink configuration defaults; AbsTol, MaxStep and FixedStep 'auto'.
  % SaveFormat defaults to 'Array', as in Octave Blocks 0.2, although
  % Simulink defaults to 'Dataset'; 'Dataset' gives Dataset-like structs
  % (dataset_struct) because Simulink.SimulationData objects do not exist.
  % OctaveMultiportDiagnostics (Octave Blocks only) opts in to Multiport
  % Switch DiagnosticForDefault checks; 1.x routes silently by default.
  params = struct ('StartTime', '0.0', 'StopTime', '10.0', 'Solver', 'VariableStepAuto', ...
                   'FixedStep', 'auto', 'RelTol', '1e-3', 'AbsTol', 'auto', ...
                   'MaxStep', 'auto', 'ZeroCrossControl', 'UseLocalSettings', ...
                   'OutputOption', 'RefineOutputTimes', 'OutputTimes', '[]', ...
                   'SaveFormat', 'Array', 'ReturnWorkspaceOutputs', 'on', 'SimulationMode', 'normal', ...
                   'LoadExternalInput', 'off', 'ExternalInput', '[t, u]', ...
                   'UnconnectedInputMsg', 'warning', 'OctaveMultiportDiagnostics', 'off');
endfunction

function params = normalize_param (params, field)
  % Enumerated model parameters stored in one spelling.
  switch (field)
    case 'SimulationMode', params.SimulationMode = simulation_mode (params.SimulationMode);
    case 'UnconnectedInputMsg'
      choice = lower (strtrim (params.UnconnectedInputMsg));
      if (! any (strcmp (choice, {'none', 'warning', 'error'})))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: UnconnectedInputMsg must be none, warning or error');
      endif
      params.UnconnectedInputMsg = choice;
    case 'OctaveMultiportDiagnostics'
      params.OctaveMultiportDiagnostics = lower (strtrim (params.OctaveMultiportDiagnostics));
  endswitch
endfunction

function [model, params] = stored_params (model, params)
  % Model parameters that the solver settings cannot hold are saved in the
  % model struct's simulink_params field (save_entry).  Files without it,
  % including every file saved by 1.0, keep the defaults.
  if (! isfield (model, 'simulink_params')), return; endif
  stored = model.simulink_params;
  model = rmfield (model, 'simulink_params');
  if (! isstruct (stored) || ! isscalar (stored)), return; endif
  % Restore the expressions without evaluating workspace code on load.
  for key = fieldnames (params)'
    name = key{1};
    if (! strcmp (name, 'OctaveMultiportDiagnostics') && isfield (stored, name) ...
        && ischar (stored.(name)) && rows (stored.(name)) <= 1)
      params.(name) = stored.(name);
    endif
  endfor
  if (isfield (stored, 'OctaveMultiportDiagnostics') ...
      && ischar (stored.OctaveMultiportDiagnostics) ...
      && any (strcmpi (strtrim (stored.OctaveMultiportDiagnostics), {'on', 'off'})))
    params.OctaveMultiportDiagnostics = stored.OctaveMultiportDiagnostics;
    params = normalize_param (params, 'OctaveMultiportDiagnostics');
  endif
endfunction

function params = params_from_settings (params, config, options)
  params.StartTime = num2str (config(1), 17); params.StopTime = num2str (config(2), 17);
  params.FixedStep = num2str (config(3), 17);
  solvers = struct ('rk4', 'ode4', 'ode23', 'ode23', 'ode45', 'ode45', 'ode15s', 'ode15s');
  if (ob_r2026b () && fixed_solver (options.solver) && ! strcmp (options.solver,'rk4'))
    params.Solver = options.solver;
  else
    params.Solver = solvers.(options.solver);
  endif
  params.RelTol = num2str (options.reltol, 17); params.AbsTol = num2str (options.abstol, 17);
  if (isfinite (options.maxstep)), params.MaxStep = num2str (options.maxstep, 17); endif
  if (options.zero_crossings), params.ZeroCrossControl = 'EnableAll';
  else params.ZeroCrossControl = 'DisableAll'; endif
  % Saved accelerate settings come back as Accelerator mode (Rapid
  % Accelerator runs the same accelerator, so it is not kept apart).  The
  % generated Octave loop (accelerate 'octave', 1.1.0) has no
  % SimulationMode: its results are the interpreter's, so it comes back as
  % Normal mode.  The precompiled engine ('engine', 1.1.0) comes back as
  % Accelerator mode, which runs the per-model accelerator ('auto').
  if (isfield (options, 'accelerate') && ! isequal (options.accelerate, false) ...
      && ! isequal (options.accelerate, 'octave'))
    params.SimulationMode = 'accelerator';
  endif
endfunction

function index = find_entry (systems, name)
  index = find (strcmp ({systems.name}, name), 1);
endfunction

function index = require_entry (systems, name)
  name = root_name (name);
  index = find_entry (systems, name);
  if (isempty (index))
    error ('ob_simulink:NotFound', 'ob_simulink: system ''%s'' is not loaded; use new_system or load_system', name);
  endif
endfunction

function name = system_name (name)
  if (! ischar (name) || isempty (name) || rows (name) != 1 || ! isvarname (name))
    error ('ob_simulink:InvalidName', 'ob_simulink: system names must be valid identifiers');
  endif
endfunction

function name = root_name (path)
  if (! ischar (path) || isempty (path)), error ('ob_simulink:Usage', 'ob_simulink: expected a system or block path'); endif
  parts = split_path (path); name = parts{1};
endfunction

function entry = save_entry (entry, file)
  if (isempty (file)), file = [entry.name '.mat']; endif
  [folder, unused, extension] = fileparts (file);
  if (isempty (extension)), file = [file '.mat'];
  elseif (! strcmpi (extension, '.mat'))
    error ('ob_simulink:UnsupportedFile', 'save_system: only Octave Blocks .mat files can be written');
  endif
  % An InitialOutput naming a variable that is not defined yet does not
  % prevent saving (Simulink evaluates it only when compiling), nor does an
  % automatic Rate Transition input rate that cannot be inferred yet.
  model = realize_entry (entry, false);
  [config, options] = run_settings (entry.params, model);
  [model, options] = prepare_solver (model, options, entry.params.ZeroCrossControl);
  if (ob_r2026b () && has_activation (model))
    % A diagram that sim refuses can be saved, but not run from the file.
    try
      quiet = entry;
      quiet.params.UnconnectedInputMsg = 'none';
      realize_entry (quiet);
      if (has_for_each (model))
        error ('ob_simulink:RoutingShape', 'The input widths of a For Each Subsystem depend on data that are not in the model');
      endif
    catch err
      model = block_execution (model, err.message);
    end_try_catch
  endif
  % MaxStep 'auto' stays 'auto': the bound for unprotected transfers
  % follows StopTime and is recomputed whenever the model runs.
  if (strcmpi (entry.params.MaxStep, 'auto')), options.maxstep = Inf; endif
  % Native settings are a numeric snapshot. Preserve command API names,
  % workspace expressions and automatic settings separately.
  model.simulink_params = entry.params;
  ob_save_model (file, model, config, options);
  entry.file = file;
  entry.dirty = false;
  [st, err] = stat (file);
  if (err == 0), entry.file_mtime = st.mtime; endif
endfunction

%% ---------------------------------------------------------------- paths

function parts = split_path (path)
  % Simulink escapes a literal slash in a name as '//'.
  % Every command splits paths several times, so avoid strsplit's option
  % parsing. No two separators are adjacent once '//' is replaced.
  marker = char (1);
  text = strrep (path, '//', marker);
  if (! ischar (text) || rows (text) != 1)
    parts = strrep (strsplit (text, '/'), marker, '/');   % reports bad paths
    return;
  endif
  slashes = find (text == '/');
  if (isempty (slashes))
    parts = {text};
  else
    first = [1, slashes + 1]; last = [slashes - 1, numel(text)];
    parts = cell (1, numel (first));
    for k = 1:numel (first), parts{k} = text(first(k):last(k)); endfor
  endif
  if (any (text == marker)), parts = strrep (parts, marker, '/'); endif
endfunction

function [index, levels, id] = resolve (systems, path)
  % levels: numeric subsystem path of the diagram holding the block;
  % id: block index, or [] when PATH names a system or subsystem diagram.
  parts = split_path (path);
  index = require_entry (systems, parts{1});
  model = systems(index).model;
  levels = []; id = [];
  for k = 2:numel (parts)
    diagram = ob_model_at (model, levels);
    found = find (strcmp (display_names (diagram), parts{k}), 1);
    if (isempty (found))
      error ('ob_simulink:NotFound', 'ob_simulink: block ''%s'' does not exist', path);
    endif
    if (k < numel (parts))
      if (! strcmp (diagram.blocks(found).type, 'Subsystem') || is_masked (diagram.blocks(found)))
        error ('ob_simulink:NotFound', 'ob_simulink: ''%s'' is not an editable subsystem', strjoin (parts(1:k), '/'));
      endif
      levels(end+1) = found;
    else
      id = found;
    endif
  endfor
endfunction

function [index, levels] = resolve_diagram (systems, path)
  [index, levels, id] = resolve (systems, path);
  if (! isempty (id))
    model = ob_model_at (systems(index).model, levels);
    if (! strcmp (model.blocks(id).type, 'Subsystem') || is_masked (model.blocks(id)))
      error ('ob_simulink:NotFound', 'ob_simulink: ''%s'' is not a system or editable subsystem', path);
    endif
    levels(end+1) = id;
  endif
endfunction

function yes = is_masked (block)
  % Subsystems realized from a library block (Transfer Fcn, PID, ...) are
  % opaque, like masked Simulink blocks.
  yes = isfield (block, 'simulink') && isstruct (block.simulink) ...
        && ! isempty (block.simulink) && ! strcmp (meta_kind (block.simulink), 'SubSystem');
endfunction

%% ---------------------------------------------------------------- library

function meta = library_block (source)
  % Map a Simulink library path to block metadata: the BlockType and
  % MaskType Simulink R2026b reports, the realization Kind and the default
  % dialog parameters (Simulink names and values; see
  % simulink-api-reference.json).  Paths must name a block that exists in
  % Simulink, or be 'built-in/<BlockType>'.  Whitespace runs, including the
  % newlines inside Simulink library names, compare as one space.
  path = regexprep (strtrim (source), '\s+', ' ');
  P = @(varargin) struct (varargin{:});
  block_type = ''; mask_type = '';
  % Native mode has its own Vector Concatenate at these two paths.
  native = ! ob_r2026b () && any (strcmp (path, {'simulink/Signal Routing/Vector Concatenate', 'built-in/Concatenate'}));
  if (! native && any (strcmp (path, profile_paths ())))
    if (! ob_r2026b ())
      error ('ob_simulink:UnsupportedBlock', 'add_block: library block ''%s'' is not supported by Octave Blocks in native mode', source);
    endif
    meta = profile_block (path);
    return;
  endif
  switch (path)
    case {'simulink/Sources/Constant', 'simulink/Commonly Used Blocks/Constant', 'built-in/Constant'}
      kind = 'Constant'; params = P('Value', '1');
    case {'simulink/Sources/Clock', 'built-in/Clock'}
      kind = 'Clock'; params = struct ();
    case {'simulink/Sources/Step', 'built-in/Step'}
      % Before/After remain accepted as aliases (param_aliases).  SampleTime
      % may be 0 or -1; both give the native (continuous-time) Step.
      kind = 'Step'; params = P('Time', '1', 'InitialValue', '0', 'FinalValue', '1', 'SampleTime', '0');
    case {'simulink/Sources/Sine Wave', 'built-in/Sin'}
      kind = 'Sin'; params = P('Amplitude', '1', 'Bias', '0', 'Frequency', '1', 'Phase', '0');
    case 'simulink/Sources/Ramp'
      % A masked subsystem in Simulink, with lowercase parameter names.
      kind = 'Ramp'; block_type = 'SubSystem'; mask_type = 'Ramp';
      params = P('slope', '1', 'start', '0', 'InitialOutput', '0');
    case {'simulink/Sources/Ground', 'simulink/Commonly Used Blocks/Ground', 'built-in/Ground'}
      kind = 'Ground'; params = struct ();
    case {'simulink/Math Operations/Gain', 'simulink/Commonly Used Blocks/Gain', 'built-in/Gain'}
      kind = 'Gain'; params = P('Gain', '1', 'Multiplication', 'Element-wise(K.*u)');
    case {'simulink/Math Operations/Sum', 'simulink/Commonly Used Blocks/Sum'}
      kind = 'Sum'; params = P('Inputs', '|++');
    case {'simulink/Math Operations/Add', 'built-in/Sum'}
      kind = 'Sum'; params = P('Inputs', '++');
    case 'simulink/Math Operations/Subtract'
      kind = 'Sum'; params = P('Inputs', '+-');
    case {'simulink/Math Operations/Product', 'simulink/Commonly Used Blocks/Product', 'built-in/Product'}
      kind = 'Product'; params = P('Inputs', '2', 'Multiplication', 'Element-wise(.*)');
    case 'simulink/Math Operations/Divide'
      kind = 'Product'; params = P('Inputs', '*/', 'Multiplication', 'Element-wise(.*)');
    case {'simulink/Math Operations/Abs', 'built-in/Abs'}
      kind = 'Abs'; params = struct ();
    case {'simulink/Math Operations/Sqrt', 'built-in/Sqrt'}
      kind = 'Sqrt'; params = P('Operator', 'sqrt');
    case {'simulink/Math Operations/Math Function', 'built-in/Math'}
      kind = 'Math'; params = P('Operator', 'exp');
    case {'simulink/Math Operations/Trigonometric Function', 'built-in/Trigonometry'}
      kind = 'Trigonometry'; params = P('Operator', 'sin');
    case {'simulink/User-Defined Functions/MATLAB Fcn', ...
          'simulink/User-Defined Functions/Interpreted MATLAB Function', 'built-in/MATLABFcn'}
      kind = 'MATLABFcn'; params = P('MATLABFcn', 'sin');
    case {'simulink/User-Defined Functions/Fcn', 'built-in/Fcn'}
      kind = 'Fcn'; params = P('Expr', 'sin(u)');
      if (ob_r2026b ()), params.Expr = default_fcn_expr (); endif
    case {'simulink/Discrete/Unit Delay', 'built-in/UnitDelay'}
      kind = 'UnitDelay'; params = P('InitialCondition', '0', 'SampleTime', '-1');
    case {'simulink/Discrete/Zero-Order Hold', 'built-in/ZeroOrderHold'}
      kind = 'ZeroOrderHold'; params = P('SampleTime', '-1');
    case {'simulink/Discrete/Memory', 'built-in/Memory'}
      kind = 'Memory'; params = P('InitialCondition', '0');
      if (ob_r2026b ()), params.InheritSampleTime = 'off'; endif
    case {'simulink/Discrete/Delay', 'built-in/Delay'}
      kind = 'Delay'; params = P('DelayLength', '2', 'InitialCondition', '0.0', 'SampleTime', '-1');
    case 'simulink/Commonly Used Blocks/Delay'
      % Simulink R2026b's Commonly Used copy defaults to a one-step delay
      % (simulink-edge-cases-reference.json, library CommonDelay).
      kind = 'Delay'; params = P('DelayLength', '1', 'InitialCondition', '0', 'SampleTime', '-1');
    case {'simulink/Discrete/Discrete-Time Integrator', ...
          'simulink/Commonly Used Blocks/Discrete-Time Integrator', 'built-in/DiscreteIntegrator'}
      kind = 'DiscreteIntegrator'; params = P('InitialCondition', '0', 'SampleTime', '-1');
      params.IntegratorMethod = 'Integration: Forward Euler';
      params.InitialConditionSource = 'internal';
      params.InitialConditionSetting = 'Auto';
      params.ExternalReset = 'none';
      params.LimitOutput = 'off';
      params.LowerSaturationLimit = '-inf';
      params.UpperSaturationLimit = 'inf';
    case {'simulink/Continuous/Integrator', 'simulink/Commonly Used Blocks/Integrator', 'built-in/Integrator'}
      kind = 'Integrator';
      params = P('InitialCondition', '0', 'LimitOutput', 'off', 'UpperSaturationLimit', 'inf', ...
                 'LowerSaturationLimit', '-inf', 'ExternalReset', 'none');
    case 'simulink/Continuous/Integrator Limited'
      kind = 'Integrator';
      params = P('InitialCondition', '0', 'LimitOutput', 'on', 'UpperSaturationLimit', '1', ...
                 'LowerSaturationLimit', '0', 'ExternalReset', 'none');
    case {'simulink/Continuous/Transport Delay', 'built-in/TransportDelay'}
      kind = 'TransportDelay'; params = P('DelayTime', '1', 'InitialOutput', '0');
    case {'simulink/Discontinuities/Saturation', 'simulink/Commonly Used Blocks/Saturation', 'built-in/Saturate'}
      kind = 'Saturate'; params = P('UpperLimit', '0.5', 'LowerLimit', '-0.5');
    case {'simulink/Discontinuities/Dead Zone', 'built-in/DeadZone'}
      kind = 'DeadZone'; params = P('LowerValue', '-0.5', 'UpperValue', '0.5');
    case {'simulink/Signal Routing/Switch', 'simulink/Commonly Used Blocks/Switch'}
      % The library blocks override the BlockType default 'u2 >= Threshold'.
      kind = 'Switch'; params = P('Criteria', 'u2 > Threshold', 'Threshold', '0');
    case 'built-in/Switch'
      kind = 'Switch'; params = P('Criteria', 'u2 >= Threshold', 'Threshold', '0');
    case {'simulink/Signal Attributes/Rate Transition', 'built-in/RateTransition'}
      kind = 'RateTransition'; params = P('OutPortSampleTime', '-1', 'InitialCondition', '0', ...
                                       'Integrity', 'on', 'Deterministic', 'on', ...
                                       'OctaveInputSampleTime', '-1');
    case {'simulink/Sinks/Scope', 'simulink/Commonly Used Blocks/Scope', 'built-in/Scope'}
      kind = 'Scope'; params = struct ();
    case {'simulink/Sinks/Display', 'built-in/Display'}
      kind = 'Display'; params = struct ();
    case {'simulink/Sinks/Terminator', 'simulink/Commonly Used Blocks/Terminator', 'built-in/Terminator'}
      kind = 'Terminator'; params = struct ();
    case {'simulink/Sources/From Workspace', 'built-in/FromWorkspace'}
      % Data from a workspace variable, fed into a root Inport (from_workspace).
      kind = 'FromWorkspace';
      params = P('VariableName', 'simin', 'SampleTime', '0', 'Interpolate', 'on', ...
                 'OutputAfterFinalValue', 'Extrapolation');
    case {'simulink/Sinks/To Workspace', 'built-in/ToWorkspace'}
      kind = 'ToWorkspace'; params = P('VariableName', 'simout', 'SaveFormat', 'Structure With Time');
      if (ob_r2026b ()), params.SaveFormat = 'Timeseries'; endif
    case {'simulink/Sources/In1', 'simulink/Ports & Subsystems/In1', ...
          'simulink/Commonly Used Blocks/In1', 'built-in/Inport'}
      kind = 'Inport'; params = P('Port', '');
    case {'simulink/Sinks/Out1', 'simulink/Ports & Subsystems/Out1', ...
          'simulink/Commonly Used Blocks/Out1', 'built-in/Outport'}
      % OutputWhenDisabled and InitialOutput apply inside conditional
      % subsystems (conditional_outputs); Simulink R2026b defaults.
      kind = 'Outport'; params = P('Port', '', 'OutputWhenDisabled', 'held', 'InitialOutput', '[]');
    case {'simulink/Ports & Subsystems/Subsystem', 'simulink/Commonly Used Blocks/Subsystem'}
      kind = 'SubSystem'; params = P('Mode', 'virtual');
    case 'built-in/SubSystem'
      kind = 'SubSystem'; params = P('Mode', 'empty');      % no ports, like Simulink
    case 'simulink/Ports & Subsystems/Enabled Subsystem'
      kind = 'SubSystem'; params = P('Mode', 'enabled');
    case 'simulink/Ports & Subsystems/Triggered Subsystem'
      kind = 'SubSystem'; params = P('Mode', 'rising');
    case 'simulink/Ports & Subsystems/Enabled and Triggered Subsystem'
      kind = 'SubSystem'; params = P('Mode', 'enabled_rising');
    case 'simulink/Ports & Subsystems/Resettable Subsystem'
      kind = 'SubSystem'; params = P('Mode', 'reset_rising');
    case {'simulink/Ports & Subsystems/Enable', 'built-in/EnablePort'}
      kind = 'EnablePort'; params = P('StatesWhenEnabling', 'held', 'ZeroCross', 'on');
    case {'simulink/Ports & Subsystems/Trigger', 'built-in/TriggerPort'}
      kind = 'TriggerPort'; params = P('TriggerType', 'rising', 'InitialTriggerSignalState', compatibility_state (), 'ZeroCross', 'on');
    case {'simulink/Ports & Subsystems/Resettable Subsystem/Reset', 'built-in/ResetPort'}
      % Simulink has no 'Ports & Subsystems/Reset' library block.
      kind = 'ResetPort'; params = P('ResetTriggerType', 'rising', 'ZeroCross', 'on');
    case {'simulink/Continuous/Transfer Fcn', 'built-in/TransferFcn'}
      kind = 'TransferFcn'; params = P('Numerator', '[1]', 'Denominator', '[1 1]');
    case {'simulink/Continuous/State-Space', 'built-in/StateSpace'}
      kind = 'StateSpace'; params = P('A', '1', 'B', '1', 'C', '1', 'D', '1', 'InitialCondition', '0');
    case {'simulink/Continuous/Zero-Pole', 'built-in/ZeroPole'}
      kind = 'ZeroPole'; params = P('Zeros', '[1]', 'Poles', '[0 -1]', 'Gain', '[1]');
    case 'simulink/Discrete/Discrete FIR Filter'
      kind = 'DiscreteFir';
      params = P('CoefSource', 'Dialog parameters', 'Coefficients', '[0.5 0.5]', 'InitialStates', '0', 'SampleTime', '-1', ...
                 'FilterStructure', 'Direct form', 'InputProcessing', 'Elements as channels (sample based)', ...
                 'FrameSize', '[]');
    case {'simulink/Discrete/Discrete Transfer Fcn', 'built-in/DiscreteTransferFcn'}
      kind = 'DiscreteTransferFcn';
      params = P('Numerator', '[1]', 'Denominator', '[1 0.5]', 'SampleTime', '-1');
    case {'simulink/Discrete/Discrete State-Space', 'built-in/DiscreteStateSpace'}
      kind = 'DiscreteStateSpace';
      params = P('A', '1', 'B', '1', 'C', '1', 'D', '1', 'InitialCondition', '0', 'SampleTime', '-1');
    case {'simulink/Continuous/PID Controller', 'simulink/Discrete/Discrete PID Controller'}
      % Linked masked subsystems in Simulink.
      kind = 'PIDController'; block_type = 'SubSystem'; mask_type = 'PID 1dof';
      params = P('P', '1', 'I', '1', 'D', '0', 'N', '100', 'Form', 'Parallel', ...
                 'TimeDomain', 'Continuous-time', 'SampleTime', '-1', ...
                 'LimitOutput', 'off', 'UpperSaturationLimit', 'inf', 'LowerSaturationLimit', '-inf');
      if (ob_r2026b ()), params = pid_state_params (params); endif
      if (strcmp (path, 'simulink/Discrete/Discrete PID Controller'))
        params.TimeDomain = 'Discrete-time';
        if (! ob_r2026b ()), params.SampleTime = '1'; endif
      endif
    case {'simulink/Lookup Tables/1-D Lookup Table', 'built-in/Lookup_n-D'}
      kind = 'Lookup_n-D';
      params = P('BreakpointsForDimension1', '[-5:5]', 'Table', 'tanh([-5:5])', ...
                 'InterpMethod', 'Linear point-slope', 'ExtrapMethod', 'Linear');
    case {'simulink/Lookup Tables/Lookup Table', 'built-in/Lookup'}
      kind = 'Lookup';
      params = P('InputValues', '[-5:5]', 'Table', 'tanh([-5:5])', 'LookUpMeth', 'Interpolation-Extrapolation');
    case {'simulink/Discontinuities/Rate Limiter', 'built-in/RateLimiter'}
      % OctaveSampleTime is an Octave-only extension: the realization is
      % sampled, whatever Simulink's SampleTimeMode says.
      kind = 'RateLimiter';
      params = P('RisingSlewLimit', '1', 'FallingSlewLimit', '-1', 'SampleTimeMode', 'inherited', ...
                 'InitialCondition', '0', 'OctaveSampleTime', '0.1');
    case {'simulink/Discontinuities/Relay', 'built-in/Relay'}
      kind = 'Relay';
      params = P('OnSwitchValue', 'eps', 'OffSwitchValue', 'eps', 'OnOutputValue', '1', ...
                 'OffOutputValue', '0', 'SampleTime', '-1');
    % ---- 0.3.0 builders.  Only the parameters the builders honour are
    % listed; data-type, icon and ZeroCross options are left out (the model's
    % ZeroCrossControl governs zero crossings), except Sign's ZeroCross.
    case {'simulink/Discontinuities/Backlash', 'built-in/Backlash'}
      kind = 'Backlash'; params = P('BacklashWidth', '1', 'InitialOutput', '0', 'SampleTime', '-1');
    case {'simulink/Discontinuities/Quantizer', 'built-in/Quantizer'}
      kind = 'Quantizer'; params = P('QuantizationInterval', '0.5', 'SampleTime', '-1');
    case {'simulink/Math Operations/MinMax', 'built-in/MinMax'}
      kind = 'MinMax'; params = P('Function', 'min', 'Inputs', '1', 'SampleTime', '-1');
    case 'simulink/Discontinuities/Saturation Dynamic'
      % Masked subsystem; its only dialog parameters are data-type ones.
      kind = 'SaturationDynamic'; block_type = 'SubSystem'; mask_type = 'Saturation Dynamic'; params = struct ();
    case 'simulink/Discontinuities/Dead Zone Dynamic'
      kind = 'DeadZoneDynamic'; block_type = 'SubSystem'; mask_type = 'Dead Zone Dynamic'; params = struct ();
    case {'simulink/Math Operations/Sign', 'built-in/Signum'}
      kind = 'Signum'; params = P('ZeroCross', 'on', 'SampleTime', '-1');
    case 'simulink/Discontinuities/Coulomb & Viscous Friction'
      kind = 'CoulombViscousFriction'; block_type = 'SubSystem'; mask_type = 'Coulombic and Viscous Friction';
      params = P('offset', '[1 3 2 0]', 'gain', '1');
    case {'simulink/Logic and Bit Operations/Relational Operator', ...
          'simulink/Commonly Used Blocks/Relational Operator', 'built-in/RelationalOperator'}
      kind = 'RelationalOperator'; params = P('Operator', '<=', 'SampleTime', '-1');
    case {'simulink/Logic and Bit Operations/Logical Operator', ...
          'simulink/Commonly Used Blocks/Logical Operator', 'built-in/Logic'}
      kind = 'Logic'; params = P('Operator', 'AND', 'Inputs', '2', 'SampleTime', '-1');
    case {'simulink/Signal Routing/Multiport Switch', 'built-in/MultiPortSwitch'}
      kind = 'MultiPortSwitch';
      params = P('DataPortOrder', 'One-based contiguous', 'Inputs', '3', 'DataPortIndices', '{1,2,3}', 'DataPortForDefault', 'Last data port', ...
                 'DiagnosticForDefault', 'Error', 'SampleTime', '-1');
    case {'simulink/Sources/Pulse Generator', 'built-in/DiscretePulseGenerator'}
      % SampleTime applies to 'Sample based' pulses only, as in Simulink.
      kind = 'DiscretePulseGenerator';
      params = P('PulseType', 'Time based', 'TimeSource', 'Use simulation time', 'Amplitude', '1', ...
                 'Period', '10', 'PulseWidth', '5', 'PhaseDelay', '0', 'SampleTime', '1');
    case 'simulink/Sources/Chirp Signal'
      kind = 'Chirp'; block_type = 'SubSystem'; mask_type = 'chirp'; params = P('f1', '0.1', 'T', '100', 'f2', '1');
    case {'simulink/Signal Routing/Mux', 'simulink/Commonly Used Blocks/Mux', 'built-in/Mux'}
      kind = 'Mux'; params = P('Inputs', '2', 'DisplayOption', 'bar');
    case {'simulink/Signal Routing/Demux', 'simulink/Commonly Used Blocks/Demux', 'built-in/Demux'}
      kind = 'Demux'; params = P('Outputs', '2', 'DisplayOption', 'bar');
    case {'simulink/Continuous/Integrator, Second-Order', 'built-in/SecondOrderIntegrator'}
      % The other options (limits, wrapping, external reset, external
      % initial conditions, one output) are rejected unless at these values.
      kind = 'SecondOrderIntegrator';
      params = P('ICSourceX', 'internal', 'ICX', '0.0', 'LimitX', 'off', 'WrapX', 'off', ...
                 'ICSourceDXDT', 'internal', 'ICDXDT', '0.0', 'LimitDXDT', 'off', ...
                 'ExternalReset', 'none', 'ShowOutput', 'both');
    % ---- 1.1.0 blocks.
    case {'simulink/Signal Routing/Selector', 'built-in/Selector'}
      kind = 'Selector';
      params = P('NumberOfDimensions', '1', 'IndexMode', 'One-based', ...
                 'IndexOptionArray', '{''Index vector (dialog)''}', ...
                 'IndexParamArray', '{''1''}', 'InputPortWidth', '-1', 'Indices', '1');
    case {'simulink/Signal Routing/Goto', 'built-in/Goto'}
      kind = 'Goto'; params = P('GotoTag', 'A', 'TagVisibility', 'local');
    case {'simulink/Signal Routing/From', 'built-in/From'}
      kind = 'From'; params = P('GotoTag', 'A');
    case 'simulink/Sources/Repeating Sequence'
      kind = 'RepeatingSequence'; block_type = 'SubSystem'; mask_type = 'Repeating table';
      params = P('rep_seq_t', '[0 2]', 'rep_seq_y', '[0 2]');
    case {'simulink/Sources/Digital Clock', 'built-in/DigitalClock'}
      kind = 'DigitalClock'; params = P('SampleTime', '1');
    case {'simulink/Math Operations/Bias', 'built-in/Bias'}
      kind = 'Bias'; params = P('Bias', '0');
    case {'simulink/Sources/Signal Generator', 'built-in/SignalGenerator'}
      kind = 'SignalGenerator';
      params = P('WaveForm', 'sine', 'Amplitude', '1', 'Frequency', '1', ...
                 'Units', 'rad/sec', 'TimeSource', 'Use simulation time');
    case 'simulink/Lookup Tables/2-D Lookup Table'
      kind = 'Lookup2D'; block_type = 'Lookup_n-D';
      params = P('NumberOfTableDimensions', '2', ...
                 'BreakpointsForDimension1', '[1 2 3]', 'BreakpointsForDimension2', '[1 2 3]', ...
                 'Table', '[4 5 6; 16 19 20; 10 18 23]', ...
                 'InterpMethod', 'Linear point-slope', 'ExtrapMethod', 'Clip');
    case {'built-in/If', 'built-in/SwitchCase', 'built-in/ActionPort', 'built-in/Merge', 'built-in/ForEach', ...
          'built-in/ForIterator', 'built-in/WhileIterator', 'built-in/FunctionCallGenerator', 'built-in/FunctionCallSplit'}
      if (! ob_r2026b ())
        error ('ob_simulink:UnsupportedBlock', 'add_block: library block ''%s'' is not supported by Octave Blocks in native mode', source);
      endif
      meta = profile_block (path);
      return;
    case 'built-in/DiscreteFilter'
      meta = profile_block ('built-in/DiscreteFilter');
      return;
    case 'simulink/Continuous/PID Controller (2DOF)'
      kind = 'PIDController2DOF'; block_type = 'SubSystem'; mask_type = 'PID 2dof';
      params = P('P', '1', 'I', '1', 'D', '0', 'N', '100', 'b', '1', 'c', '1', ...
                 'Form', 'Parallel', 'TimeDomain', 'Continuous-time', 'SampleTime', '-1', ...
                 'LimitOutput', 'off', 'UpperSaturationLimit', 'inf', 'LowerSaturationLimit', '-inf');
      if (ob_r2026b ()), params = pid_state_params (params); endif
    case {'simulink/Discontinuities/Hit Crossing', 'built-in/HitCross'}
      kind = 'HitCross';
      params = P('HitCrossingOffset', '0', 'HitCrossingDirection', 'rising', ...
                 'ShowOutputPort', 'on', 'SampleTime', '-1');
    % ---- 50 Simulink expansion blocks.
    case {'simulink/Math Operations/Unary Minus', 'built-in/UnaryMinus'}
      kind = 'UnaryMinus'; params = P();
    case 'simulink/Math Operations/Slider Gain'
      kind = 'SliderGain'; block_type = 'SubSystem'; mask_type = 'Slider Gain';
      params = P('low', '0', 'gain', '1', 'high', '2');
    case {'simulink/Math Operations/Polynomial', 'built-in/Polyval'}
      kind = 'Polyval'; params = P('coefs', '[1 0]');
    case {'simulink/Math Operations/Dot Product', 'built-in/DotProduct'}
      kind = 'DotProduct'; params = P();
    case 'simulink/Math Operations/Reciprocal Sqrt'
      kind = 'ReciprocalSqrt'; block_type = 'Sqrt'; params = P();
    case 'simulink/Math Operations/Signed Sqrt'
      kind = 'SignedSqrt'; block_type = 'Sqrt'; params = P();
    case 'simulink/Math Operations/Sum of Elements'
      kind = 'SumOfElements'; block_type = 'Sum'; params = P();
    case 'simulink/Math Operations/Product of Elements'
      kind = 'ProductOfElements'; block_type = 'Product'; params = P('Width', '2');
    case 'simulink/Math Operations/MinMax Running Resettable'
      kind = 'MinMaxRunningResettable'; block_type = 'SubSystem'; mask_type = 'MinMax Running Resettable';
      params = P('Function', 'min', 'vinit', '0', 'SampleTime', '1');
    case 'simulink/Math Operations/Sine Wave Function'
      kind = 'SineWaveFunction'; block_type = 'Sin';
      params = P('Amplitude', '1', 'Bias', '0', 'Frequency', '1', 'Phase', '0');
    case 'simulink/Logic and Bit Operations/Compare To Constant'
      kind = 'CompareToConstant'; block_type = 'SubSystem'; mask_type = 'Compare To Constant';
      params = P('relop', '<=', 'const', '3');
    case 'simulink/Logic and Bit Operations/Compare To Zero'
      kind = 'CompareToZero'; block_type = 'SubSystem'; mask_type = 'Compare To Zero';
      params = P('relop', '<=');
    case 'simulink/Logic and Bit Operations/Interval Test'
      kind = 'IntervalTest'; block_type = 'SubSystem'; mask_type = 'Interval Test';
      params = P('uplimit', '0.5', 'lowlimit', '0', 'IntervalClosedRight', 'on', 'IntervalClosedLeft', 'on');
    case 'simulink/Logic and Bit Operations/Interval Test Dynamic'
      kind = 'IntervalTestDynamic'; block_type = 'SubSystem'; mask_type = 'Interval Test Dynamic';
      params = P('IntervalClosedRight', 'on', 'IntervalClosedLeft', 'on');
    case 'simulink/Logic and Bit Operations/Detect Change'
      kind = 'DetectChange'; block_type = 'SubSystem'; mask_type = 'Detect Change';
      params = P('vinit', '0', 'SampleTime', '1');
    case 'simulink/Logic and Bit Operations/Detect Increase'
      kind = 'DetectIncrease'; block_type = 'SubSystem'; mask_type = 'Detect Increase';
      params = P('vinit', '0', 'SampleTime', '1');
    case 'simulink/Logic and Bit Operations/Detect Decrease'
      kind = 'DetectDecrease'; block_type = 'SubSystem'; mask_type = 'Detect Decrease';
      params = P('vinit', '0', 'SampleTime', '1');
    case 'simulink/Logic and Bit Operations/Detect Rise Positive'
      kind = 'DetectRisePositive'; block_type = 'SubSystem'; mask_type = 'Detect Rise Positive';
      params = P('vinit', '0', 'SampleTime', '1');
    case 'simulink/Logic and Bit Operations/Detect Rise Nonnegative'
      kind = 'DetectRiseNonnegative'; block_type = 'SubSystem'; mask_type = 'Detect Rise Nonnegative';
      params = P('vinit', '0', 'SampleTime', '1');
    case 'simulink/Logic and Bit Operations/Detect Fall Negative'
      kind = 'DetectFallNegative'; block_type = 'SubSystem'; mask_type = 'Detect Fall Negative';
      params = P('vinit', '0', 'SampleTime', '1');
    case 'simulink/Logic and Bit Operations/Detect Fall Nonpositive'
      kind = 'DetectFallNonpositive'; block_type = 'SubSystem'; mask_type = 'Detect Fall Nonpositive';
      params = P('vinit', '0', 'SampleTime', '1');
    case {'simulink/Logic and Bit Operations/Combinatorial Logic', 'built-in/CombinatorialLogic'}
      kind = 'CombinatorialLogic'; params = P('TruthTable', '[0;0;0;1;0;1;1;0]');
    case {'simulink/Logic and Bit Operations/Shift Arithmetic', 'built-in/ArithShift'}
      kind = 'ArithShift'; params = P('BitShiftNumber', '0', 'BitShiftDirection', 'Left', 'BinPtShiftNumber', '0');
    case 'simulink/Sources/Counter Free-Running'
      kind = 'CounterFreeRunning'; block_type = 'SubSystem'; mask_type = 'Counter Free-Running';
      params = P('NumBits', '16', 'tsamp', '1');
    case 'simulink/Sources/Counter Limited'
      kind = 'CounterLimited'; block_type = 'SubSystem'; mask_type = 'Counter Limited';
      params = P('uplimit', '7', 'tsamp', '1');
    case 'simulink/Discontinuities/Wrap To Zero'
      kind = 'WrapToZero'; block_type = 'SubSystem'; mask_type = 'Wrap To Zero';
      params = P('Threshold', '1');
    case {'simulink/Discrete/Discrete Zero-Pole', 'built-in/DiscreteZeroPole'}
      kind = 'DiscreteZeroPole';
      params = P('Zeros', '[1]', 'Poles', '[0 0.5]', 'Gain', '1', 'SampleTime', '1');
    case 'simulink/Discrete/Transfer Fcn Lead or Lag'
      kind = 'TransferFcnLeadOrLag'; block_type = 'SubSystem'; mask_type = 'Lead or Lag Compensator';
      params = P('PoleZ', '0.95', 'ZeroZ', '0.75', 'ICPrevOutput', '0', 'SampleTime', '1');
    case 'simulink/Discrete/Transfer Fcn Real Zero'
      kind = 'TransferFcnRealZero'; block_type = 'SubSystem'; mask_type = 'Transfer Fcn Real Zero';
      params = P('ZeroZ', '0.75', 'ICPrevInput', '0', 'SampleTime', '1');
    case 'simulink/Discrete/Difference'
      kind = 'Difference'; block_type = 'SubSystem'; mask_type = 'Difference';
      params = P('ICPrevInput', '0', 'SampleTime', '1');
    case 'simulink/Discrete/Discrete Derivative'
      kind = 'DiscreteDerivative'; block_type = 'SubSystem'; mask_type = 'Discrete Derivative';
      params = P('gainval', '1', 'ICPrevScaledInput', '0', 'SampleTime', '1');
    case 'simulink/Discrete/Tapped Delay'
      kind = 'TappedDelay'; block_type = 'SubSystem'; mask_type = 'Tapped Delay Line';
      params = P('NumDelays', '4', 'vinit', '0', 'samptime', '1', 'DelayOrder', 'Oldest');
    case {'simulink/Discrete/First-Order Hold', 'built-in/FirstOrderHold'}
      kind = 'FirstOrderHold'; params = P('SampleTime', '1', 'InitialCondition', '0');
    case 'simulink/Discrete/Unit Delay Enabled'
      kind = 'UnitDelayEnabled'; block_type = 'SubSystem'; mask_type = 'Unit Delay Enabled';
      params = P('vinit', '0', 'tsamp', '1');
    case 'simulink/Discrete/Unit Delay Resettable'
      kind = 'UnitDelayResettable'; block_type = 'SubSystem'; mask_type = 'Unit Delay Resettable';
      params = P('vinit', '0', 'tsamp', '1');
    case 'simulink/Sources/Repeating Sequence Stair'
      kind = 'RepeatingSequenceStair'; block_type = 'SubSystem'; mask_type = 'Repeating Sequence Stair';
      params = P('OutValues', '[3 1 4 2 1]', 'tsamp', '1');
    case 'simulink/Sources/Repeating Sequence Interpolated'
      kind = 'RepeatingSequenceInterpolated'; block_type = 'SubSystem'; mask_type = 'Repeating Sequence Interpolated';
      params = P('OutValues', '[0 2 1 0]', 'TimeValues', '[0 1 2 3]', 'tsamp', '0.5');
    case {'simulink/Sources/Uniform Random Number', 'built-in/UniformRandomNumber'}
      kind = 'UniformRandomNumber';
      params = P('Minimum', '-1', 'Maximum', '1', 'Seed', '0', 'SampleTime', '0.1');
    case {'simulink/Sources/Random Number', 'built-in/RandomNumber'}
      kind = 'RandomNumber';
      params = P('Mean', '0', 'Variance', '1', 'Seed', '0', 'SampleTime', '0.1');
    case 'simulink/Sources/Band-Limited White Noise'
      kind = 'BandLimitedWhiteNoise'; block_type = 'SubSystem'; mask_type = 'Band-Limited White Noise.';
      params = P('Cov', '0.1', 'Ts', '0.1', 'seed', '23341');
    case {'simulink/Continuous/Derivative', 'built-in/Derivative'}
      kind = 'Derivative'; params = P('CoefficientInTFapproximation', '1e-3', 'InitialCondition', '0');
    case 'simulink/Discontinuities/PWM'
      kind = 'PWM'; block_type = 'SubSystem'; mask_type = 'PWM';
      params = P('Period', '1', 'Amplitude', '1', 'Carrier', 'sawtooth');
    case {'simulink/Signal Routing/Vector Concatenate', 'built-in/Concatenate'}
      kind = 'VectorConcatenate'; block_type = 'Concatenate'; params = P('Widths', '[1 1]');
    case {'simulink/Math Operations/Assignment', 'built-in/Assignment'}
      kind = 'Assignment'; params = P('Indices', '1', 'OutputLength', '2');
    case {'simulink/Signal Routing/Manual Switch', 'built-in/ManualSwitch'}
      kind = 'ManualSwitch'; params = P('sw', '1');
    case 'simulink/Signal Routing/Index Vector'
      kind = 'IndexVector'; block_type = 'MultiPortSwitch'; params = P('Inputs', '2');
    case {'simulink/Lookup Tables/Prelookup', 'built-in/PreLookup'}
      kind = 'PreLookup'; params = P('BreakpointsData', '[0 1 2 3]');
    case {'simulink/Lookup Tables/Interpolation Using Prelookup', 'built-in/Interpolation_n-D'}
      kind = 'InterpolationPrelookup'; block_type = 'Interpolation_n-D'; params = P('Table', '[0 1 4 9]');
    otherwise
      if (any (strcmp (path, unsupported_library_paths ())))
        error ('ob_simulink:UnsupportedBlock', 'add_block: library block ''%s'' is not supported by Octave Blocks', source);
      endif
      error ('ob_simulink:UnsupportedBlock', 'add_block: There is no block named ''%s'' (see SIMULINK_API.md for the supported library paths)', ...
             source);
  endswitch
  if (strcmp (kind, 'Delay') && ob_r2026b ())
    params.DelayLengthSource = 'Dialog';
    params.DelayLengthUpperLimit = '100';
    params.InitialConditionSource = 'Dialog';
  endif
  if (strcmp (kind, 'Selector') && ob_r2026b ()), params = selector_params (params); endif
  if (strcmp (kind, 'Constant') && ob_r2026b ()), params.VectorParams1D = 'on'; params.SampleTime = 'inf'; endif
  if (strcmp (kind, 'Sin') && ob_r2026b ()), params.SampleTime = '0'; endif
  if (ob_r2026b ()), params = library_defaults (kind, params); params = inherited_defaults (kind, params); endif
  if (strncmp (path, 'built-in/', 9)), params = builtin_defaults (path, params); endif
  if (isempty (block_type)), block_type = kind; endif
  meta = struct ('BlockType', block_type, 'MaskType', mask_type, 'Kind', kind, 'Params', params);
endfunction

function params = library_defaults (kind, params)
  % Simulink's settings where the native library block starts from others.
  switch (kind)
    case 'WrapToZero', params.Threshold = '255';
    case 'IntervalTest', params.lowlimit = '-0.5';
    case 'ArithShift', params.BitShiftNumber = '8'; params.BitShiftDirection = 'Bidirectional';
    case 'Lookup2D', params.ExtrapMethod = 'Linear';
    case 'Derivative', params = struct ('CoefficientInTFapproximation', 'inf');
    case 'IndexVector', params.Inputs = '1';
    case 'PreLookup', params.BreakpointsData = '[10:10:110]'; params.ExtrapMethod = 'Linear';
    case 'InterpolationPrelookup'
      params = struct ('NumberOfTableDimensions', '2', 'Table', 'sqrt([1:11]'' * [1:11])', ...
                       'InterpMethod', 'Linear point-slope', 'ExtrapMethod', 'Linear');
    case 'RepeatingSequenceInterpolated'
      params.OutValues = '[3 1 4 2 1].'''; params.TimeValues = '[0 0.1 0.5 0.6 1].'''; params.tsamp = '0.01';
    case 'SecondOrderIntegratorLimited', params.LowerLimitX = '0'; params.UpperLimitX = '1';
    case 'RateLimiter', params.OctaveSampleTime = '-1';
    case 'TransferFcnLeadOrLag', params.ICPrevInput = '0';
    case 'TappedDelay', params.includeCurrent = 'off';
  endswitch
endfunction

function params = inherited_defaults (kind, params)
  % These blocks inherit their sample time in Simulink, either by default or
  % because they have no such setting.
  switch (kind)
    case {'CounterFreeRunning', 'CounterLimited', 'RepeatingSequenceStair', 'UnitDelayEnabled', 'UnitDelayResettable'}
      params.tsamp = '-1';
    case 'TappedDelay', params.samptime = '-1';
    case {'DiscreteZeroPole', 'TransferFcnFirstOrder', 'TransferFcnLeadOrLag', 'TransferFcnRealZero', 'Difference', ...
          'DiscreteDerivative', 'MinMaxRunningResettable', 'DetectChange', 'DetectIncrease', 'DetectDecrease', ...
          'DetectRisePositive', 'DetectRiseNonnegative', 'DetectFallNegative', 'DetectFallNonpositive'}
      params.SampleTime = '-1';
  endswitch
endfunction

function params = builtin_defaults (path, params)
  % Simulink R2026b gives some built-in/<BlockType> blocks different
  % defaults from the library blocks above (recorded in
  % simulink-api-reference.json by reference_ob_simulink_api.m).
  if (! ob_r2026b ())
    if (any (strcmp (path, {'built-in/Lookup_n-D', 'built-in/Fcn'}))), return; endif
    if (! ob_legacy_solver () && any (strcmp (path, {'built-in/ZeroOrderHold', 'built-in/FromWorkspace'})))
      return;
    endif
  endif
  switch (path)
    case 'built-in/Lookup_n-D'
      params.NumberOfTableDimensions = '2';
      params.BreakpointsForDimension1 = '[10,22,31]';
      params.BreakpointsForDimension2 = '[10,22,31]';
      params.Table = '[4 5 6;16 19 20;10 18 23]';
    case 'built-in/Fcn'
      params.Expr = 'sin(u[1])';
    case 'built-in/DiscreteIntegrator'
      params.SampleTime = '1';
      params.InitialConditionSetting = 'Output';
    case {'built-in/ZeroOrderHold', 'built-in/UnitDelay', 'built-in/DiscreteStateSpace'}
      params.SampleTime = '1';
    case 'built-in/Step'
      params.SampleTime = '-1';
    case 'built-in/TransferFcn'
      params.Denominator = '[1 2 1]';
    case 'built-in/StateSpace'
      params.InitialCondition = '0.0';
    case 'built-in/ZeroPole'
      params.Poles = '[0 1]';
    case 'built-in/FromWorkspace'
      params.VariableName = 'simulink_input';
    case 'built-in/ToWorkspace'
      params.VariableName = 'simulink_output'; params.SaveFormat = 'Array';
    case 'built-in/Lookup'
      params.InputValues = '[-4:5]'; params.Table = ' rand(1,10)-0.5';
    case 'built-in/RateLimiter'
      params.SampleTimeMode = 'continuous';
    case 'built-in/RelationalOperator'
      params.Operator = '>=';
    case 'built-in/DiscretePulseGenerator'
      params.PulseType = 'Sample based'; params.Period = '2'; params.PulseWidth = '1';
    case 'built-in/Mux'
      params.Inputs = '4'; params.DisplayOption = 'none';
    case 'built-in/Demux'
      params.Outputs = '4';
  endswitch
endfunction

function paths = profile_paths ()
  paths = {'simulink/Math Operations/Rounding Function', ...
           'simulink/Discrete/Discrete Filter', ...
           'simulink/Discrete/Transfer Fcn First Order', ...
           'simulink/Continuous/Integrator, Second-Order Limited', ...
           'simulink/Sinks/Stop Simulation', 'built-in/Stop', ...
           'simulink/Ports & Subsystems/Function-Call Subsystem', ...
           'simulink/Ports & Subsystems/Function-Call Generator', ...
           'simulink/Ports & Subsystems/Function-Call Split', ...
           'simulink/Ports & Subsystems/If', ...
           'simulink/Ports & Subsystems/If Action Subsystem', ...
           'simulink/Ports & Subsystems/If Action Subsystem/Action Port', ...
           'simulink/Ports & Subsystems/Switch Case', ...
           'simulink/Ports & Subsystems/Switch Case Action Subsystem', ...
           'simulink/Ports & Subsystems/Switch Case Action Subsystem/Action Port', ...
           'simulink/Signal Routing/Merge', ...
           'simulink/Ports & Subsystems/Atomic Subsystem', ...
           'simulink/Ports & Subsystems/For Each Subsystem', 'built-in/ForEach', ...
           'simulink/Ports & Subsystems/For Iterator Subsystem', 'built-in/ForIterator', ...
           'simulink/Ports & Subsystems/While Iterator Subsystem', 'built-in/WhileIterator', ...
           'simulink/Signal Attributes/Data Type Conversion', 'simulink/Commonly Used Blocks/Data Type Conversion', ...
           'built-in/DataTypeConversion', ...
           'simulink/Signal Attributes/Signal Specification', 'built-in/SignalSpecification', ...
           'simulink/Signal Attributes/Signal Conversion', 'built-in/SignalConversion', ...
           'simulink/Signal Attributes/Bus to Vector', 'built-in/BusToVector', ...
           'simulink/Signal Attributes/Width', 'built-in/Width', ...
           'simulink/Math Operations/Reshape', 'built-in/Reshape', ...
           'simulink/Math Operations/Permute Dimensions', 'built-in/PermuteDimensions', ...
           'simulink/Math Operations/Squeeze', 'built-in/Squeeze', ...
           'simulink/Signal Routing/Vector Concatenate', 'simulink/Math Operations/Vector Concatenate', ...
           'simulink/Commonly Used Blocks/Vector Concatenate', ...
           'simulink/Math Operations/Matrix Concatenate', 'built-in/Concatenate', ...
           'simulink/Signal Routing/Bus Creator', 'simulink/Commonly Used Blocks/Bus Creator', 'built-in/BusCreator', ...
           'simulink/Signal Routing/Bus Selector', 'simulink/Commonly Used Blocks/Bus Selector', 'built-in/BusSelector'};
endfunction

function meta = profile_block (path)
  block_type = ''; mask_type = '';
  if (any (strcmp (path, {'simulink/Discrete/Discrete Filter', 'built-in/DiscreteFilter'})))
    kind = 'DiscreteFilter';
    params = struct ('Numerator', '[1]', 'Denominator', '[1 0.5]', 'InitialStates', '0', 'SampleTime', '-1');
  elseif (strcmp (path, 'simulink/Discrete/Transfer Fcn First Order'))
    kind = 'TransferFcnFirstOrder'; block_type = 'SubSystem'; mask_type = 'First Order Transfer Fcn';
    params = struct ('PoleZ', '0.95', 'ICPrevOutput', '0', 'SampleTime', '1');
  elseif (strcmp (path, 'simulink/Continuous/Integrator, Second-Order Limited'))
    kind = 'SecondOrderIntegratorLimited'; block_type = 'SecondOrderIntegrator';
    params = struct ('ICX', '0', 'ICDXDT', '0', 'LowerLimitX', '-inf', 'UpperLimitX', 'inf', ...
                     'LowerLimitDXDT', '-inf', 'UpperLimitDXDT', 'inf');
  elseif (! isempty (regexp (path, '(Data Type Conversion|/DataTypeConversion)$', 'once')))
    kind = 'DataTypeConversion';
    params = struct ('OutMin', '[]', 'OutMax', '[]', 'OutDataTypeStr', 'Inherit: Inherit via back propagation', ...
                     'LockScale', 'off', 'ConvertRealWorld', 'Real World Value (RWV)', 'RndMeth', 'Floor', ...
                     'SaturateOnIntegerOverflow', 'off', 'SampleTime', '-1');
  elseif (! isempty (regexp (path, '(Signal Specification|/SignalSpecification)$', 'once')))
    kind = 'SignalSpecification';
    params = struct ('OutMin', '[]', 'OutMax', '[]', 'OutDataTypeStr', 'Inherit: auto', 'LockScale', 'off', ...
                     'BusOutputAsStruct', 'off', 'Unit', 'inherit', 'Dimensions', '-1', 'VarSizeSig', 'Inherit', ...
                     'SampleTime', '-1', 'SignalType', 'auto');
  elseif (! isempty (regexp (path, '(Signal Conversion|/SignalConversion)$', 'once')))
    kind = 'SignalConversion';
    params = struct ('ConversionOutput', 'Signal copy', 'OutDataTypeStr', 'Inherit: auto', 'OverrideOpt', 'off');
  elseif (any (strcmp (path, {'simulink/Sinks/Stop Simulation', 'built-in/Stop'})))
    kind = 'StopSimulation'; block_type = 'Stop'; params = struct ();
  elseif (! isempty (regexp (path, '(Bus to Vector|/BusToVector)$', 'once')))
    kind = 'BusToVector'; params = struct ();
  elseif (! isempty (regexp (path, '(Bus Creator|/BusCreator)$', 'once')))
    kind = 'BusCreator';
    params = struct ('Inputs', '2', 'DisplayOption', 'bar', 'OutDataTypeStr', 'Inherit: auto', 'NonVirtualBus', 'off', ...
                     'InheritFromInputs', 'on');
    if (strncmp (path, 'built-in/', 9)), params.Inputs = '4'; params.DisplayOption = 'none'; endif
  elseif (! isempty (regexp (path, '(Bus Selector|/BusSelector)$', 'once')))
    kind = 'BusSelector';
    params = struct ('OutputSignals', 'signal1,signal2', 'OutputAsBus', 'off');
    if (strncmp (path, 'built-in/', 9)), params.OutputSignals = 'signal1,signal2,signal3'; endif
  elseif (! isempty (regexp (path, '/Width$', 'once')))
    kind = 'Width';
    params = struct ('OutDataTypeMode', 'Choose intrinsic data type', 'DataType', 'double', ...
                     'AlwaysUseConstantSampleTime', 'on');
  elseif (! isempty (regexp (path, '/Reshape$', 'once')))
    kind = 'Reshape'; params = struct ('OutputDimensionality', '1-D array', 'OutputDimensions', '[1,1]');
  elseif (! isempty (regexp (path, '(Permute Dimensions|/PermuteDimensions)$', 'once')))
    kind = 'PermuteDimensions'; params = struct ('Order', '[2,1]');
  elseif (! isempty (regexp (path, '/Squeeze$', 'once')))
    kind = 'Squeeze'; params = struct ();
  elseif (! isempty (regexp (path, 'Concatenate$', 'once')))
    % Widths is the parameter of the native Vector Concatenate.
    kind = 'VectorConcatenate'; block_type = 'Concatenate';
    params = struct ('NumInputs', '2', 'Mode', 'Vector', 'ConcatenateDimension', '1', 'Widths', '[]');
    if (! isempty (regexp (path, 'Matrix Concatenate$', 'once')))
      params.Mode = 'Multidimensional array'; params.ConcatenateDimension = '2';
    endif
  elseif (strcmp (path, 'simulink/Math Operations/Rounding Function'))
    kind = 'Rounding'; params = struct ('Operator', 'floor');
  elseif (any (strcmp (path, {'simulink/Ports & Subsystems/If', 'built-in/If'})))
    kind = 'If';
    params = struct ('NumInputs', '1', 'IfExpression', 'u1 > 0', 'ElseIfExpressions', '', 'ShowElse', 'on', ...
                     'EnsureIfElseCode', 'off', 'ZeroCross', 'on', 'SampleTime', '-1');
  elseif (any (strcmp (path, {'simulink/Ports & Subsystems/Switch Case', 'built-in/SwitchCase'})))
    kind = 'SwitchCase';
    params = struct ('CaseConditions', '{1}', 'ShowDefaultCase', 'on', 'ZeroCross', 'on', 'SampleTime', '-1');
  elseif (any (strcmp (path, {'simulink/Signal Routing/Merge', 'built-in/Merge'})))
    kind = 'Merge';
    params = struct ('Inputs', '2', 'InitialOutput', '[]', 'AllowUnequalInputPortWidths', 'off', 'InputPortOffsets', '[]');
  elseif (any (strcmp (path, {'simulink/Ports & Subsystems/Function-Call Generator', 'built-in/FunctionCallGenerator'})))
    kind = 'FunctionCallGenerator';
    params = struct ('SampleTime', '1', 'NumberOfIterations', '1', 'DisallowWideOutput', 'off', 'ShowEnablePort', 'off');
  elseif (any (strcmp (path, {'simulink/Ports & Subsystems/Function-Call Split', 'built-in/FunctionCallSplit'})))
    kind = 'FunctionCallSplit';
    params = struct ('IconShape', 'distinctive', 'NumOutputPorts', '2', 'OutputPortLayout', 'default');
  elseif (! isempty (regexp (path, 'Action Port$|/ActionPort$', 'once')))
    kind = 'ActionPort';
    params = struct ('InitializeStates', 'held', 'PropagateVarSize', 'Only when execution is resumed');
  elseif (! isempty (regexp (path, 'Atomic Subsystem$', 'once')))
    kind = 'SubSystem'; params = struct ('Mode', 'atomic');
  elseif (! isempty (regexp (path, 'For Each Subsystem$', 'once')))
    kind = 'SubSystem'; params = struct ('Mode', 'for-each');
  elseif (strcmp (path, 'built-in/ForEach'))
    kind = 'ForEach';
    none = cell (0, 1);
    params = struct ('ShowIterationIndex', 'off', 'InputPartition', {none}, 'InputPartitionDimension', {none}, ...
                     'InputPartitionWidth', {none}, 'InputPartitionOffset', {none}, ...
                     'OutputConcatenationDimension', {none}, 'SpecifiedNumIters', '-1');
  elseif (! isempty (regexp (path, 'For Iterator Subsystem$', 'once')))
    kind = 'SubSystem'; params = struct ('Mode', 'for-iterator');
  elseif (! isempty (regexp (path, 'While Iterator Subsystem$', 'once')))
    kind = 'SubSystem'; params = struct ('Mode', 'while-iterator');
  elseif (strcmp (path, 'built-in/ForIterator'))
    kind = 'ForIterator';
    params = struct ('ResetStates', 'held', 'IterationSource', 'internal', 'IterationLimit', '5', ...
                     'ExternalIncrement', 'off', 'ShowIterationPort', 'on', 'IndexMode', 'One-based', ...
                     'IterationVariableDataType', 'int32');
  elseif (strcmp (path, 'built-in/WhileIterator'))
    kind = 'WhileIterator';
    params = struct ('MaxIters', '5', 'WhileBlockType', 'while', 'ResetStates', 'held', ...
                     'ShowIterationPort', 'off', 'OutputDataType', 'int32');
  elseif (! isempty (regexp (path, 'Action Subsystem$', 'once')))
    kind = 'SubSystem'; params = struct ('Mode', 'action');
  else
    kind = 'SubSystem'; params = struct ('Mode', 'function-call');
  endif
  if (ob_r2026b ()), params = inherited_defaults (kind, params); endif
  if (isempty (block_type)), block_type = kind; endif
  params = library_defaults (kind, params);
  meta = struct ('BlockType', block_type, 'MaskType', mask_type, 'Kind', kind, 'Params', params);
endfunction

function paths = library_paths ()
  % Every simulink/... path add_block accepts (built-in/<BlockType> aside),
  % in library_block order; test_ob_library_insert keeps the two in step.
  paths = {...
    'simulink/Sources/Constant', ...
    'simulink/Commonly Used Blocks/Constant', ...
    'simulink/Sources/Clock', ...
    'simulink/Sources/Step', ...
    'simulink/Sources/Sine Wave', ...
    'simulink/Sources/Ramp', ...
    'simulink/Sources/Ground', ...
    'simulink/Commonly Used Blocks/Ground', ...
    'simulink/Math Operations/Gain', ...
    'simulink/Commonly Used Blocks/Gain', ...
    'simulink/Math Operations/Sum', ...
    'simulink/Commonly Used Blocks/Sum', ...
    'simulink/Math Operations/Add', ...
    'simulink/Math Operations/Subtract', ...
    'simulink/Math Operations/Product', ...
    'simulink/Commonly Used Blocks/Product', ...
    'simulink/Math Operations/Divide', ...
    'simulink/Math Operations/Abs', ...
    'simulink/Math Operations/Sqrt', ...
    'simulink/Math Operations/Math Function', ...
    'simulink/Math Operations/Trigonometric Function', ...
    'simulink/User-Defined Functions/MATLAB Fcn', ...
    'simulink/User-Defined Functions/Interpreted MATLAB Function', ...
    'simulink/User-Defined Functions/Fcn', ...
    'simulink/Discrete/Unit Delay', ...
    'simulink/Discrete/Zero-Order Hold', ...
    'simulink/Discrete/Memory', ...
    'simulink/Discrete/Delay', ...
    'simulink/Commonly Used Blocks/Delay', ...
    'simulink/Discrete/Discrete-Time Integrator', ...
    'simulink/Commonly Used Blocks/Discrete-Time Integrator', ...
    'simulink/Continuous/Integrator', ...
    'simulink/Commonly Used Blocks/Integrator', ...
    'simulink/Continuous/Integrator Limited', ...
    'simulink/Continuous/Transport Delay', ...
    'simulink/Discontinuities/Saturation', ...
    'simulink/Commonly Used Blocks/Saturation', ...
    'simulink/Discontinuities/Dead Zone', ...
    'simulink/Signal Routing/Switch', ...
    'simulink/Commonly Used Blocks/Switch', ...
    'simulink/Signal Attributes/Rate Transition', ...
    'simulink/Sinks/Scope', ...
    'simulink/Commonly Used Blocks/Scope', ...
    'simulink/Sinks/Display', ...
    'simulink/Sinks/Terminator', ...
    'simulink/Commonly Used Blocks/Terminator', ...
    'simulink/Sources/From Workspace', ...
    'simulink/Sinks/To Workspace', ...
    'simulink/Sources/In1', ...
    'simulink/Ports & Subsystems/In1', ...
    'simulink/Commonly Used Blocks/In1', ...
    'simulink/Sinks/Out1', ...
    'simulink/Ports & Subsystems/Out1', ...
    'simulink/Commonly Used Blocks/Out1', ...
    'simulink/Ports & Subsystems/Subsystem', ...
    'simulink/Commonly Used Blocks/Subsystem', ...
    'simulink/Ports & Subsystems/Enabled Subsystem', ...
    'simulink/Ports & Subsystems/Triggered Subsystem', ...
    'simulink/Ports & Subsystems/Enabled and Triggered Subsystem', ...
    'simulink/Ports & Subsystems/Resettable Subsystem', ...
    'simulink/Ports & Subsystems/Enable', ...
    'simulink/Ports & Subsystems/Trigger', ...
    'simulink/Ports & Subsystems/Resettable Subsystem/Reset', ...
    'simulink/Continuous/Transfer Fcn', ...
    'simulink/Continuous/State-Space', ...
    'simulink/Continuous/Zero-Pole', ...
    'simulink/Discrete/Discrete FIR Filter', ...
    'simulink/Discrete/Discrete Transfer Fcn', ...
    'simulink/Discrete/Discrete State-Space', ...
    'simulink/Continuous/PID Controller', ...
    'simulink/Discrete/Discrete PID Controller', ...
    'simulink/Lookup Tables/1-D Lookup Table', ...
    'simulink/Lookup Tables/Lookup Table', ...
    'simulink/Discontinuities/Rate Limiter', ...
    'simulink/Discontinuities/Relay', ...
    'simulink/Discontinuities/Backlash', ...
    'simulink/Discontinuities/Quantizer', ...
    'simulink/Math Operations/MinMax', ...
    'simulink/Discontinuities/Saturation Dynamic', ...
    'simulink/Discontinuities/Dead Zone Dynamic', ...
    'simulink/Math Operations/Sign', ...
    'simulink/Discontinuities/Coulomb & Viscous Friction', ...
    'simulink/Logic and Bit Operations/Relational Operator', ...
    'simulink/Commonly Used Blocks/Relational Operator', ...
    'simulink/Logic and Bit Operations/Logical Operator', ...
    'simulink/Commonly Used Blocks/Logical Operator', ...
    'simulink/Signal Routing/Multiport Switch', ...
    'simulink/Sources/Pulse Generator', ...
    'simulink/Sources/Chirp Signal', ...
    'simulink/Signal Routing/Mux', ...
    'simulink/Commonly Used Blocks/Mux', ...
    'simulink/Signal Routing/Demux', ...
    'simulink/Commonly Used Blocks/Demux', ...
    'simulink/Continuous/Integrator, Second-Order', ...
    'simulink/Signal Routing/Selector', ...
    'simulink/Signal Routing/Goto', ...
    'simulink/Signal Routing/From', ...
    'simulink/Sources/Repeating Sequence', ...
    'simulink/Sources/Digital Clock', ...
    'simulink/Math Operations/Bias', ...
    'simulink/Sources/Signal Generator', ...
    'simulink/Lookup Tables/2-D Lookup Table', ...
    'simulink/Continuous/PID Controller (2DOF)', ...
    'simulink/Discontinuities/Hit Crossing', ...
    'simulink/Math Operations/Unary Minus', ...
    'simulink/Math Operations/Slider Gain', ...
    'simulink/Math Operations/Polynomial', ...
    'simulink/Math Operations/Dot Product', ...
    'simulink/Math Operations/Reciprocal Sqrt', ...
    'simulink/Math Operations/Signed Sqrt', ...
    'simulink/Math Operations/Sum of Elements', ...
    'simulink/Math Operations/Product of Elements', ...
    'simulink/Math Operations/MinMax Running Resettable', ...
    'simulink/Math Operations/Sine Wave Function', ...
    'simulink/Logic and Bit Operations/Compare To Constant', ...
    'simulink/Logic and Bit Operations/Compare To Zero', ...
    'simulink/Logic and Bit Operations/Interval Test', ...
    'simulink/Logic and Bit Operations/Interval Test Dynamic', ...
    'simulink/Logic and Bit Operations/Detect Change', ...
    'simulink/Logic and Bit Operations/Detect Increase', ...
    'simulink/Logic and Bit Operations/Detect Decrease', ...
    'simulink/Logic and Bit Operations/Detect Rise Positive', ...
    'simulink/Logic and Bit Operations/Detect Rise Nonnegative', ...
    'simulink/Logic and Bit Operations/Detect Fall Negative', ...
    'simulink/Logic and Bit Operations/Detect Fall Nonpositive', ...
    'simulink/Logic and Bit Operations/Combinatorial Logic', ...
    'simulink/Logic and Bit Operations/Shift Arithmetic', ...
    'simulink/Sources/Counter Free-Running', ...
    'simulink/Sources/Counter Limited', ...
    'simulink/Discontinuities/Wrap To Zero', ...
    'simulink/Discrete/Discrete Zero-Pole', ...
    'simulink/Discrete/Transfer Fcn Lead or Lag', ...
    'simulink/Discrete/Transfer Fcn Real Zero', ...
    'simulink/Discrete/Difference', ...
    'simulink/Discrete/Discrete Derivative', ...
    'simulink/Discrete/Tapped Delay', ...
    'simulink/Discrete/First-Order Hold', ...
    'simulink/Discrete/Unit Delay Enabled', ...
    'simulink/Discrete/Unit Delay Resettable', ...
    'simulink/Sources/Repeating Sequence Stair', ...
    'simulink/Sources/Repeating Sequence Interpolated', ...
    'simulink/Sources/Uniform Random Number', ...
    'simulink/Sources/Random Number', ...
    'simulink/Sources/Band-Limited White Noise', ...
    'simulink/Continuous/Derivative', ...
    'simulink/Discontinuities/PWM', ...
    'simulink/Signal Routing/Vector Concatenate', ...
    'simulink/Math Operations/Assignment', ...
    'simulink/Signal Routing/Manual Switch', ...
    'simulink/Signal Routing/Index Vector', ...
    'simulink/Lookup Tables/Prelookup', ...
    'simulink/Lookup Tables/Interpolation Using Prelookup'};
  if (ob_r2026b ()), paths = unique ([paths profile_paths()], 'stable'); endif
endfunction

function [block, params, rate] = library_insert (source, name = '', varargin)
  % The block add_block (SOURCE, 'system/NAME', 'Param', value, ...) creates,
  % realized, for insertion into another Octave Blocks model (the editor's
  % Library... action). PARAMS are its dialog parameters and RATE its
  % sample_times row ([0 0] unless the block has its own rate).
  if (! ischar (source) || ! ischar (name))
    error ('ob_simulink:Usage', 'library_block: supply a library path and an optional block name');
  endif
  % Only reuse literal built-in defaults. Expressions and user overrides
  % must be evaluated afresh in the caller's current workspace.
  persistent templates
  defaults = {'simulink/Math Operations/Gain', 'simulink/Sources/Constant', ...
              'simulink/Continuous/Integrator', 'simulink/Sinks/Scope'};
  slot = [];
  if (isempty (varargin) && isrow (name) && ! isempty (regexp (name, '^[A-Za-z]\w*$', 'once')))
    slot = find (strcmp (source, defaults), 1) + numel (defaults) * ob_r2026b ();
    if (! isempty (slot) && numel (templates) >= slot && ! isempty (templates{slot}))
      [block, params, rate] = templates{slot}{:};
      block.name = name;
      return;
    endif
  endif
  meta = library_block (source);
  if (strcmp (meta_kind (meta), 'SubSystem') && isfield (meta.Params, 'Mode') ...
      && strcmp (meta.Params.Mode, 'function-call'))
    error ('ob_simulink:UnsupportedFeature', ['library_block: a Function-Call Subsystem depends on the ' ...
           'Function-Call Generator of its diagram; add it with add_block']);
  endif
  if (any (strcmp (meta_kind (meta), {'Inport', 'Outport', 'EnablePort', 'TriggerPort', 'ResetPort', 'ActionPort', 'FromWorkspace', ...
                                      'BusCreator', 'BusSelector'})))
    error ('ob_simulink:UnsupportedFeature', ['library_block: %s blocks depend on their diagram; ' ...
           'add them with add_block or the editor''s own controls'], meta.BlockType);
  endif
  if (isempty (name)), name = regexprep (regexprep (strtrim (source), '\s+', ' '), '^.*/', ''); endif
  scratch = new_entry ('ob_library', empty_model (), default_params (), '');
  scratch = add_block (scratch, source, ['ob_library/' strrep(name, '/', '//')], varargin{:});
  % A Merge block has no branches to check before it is wired.
  % Standalone insertion has no source from which to inherit a clock.
  % Resolve it on the wired diagram, keeping parameter validation here.
  strict = ! any (strcmp (meta_kind (meta), {'Merge', 'ZeroOrderHold'})) ...
           && isempty (clock_parameter (meta));
  model = realize_model (scratch.model, strict);
  block = model.blocks(1);
  if (isstruct (block.value) && isfield (block.value, 'fir_spec'))
    % A standalone editor block has no wiring from which to infer sizes.
    spec = block.value.fir_spec;
    if (strcmpi (spec.source, 'Input port'))
      spec.taps = evaluate (block.simulink.Params.Coefficients, 'DiscreteFir', 'Coefficients');
    endif
    block.value = ob_fir_from_ports (spec);
  endif
  params = block.simulink.Params;
  rate = [0 0];
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), rate = model.sample_times(1, :); endif
  if (! isempty (slot)), templates{slot} = {block, params, rate}; endif
endfunction

function paths = unsupported_library_paths ()
  % Simulink R2026b library blocks that Octave Blocks cannot realize.
  paths = {'simulink/Sources/Signal Builder', 'simulink/Sources/Signal Editor', ...
           'simulink/Sinks/To File', 'simulink/Sinks/Stop Simulation', ...
           'simulink/Sinks/Floating Scope', 'simulink/Sinks/XY Graph', ...
           'simulink/Signal Routing/Bus Creator', 'simulink/Signal Routing/Bus Selector', ...
           'simulink/Commonly Used Blocks/Bus Creator', 'simulink/Commonly Used Blocks/Bus Selector', ...
           'simulink/Commonly Used Blocks/Data Type Conversion', ...
           'simulink/Continuous/Variable Transport Delay', ...
           'simulink/Lookup Tables/n-D Lookup Table', ...
           'simulink/Ports & Subsystems/For Each Subsystem', ...
           'simulink/Ports & Subsystems/For Iterator Subsystem', 'simulink/Ports & Subsystems/While Iterator Subsystem', ...
           'simulink/Ports & Subsystems/Model', 'simulink/Ports & Subsystems/Variant Subsystem', ...
           'simulink/User-Defined Functions/MATLAB Function', 'simulink/User-Defined Functions/S-Function'};
endfunction

function kind = meta_kind (meta)
  % Realization key; metadata saved before Kind existed used the BlockType.
  if (isfield (meta, 'Kind')), kind = meta.Kind; else kind = meta.BlockType; endif
endfunction

function aliases = param_aliases (kind)
  % Hidden Simulink parameter aliases accepted by get_param and set_param.
  aliases = struct ();
  if (strcmp (kind, 'Step')), aliases = struct ('Before', 'InitialValue', 'After', 'FinalValue');
  elseif (strcmp (kind, 'FunctionCallGenerator')), aliases = struct ('sample_time', 'SampleTime'); endif
endfunction

function field = param_field (meta, name)
  % Case-insensitive dialog parameter name (or alias) to its stored field.
  field = '';
  aliases = param_aliases (meta_kind (meta));
  names = fieldnames (aliases);
  alias = find (strcmpi (names, name), 1);
  if (! isempty (alias)), name = aliases.(names{alias}); endif
  fields = fieldnames (meta.Params);
  match = find (strcmpi (fields, name), 1);
  if (! isempty (match)), field = fields{match}; endif
endfunction

function params = selector_params (params)
  % The Selector parameters that the R2026b profile adds. Each cell array
  % parameter mirrors a text parameter; see sync_selector.
  added = struct ('IndexOptions', 'Index vector (dialog)', 'OutputSizeArray', '{''1''}', 'OutputSizes', '1', ...
                  'SampleTime', '-1', 'RuntimeRangeChecks', 'on');
  for field = fieldnames (added)'
    if (! isfield (params, field{1})), params.(field{1}) = added.(field{1}); endif
  endfor
endfunction

function pairs = selector_pairs ()
  pairs = {'IndexOptionArray', 'IndexOptions'; 'IndexParamArray', 'Indices'; 'OutputSizeArray', 'OutputSizes'};
endfunction

function params = sync_selector (params, field)
  % IndexOptions, Indices and OutputSizes list one entry per dimension,
  % separated by commas. Their Array parameters hold the same entries.
  pairs = selector_pairs ();
  k = find (strcmp (pairs, field), 1);
  if (isempty (k)), return; endif
  [row, side] = ind2sub (size (pairs), k);
  if (side == 1)
    list = params.(field);
    if (ischar (list)), list = evaluate (list, 'Selector', field); endif
    if (! iscell (list) || ! all (cellfun (@(entry) ischar (entry) || isnumeric (entry), list)))
      error ('ob_simulink:InvalidParameter', 'set_param: %s of a Selector block must be a cell array of text values', field);
    endif
    list = cellfun (@as_text, list(:)', 'UniformOutput', false);
    params.(pairs{row,2}) = strjoin (list, ',');
  else
    list = split_entries (params.(field));
  endif
  quote = @(text) ['''' strrep(text, '''', '''''') ''''];
  params.(pairs{row,1}) = ['{' strjoin(cellfun (quote, list, 'UniformOutput', false), ',') '}'];
endfunction

function list = split_entries (text)
  % Split at the commas outside brackets.
  depth = cumsum ((text == '[' | text == '(' | text == '{') - (text == ']' | text == ')' | text == '}'));
  cuts = [0 find(text == ',' & depth == 0) (numel (text) + 1)];
  list = arrayfun (@(k) strtrim (text(cuts(k)+1:cuts(k+1)-1)), 1:numel (cuts) - 1, 'UniformOutput', false);
endfunction

function spec = selector_spec (p, name)
  % Numeric form of the Selector parameters for ob_signal_block.
  p = selector_params (p);
  nd = evaluate (p.NumberOfDimensions, 'Selector', 'NumberOfDimensions');
  if (! isnumeric (nd) || ! isscalar (nd) || nd < 1 || nd != fix (nd))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Selector NumberOfDimensions must be a positive integer');
  elseif (nd > 2)
    error ('ob_simulink:UnsupportedFeature', 'Selector %s: signals have at most two dimensions here', name);
  endif
  modes = {'Zero-based', 'One-based'};
  base = find (strcmpi (modes, p.IndexMode), 1) - 1;
  if (isempty (base)), error ('ob_simulink:InvalidParameter', 'ob_simulink: Selector IndexMode must be Zero-based or One-based'); endif
  check_inherited_rate (p.SampleTime, 'Selector', name);
  known = {'Select all', 'Index vector (dialog)', 'Index vector (port)', 'Starting index (dialog)', ...
           'Starting index (port)', 'Starting and ending indices (port)'};
  entries = {split_entries(p.IndexOptions), split_entries(p.Indices), split_entries(p.OutputSizes)};
  fill = {'Index vector (dialog)', '1', '1'};
  for k = 1:3
    if (numel (entries{k}) > nd && k == 1)
      error ('ob_simulink:InvalidParameter', 'Selector %s has %d IndexOptions for %d dimensions', name, numel (entries{k}), nd);
    endif
    entries{k}(end+1:nd) = fill(k);
  endfor
  spec = struct ('kind', 'select', 'base', base, 'width', 0, 'options', {cell(1, nd)}, ...
                 'indices', {cell(1, nd)}, 'sizes', ones (1, nd), 'ports', 0);
  if (nd == 1)
    width = evaluate (p.InputPortWidth, 'Selector', 'InputPortWidth');
    if (! isequal (width, -1))
      if (! isnumeric (width) || ! isscalar (width) || width < 1 || width != fix (width))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Selector InputPortWidth must be -1 or a positive integer');
      endif
      spec.width = double (width);
    endif
  endif
  for d = 1:nd
    option = find (strcmpi (known, entries{1}{d}), 1);
    if (isempty (option))
      error ('ob_simulink:InvalidParameter', 'ob_simulink: Selector IndexOptions has the unknown entry ''%s''', entries{1}{d});
    elseif (option == 6)
      error ('ob_simulink:UnsupportedFeature', 'Selector %s: Starting and ending indices give a signal of variable size', name);
    endif
    spec.options{d} = {'all', 'vector', 'vector', 'start', 'start'}{option};
    spec.ports += any (option == [3 5]);
    if (any (option == [2 4]))
      index = double (evaluate (entries{2}{d}, 'Selector', 'Indices'));
      if (isequal (index, -1)), spec.options{d} = 'all'; continue; endif
      if (isempty (index) || ! isreal (index) || ! isvector (index) || any (! isfinite (index) | index != fix (index)) || any (index < base))
        error ('ob_simulink:InvalidParameter', 'Selector %s has the invalid Indices %s', name, entries{2}{d});
      endif
      spec.indices{d} = index(:)' + 1 - base;
    endif
    if (option >= 4)
      extent = double (evaluate (entries{3}{d}, 'Selector', 'OutputSizes'));
      if (! isscalar (extent) || ! isreal (extent) || ! isfinite (extent) || extent < 1 || extent != fix (extent))
        error ('ob_simulink:InvalidParameter', 'Selector %s has the invalid OutputSizes %s', name, entries{3}{d});
      endif
      spec.sizes(d) = extent;
      if (option == 4)
        if (! isscalar (spec.indices{d}))
          error ('ob_simulink:InvalidParameter', 'The starting index of Selector %s must be a scalar', name);
        endif
        spec.indices{d} += 0:extent-1;
        spec.options{d} = 'vector';
      endif
    endif
  endfor
endfunction

function check_inherited_rate (text, kind, name)
  if (! isequal (evaluate (text, kind, 'SampleTime'), -1))
    error ('ob_simulink:UnsupportedFeature', '%s block %s supports only an inherited sample time (-1)', kind, name);
  endif
endfunction

function value = signal_interface (spec, inputs)
  % The ports and the clock of a block whose body ob_signal_block builds
  % later, from the widths of its inputs.
  value = ob_mux (inputs, ones (1, inputs));
  if (isfield (spec, 'rate') && spec.rate(1) > 0)
    value = ob_hold_builder_output (value, find (strcmp ({value.blocks.type}, 'Outport')), 0, spec.rate);
  endif
  value.signal_spec = spec;
endfunction

function value = bus_block (p, kind, name)
  % The ports and settings of a Bus Creator or Bus Selector. Its wiring
  % depends on the rest of the diagram (ob_resolve_buses).
  if (! ob_r2026b ())
    error ('ob_simulink:UnsupportedFeature', '%s blocks need ob_simulink (''compatibility'', ''R2026b'')', kind);
  endif
  choices = struct ('OutputAsBus', {{'on', 'off'}}, 'NonVirtualBus', {{'on', 'off'}}, 'InheritFromInputs', {{'on', 'off'}}, ...
                    'DisplayOption', {{'none', 'signals', 'bar'}});
  for field = fieldnames (choices)'
    if (isfield (p, field{1}) && ! any (strcmpi (p.(field{1}), choices.(field{1}))))
      error ('ob_simulink:InvalidParameter', '%s of %s must be one of: %s', field{1}, name, strjoin (choices.(field{1}), ', '));
    endif
  endfor
  if (strcmp (kind, 'BusSelector'))
    items = bus_items (p.OutputSignals, name);
    joined = is_true (p.OutputAsBus);
    value = bus_interface (1, max (1, numel (items) * ! joined));
    value.bus_outputs = items;
    value.output_as_bus = joined;
    return;
  elseif (is_true (p.NonVirtualBus))
    error ('ob_simulink:UnsupportedFeature', 'Bus Creator %s makes virtual buses only; set NonVirtualBus to off', name);
  elseif (! strcmpi (strtrim (p.OutDataTypeStr), 'Inherit: auto'))
    error ('ob_simulink:UnsupportedFeature', 'Bus Creator %s has the output type ''%s''; only ''Inherit: auto'' is supported, without a bus object', ...
           name, p.OutDataTypeStr);
  endif
  % Inputs is a number of ports or a list of names. Simulink does not
  % evaluate it as an expression.
  text = strtrim (p.Inputs);
  names = {};
  if (! isempty (regexp (text, '^[-+]?\d+$', 'once')))
    count = str2double (text);
  else
    names = regexprep (strtrim (strsplit (text, ',', 'CollapseDelimiters', false)), '^''(.*)''$', '$1');
    count = numel (names);
  endif
  if (count < 1)
    error ('ob_simulink:InvalidParameter', 'Inputs of Bus Creator %s must be a positive number of ports or a list of names', name);
  endif
  value = bus_interface (count, 1);
  value.bus_inputs = names;
endfunction

function items = bus_items (text, name)
  items = strtrim (strsplit (text, ',', 'CollapseDelimiters', false));
  if (any (cellfun (@(item) any (cellfun (@isempty, strsplit (item, '.', 'CollapseDelimiters', false))), items)))
    error ('ob_simulink:InvalidParameter', 'OutputSignals of Bus Selector %s must be names separated by commas', name);
  endif
endfunction

function value = bus_interface (inputs, outputs)
  value = ob_builder_block ();
  for k = 1:inputs
    value = ob_builder_block (value, 'Inport', k, sprintf ('u%d', k), .1, 1 - k / (inputs + 1));
  endfor
  for k = 1:outputs
    value = ob_builder_block (value, 'Outport', k, sprintf ('y%d', k), .9, 1 - k / (outputs + 1), 1);
  endfor
endfunction

function model = restore_buses (model, carried)
  % Undo ob_resolve_buses in a loaded diagram. When hidden blocks CARRIED
  % signals of a bus, the settings of their ports are left and the numbers
  % of the remaining ports can have gaps.
  for kind = {'Inport', 'Outport'}
    if (! carried), break; endif
    ids = find (strcmp ({model.blocks.type}, kind{1}));
    [kept, order] = sort ([model.blocks(ids).value]);
    if (isempty (ids)), continue; endif
    for k = 1:numel (ids), model.blocks(ids(order(k))).value = k; endfor
    if (strcmp (kind{1}, 'Inport') && isfield (model, 'port_shapes'))
      model.port_shapes = model.port_shapes(kept(kept <= numel (model.port_shapes)));
    elseif (strcmp (kind{1}, 'Outport') && isfield (model, 'execution'))
      for field = {'initial_outputs', 'outputs'}
        if (isfield (model.execution, field{1}) && iscell (model.execution.(field{1})) && numel (model.execution.(field{1})) >= kept(end))
          model.execution.(field{1}) = model.execution.(field{1})(kept);
        endif
      endfor
    endif
  endfor
  if (! isfield (model.blocks, 'simulink')), return; endif
  for id = find (cellfun (@(meta) isstruct (meta) && isfield (meta, 'BusSignals'), {model.blocks.simulink}))
    model.blocks(id).simulink = rmfield (model.blocks(id).simulink, 'BusSignals');
  endfor
  marked = find (cellfun (@(meta) isstruct (meta) && isfield (meta, 'BusPorts'), {model.blocks.simulink}));
  if (isempty (marked)), return; endif
  edges = ob_edges (model);
  for id = marked
    meta = model.blocks(id).simulink;
    from = edges(:,1) == id & edges(:,2) <= numel (meta.BusPorts.out);
    edges(from,2) = meta.BusPorts.out(edges(from,2));
    into = edges(:,3) == id & edges(:,4) <= numel (meta.BusPorts.in);
    edges(into,4) = meta.BusPorts.in(edges(into,4));
    if (isfield (meta, 'BusBlock'))
      meta.Kind = meta.BusBlock;
      meta = rmfield (meta, 'BusBlock');
      model.blocks(id).value = bus_interface (max (meta.BusPorts.in), max (meta.BusPorts.out));
    endif
    model.blocks(id).simulink = rmfield (meta, 'BusPorts');
  endfor
  model.edges = unique (edges, 'rows', 'stable');
endfunction

function model = resolve_buses (model, strict)
  try
    resolved = ob_resolve_buses (model);
    if (isequaln (resolved, model)), return; endif
    model = initial_bus_outputs (resolved, strict);
  catch err
    if (strict), rethrow (err); endif    % still being wired
  end_try_catch
endfunction

function model = initial_bus_outputs (model, strict)
  % An Outport with InitialOutput [] can take its first value through a bus,
  % whose wiring was not known when the bodies were realized.
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    if (is_masked (model.blocks(id))), continue; endif
    body = initial_bus_outputs (model.blocks(id).value, strict);
    if (! strcmp (ob_execution_mode (body), 'virtual'))
      body.execution.initial_outputs = ob_execution_options (conditional_outputs (body, strict), false).initial_outputs;
    endif
    model.blocks(id).value = body;
  endfor
endfunction

function spec = reshape_spec (p, name)
  spec = struct ('kind', 'reshape', 'shape', []);
  switch (lower (p.OutputDimensionality))
    case '1-d array', spec.shape = 'vector';
    case 'column vector (2-d)', spec.shape = 'column';
    case 'row vector (2-d)', spec.shape = 'row';
    case 'derive from reference input port', spec.shape = [];
    case 'customize'
      spec.shape = signal_dimensions (evaluate (p.OutputDimensions, 'Reshape', 'OutputDimensions'), 'OutputDimensions', name);
    otherwise
      error ('ob_simulink:InvalidParameter', 'ob_simulink: Reshape has the unknown OutputDimensionality ''%s''', p.OutputDimensionality);
  endswitch
endfunction

function value = signal_dimensions (value, field, name)
  if (! isnumeric (value) || ! isreal (value) || ! isvector (value) || any (value < 1 | value != fix (value) | ! isfinite (value)))
    error ('ob_simulink:InvalidParameter', '%s of %s must be positive integers', field, name);
  elseif (numel (value) > 2)
    error ('ob_simulink:UnsupportedFeature', '%s of %s: signals have at most two dimensions here', field, name);
  endif
  value = double (value(:)');
endfunction

function value = conversion_body (p, name)
  % Signals stay double. An integer type rounds and then wraps or saturates.
  B = @ob_builder_block;
  type = strtrim (p.OutDataTypeStr);
  value = B ();
  [value, y] = B (value, 'Inport', 1, 'u', .05, .5);
  limits = integer_range (type);
  if (any (strcmp (type, {'boolean', 'logical'})))
    [value, y] = B (value, 'Function', [], 'sign', .4, .5, y);
    [value, y] = B (value, 'Function', [], 'abs', .6, .5, y);
  elseif (any (strcmp (type, {'double', 'Inherit: Inherit via back propagation', 'Inherit: auto'})))
    [value, y] = B (value, 'Gain', 1, 'Copy', .5, .5, y);
  elseif (isempty (limits))
    error ('ob_simulink:UnsupportedFeature', ['OutDataTypeStr of %s: %s is not supported; use double, boolean, ' ...
           'int8, uint8, int16, uint16, int32 or uint32'], name, type);
  else
    switch (lower (p.RndMeth))
      case 'floor', [value, y] = B (value, 'Function', [], 'floor', .2, .5, y);
      case 'ceiling', [value, y] = B (value, 'Function', [], 'ceil', .2, .5, y);
      case 'round', [value, y] = B (value, 'Function', [], 'round', .2, .5, y);
      case {'zero', 'simplest'}
        [value, side] = B (value, 'Function', [], 'sign', .15, .6, y);
        [value, y] = B (value, 'Function', [], 'abs', .15, .4, y);
        [value, y] = B (value, 'Function', [], 'floor', .2, .4, y);
        [value, y] = B (value, 'Function', [], 'times', .25, .5, [y side]);
      case {'nearest', 'convergent'}
        input = y;
        [value, half] = B (value, 'Constant', .5, 'Half', .1, .7);
        [value, y] = B (value, 'Sum', [], 'Shift', .15, .5, [y half]);
        [value, y] = B (value, 'Function', [], 'floor', .2, .5, y);
        if (strcmpi (p.RndMeth, 'convergent'))
          % A tie went up; take 1 off when that gave an odd number.
          [value, step] = B (value, 'Function', [], 'minus', .25, .7, [y input]);
          [value, step] = B (value, 'Function', [], 'minus', .28, .7, [step half]);
          [value, step] = B (value, 'Function', [], 'abs', .3, .7, step);
          [value, step] = B (value, 'Function', [], 'ceil', .32, .7, step);
          [value, one] = B (value, 'Constant', 1, 'One', .3, .8);
          [value, tie] = B (value, 'Function', [], 'minus', .35, .7, [one step]);
          [value, even] = B (value, 'Gain', .5, 'Halve', .3, .9, y);
          [value, even] = B (value, 'Function', [], 'floor', .33, .9, even);
          [value, even] = B (value, 'Gain', 2, 'Even', .35, .9, even);
          [value, odd] = B (value, 'Function', [], 'minus', .38, .9, [y even]);
          [value, odd] = B (value, 'Function', [], 'times', .4, .8, [odd tie]);
          [value, y] = B (value, 'Function', [], 'minus', .43, .5, [y odd]);
        endif
      otherwise
        error ('ob_simulink:InvalidParameter', 'ob_simulink: %s has the unknown RndMeth ''%s''', name, p.RndMeth);
    endswitch
    if (is_true (p.SaturateOnIntegerOverflow))
      [value, y] = B (value, 'Saturation', limits, 'Range', .7, .5, y);
    else
      span = limits(2) - limits(1) + 1;
      [value, low] = B (value, 'Constant', -limits(1), 'Low', .5, .8);
      [value, turns] = B (value, 'Sum', [], 'From low', .55, .7, [y low]);
      [value, turns] = B (value, 'Gain', 1 / span, 'Ranges', .6, .7, turns);
      [value, turns] = B (value, 'Function', [], 'floor', .65, .7, turns);
      [value, turns] = B (value, 'Gain', span, 'Wrapped', .7, .7, turns);
      [value, y] = B (value, 'Function', [], 'minus', .8, .5, [y turns]);
    endif
  endif
  value = B (value, 'Outport', 1, 'y', .95, .5, y);
endfunction

function limits = integer_range (type)
  limits = [];
  if (any (strcmp (type, {'int8', 'uint8', 'int16', 'uint16', 'int32', 'uint32'})))
    limits = double ([intmin(type) intmax(type)]);
  endif
endfunction

function check_specification (p, name)
  % The settings of a Signal Specification block that cannot hold here.
  fixed = {'OutDataTypeStr', {'Inherit: auto', 'double'}; ...
           'VarSizeSig', {'Inherit', 'No'}; 'SignalType', {'auto', 'real'}; 'BusOutputAsStruct', {'off'}};
  for k = 1:rows (fixed)
    if (! any (strcmpi (strtrim (p.(fixed{k,1})), fixed{k,2})))
      error ('ob_simulink:UnsupportedFeature', 'Signal Specification %s supports %s = %s only', ...
             name, fixed{k,1}, strjoin (fixed{k,2}, ' or '));
    endif
  endfor
endfunction

function check_integer_use (diagrams, owners)
  % Simulink computes with the integer output of a Data Type Conversion in
  % that type; signals are double here. Refuse a block whose result can
  % depend on that. DIAGRAMS{k+1} is the body of block OWNERS(k).
  model = diagrams{end};
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    block = model.blocks(id);
    if (is_call_kind (block, {'DataTypeConversion'}))
      type = strtrim (block.simulink.Params.OutDataTypeStr);
      if (! isempty (integer_range (type))), follow_integer (diagrams, owners, id, 1, {}, block.name, type); endif
    elseif (! is_masked (block))
      check_integer_use ([diagrams {block.value}], [owners id]);
    endif
  endfor
endfunction

function seen = follow_integer (diagrams, owners, id, port, seen, name, type)
  key = sprintf ('%d ', owners, id, port);
  if (any (strcmp (seen, key))), return; endif
  seen{end+1} = key;
  model = diagrams{end};
  edges = ob_edges (model);
  % These pass a value on, or use it without computing in its type.
  route = {'Mux', 'Demux', 'VectorConcatenate', 'Reshape', 'PermuteDimensions', 'Squeeze', 'SignalConversion', 'BusToVector', ...
           'SignalSpecification', 'UnitDelay', 'ZeroOrderHold', 'Memory', 'Delay', 'RateTransition', 'Merge'};
  ends = {'DataTypeConversion', 'Scope', 'Display', 'Terminator', 'StopSimulation', 'ToWorkspace', 'If', 'SwitchCase', 'Width', ...
          'ForIterator', 'WhileIterator', 'Logic'};
  for line = edges(edges(:,1) == id & edges(:,2) == port,:)'
    target = model.blocks(line(3));
    input = line(4);
    if (strcmp (target.type, 'Outport'))
      if (! isempty (owners))
        seen = follow_integer (diagrams(1:end-1), owners(1:end-1), owners(end), target.value, seen, name, type);
      endif
    elseif (strcmp (target.type, 'Goto'))
      for level = 1:numel (diagrams)
        blocks = diagrams{level}.blocks;
        for from = find (strcmp ({blocks.type}, 'From'))
          if (isequal (blocks(from).value, target.value))
            seen = follow_integer (diagrams(1:level), owners(1:level-1), from, 1, seen, name, type);
          endif
        endfor
      endfor
    elseif (strcmp (target.type, 'Subsystem') && ! is_masked (target))
      inner = target.value;
      into = find (strcmp ({inner.blocks.type}, 'Inport') & cellfun (@(v) isequal (v, input), {inner.blocks.value}));
      if (! isempty (into))
        seen = follow_integer ([diagrams {inner}], [owners line(3)], into, 1, seen, name, type);
      endif
    elseif (is_call_kind (target, route) || (is_call_kind (target, {'Selector'}) && input == 1) ...
            || (is_call_kind (target, {'Switch', 'ManualSwitch'}) && input != 2) ...
            || (is_call_kind (target, {'MultiPortSwitch', 'IndexVector'}) && input > 1))
      if (is_call_kind (target, {'Reshape'}) && input == 2), continue; endif
      [unused, count] = ob_block_ports (target);
      for out = 1:count, seen = follow_integer (diagrams, owners, line(3), out, seen, name, type); endfor
    elseif (! is_call_kind (target, [ends {'Selector', 'MultiPortSwitch', 'IndexVector'}]))
      names = display_names (model);
      error ('ob_simulink:UnsupportedFeature', ['Block %s would compute with the %s output of %s. Signals are double here, so its ' ...
             'result could differ; convert the signal back to double first'], names{line(3)}, type, name);
    endif
  endfor
endfunction

function meta = upgrade_meta (meta)
  % Bring metadata saved before the Simulink R2026b names (no Kind or
  % MaskType, Step Before/After, Ramp Slope/Start, Rate Limiter SampleTime)
  % up to date, so older .mat models keep loading with unchanged behaviour.
  if (isfield (meta, 'Kind')), return; endif
  kind = meta.BlockType; p = meta.Params; mask_type = '';
  rename = @(p, old, new) setfield (rmfield (p, old), new, p.(old));
  switch (kind)
    case 'Step'
      if (isfield (p, 'Before')), p = rename (p, 'Before', 'InitialValue'); endif
      if (isfield (p, 'After')), p = rename (p, 'After', 'FinalValue'); endif
      if (! isfield (p, 'SampleTime')), p.SampleTime = '0'; endif
    case 'Ramp'
      meta.BlockType = 'SubSystem'; mask_type = 'Ramp';
      if (isfield (p, 'Slope')), p = rename (p, 'Slope', 'slope'); endif
      if (isfield (p, 'Start')), p = rename (p, 'Start', 'start'); endif
    case 'PIDController'
      meta.BlockType = 'SubSystem'; mask_type = 'PID 1dof';
    case 'Gain'
      % Gains used to multiply as matrices.
      if (! isfield (p, 'Multiplication')), p.Multiplication = 'Matrix(K*u)'; endif
    case 'Lookup_n-D'
      if (! isfield (p, 'InterpMethod')), p.InterpMethod = 'Linear point-slope'; endif
    case 'RateLimiter'
      if (isfield (p, 'SampleTime')), p = rename (p, 'SampleTime', 'OctaveSampleTime'); endif
      if (! isfield (p, 'SampleTimeMode')), p.SampleTimeMode = 'inherited'; endif
    case 'ToWorkspace'
      if (! isfield (p, 'SaveFormat')), p.SaveFormat = 'Structure With Time'; endif
  endswitch
  meta.Params = p; meta.MaskType = mask_type; meta.Kind = kind;
endfunction

function value = evaluate (text, block_type, name)
  % Dialog parameters are Octave expressions evaluated in the base workspace.
  if (ischar (text))
    try
      value = evalin ('base', text);
    catch err
      error ('ob_simulink:InvalidParameter', 'ob_simulink: %s parameter %s = ''%s'' cannot be evaluated: %s', ...
             block_type, name, text, err.message);
    end_try_catch
  else
    value = text;
  endif
endfunction

function id = for_each_block (model)
  % Number of the For Each block in a diagram, or 0.
  id = 0;
  if (! isfield (model.blocks, 'simulink')), return; endif
  id = find (cellfun (@(meta) isstruct (meta) && isfield (meta, 'Kind') && strcmp (meta.Kind, 'ForEach'), {model.blocks.simulink}), 1);
  if (isempty (id)), id = 0; endif
endfunction

function model = match_partitions (model, type = '', removed = 0)
  % A For Each block has one entry per Inport or Outport of its subsystem.
  id = for_each_block (model);
  if (id == 0), return; endif
  params = model.blocks(id).simulink.Params;
  inputs = {'InputPartition', 'InputPartitionDimension', 'InputPartitionWidth', 'InputPartitionOffset'};
  defaults = {'off', '1', '1', '0', '1'};
  fields = [inputs {'OutputConcatenationDimension'}];
  for k = 1:numel (fields)
    kind = 'Inport';
    if (k == numel (fields)), kind = 'Outport'; endif
    list = params.(fields{k});
    if (strcmp (kind, type) && removed <= numel (list)), list(removed) = []; endif
    count = sum (strcmp ({model.blocks.type}, kind));
    list(end+1:count) = defaults(k);
    params.(fields{k}) = reshape (list(1:count), [], 1);
  endfor
  model.blocks(id).simulink.Params = params;
endfunction

function list = partition_values (value, current, field, label)
  % A cell array parameter of a For Each block.
  if (! iscellstr (value) || numel (value) != numel (current))
    error ('ob_simulink:InvalidParameter', 'set_param: %s of %s must be a cell array with %d text values, one per port', ...
           field, label, numel (current));
  endif
  list = value(:);
  if (strcmp (field, 'InputPartition') && ! all (ismember (list, {'on', 'off'})))
    error ('ob_simulink:InvalidParameter', 'set_param: each value of InputPartition of %s must be on or off', label);
  endif
endfunction

function spec = partition_spec (params, name)
  % Numeric form of the For Each parameters for ob_expand_initial_outputs.
  number = @(field, low) cellfun (@(text) partition_number (text, field, name, low), params.(field)(:)');
  spec = struct ('partition', strcmp (params.InputPartition(:)', 'on'), ...
                 'dimension', number ('InputPartitionDimension', 1), 'width', number ('InputPartitionWidth', 1), ...
                 'offset', number ('InputPartitionOffset', -Inf), ...
                 'join', number ('OutputConcatenationDimension', 1), ...
                 'iterations', partition_number (params.SpecifiedNumIters, 'SpecifiedNumIters', name, -1));
  if (! any (spec.partition))
    error ('ob_simulink:InvalidParameter', 'At least one input must be partitioned in the For Each block %s', name);
  elseif (any (spec.width + spec.offset < 1))
    error ('ob_simulink:InvalidParameter', 'InputPartitionWidth plus InputPartitionOffset of %s must be positive', name);
  elseif (spec.iterations == 0)
    error ('ob_simulink:InvalidParameter', 'SpecifiedNumIters of %s must be -1 or a positive integer', name);
  endif
endfunction

function value = partition_number (text, field, name, low)
  value = double (evaluate (text, 'ForEach', field));
  if (! isreal (value) || ! isscalar (value) || ! isfinite (value) || value != fix (value) || value < low)
    error ('ob_simulink:InvalidParameter', '%s of %s has the invalid value %s', field, name, text);
  endif
endfunction

function check_for_each (model, label)
  % What the body of a For Each Subsystem cannot contain yet.
  if (isfield (model, 'simulink_ports') || ! strcmp (ob_execution_mode (model), 'virtual'))
    error ('ob_simulink:UnsupportedFeature', 'The For Each Subsystem %s cannot be conditional or atomic', label);
  endif
  id = for_each_block (model);
  if (is_hidden_index (model.blocks(id)) && any (ob_edges (model)(:,1) == id))
    error ('ob_simulink:InvalidParameter', '%s/%s has no output while ShowIterationIndex is off', label, model.blocks(id).name);
  endif
  check_repeated_body (model, label);
endfunction

function check_repeated_body (model, label)
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    name = [label '/' block.name];
    if (is_call_kind (block, {'ToWorkspace', 'FromWorkspace'}) || strcmp (block.type, 'Scope'))
      error ('ob_simulink:UnsupportedFeature', 'Block %s is not supported in a For Each Subsystem', name);
    elseif (is_call_kind (block, {'Goto'}) && ! strcmp (block.simulink.Params.TagVisibility, 'local'))
      error ('ob_simulink:UnsupportedFeature', 'Goto block %s in a For Each Subsystem must be local', name);
    elseif (strcmp (block.type, 'Subsystem') && ! is_masked (block))
      check_repeated_body (block.value, name);
    endif
  endfor
endfunction

function id = iterator_block (model)
  % Number of the For Iterator or While Iterator block in a diagram, or 0.
  id = 0;
  if (! isfield (model.blocks, 'simulink')), return; endif
  id = find (cellfun (@(meta) isstruct (meta) && isfield (meta, 'Kind') ...
                              && any (strcmp (meta.Kind, {'ForIterator', 'WhileIterator'})), {model.blocks.simulink}), 1);
  if (isempty (id)), id = 0; endif
endfunction

function [value, spec] = iterator_ports (params, kind)
  % The ports of an iterator block, and its settings for ob_unroll_iterator.
  option = @(field, choices) find (strcmp (params.(field), choices), 1) - 1;
  names = struct ('ResetStates', {{'held', 'reset'}}, 'ShowIterationPort', {{'off', 'on'}});
  if (strcmp (kind, 'ForIterator'))
    names.IterationSource = {'internal', 'external'}; names.ExternalIncrement = {'off', 'on'};
    names.IndexMode = {'Zero-based', 'One-based'};
    type = 'IterationVariableDataType'; limit = 'IterationLimit';
  else
    names.WhileBlockType = {'while', 'do-while'};
    type = 'OutputDataType'; limit = 'MaxIters';
  endif
  names.(type) = {'int32', 'uint32', 'int16', 'uint16', 'int8', 'uint8', 'double'};
  chosen = struct ();
  for field = fieldnames (names)'
    chosen.(field{1}) = option (field{1}, names.(field{1}));
    if (isempty (chosen.(field{1})))
      error ('ob_simulink:InvalidParameter', 'ob_simulink: %s of a %s block must be %s', ...
             field{1}, kind, strjoin (names.(field{1}), ', '));
    endif
  endfor
  spec = struct ('count', NaN, 'first', 1, 'while', strcmp (kind, 'WhileIterator'), 'always', false, ...
                 'reset', chosen.ResetStates == 1, 'type', params.(type));
  inputs = 0;
  if (! spec.while && chosen.ExternalIncrement)
    error ('ob_simulink:UnsupportedFeature', 'A For Iterator block does not support ExternalIncrement yet');
  elseif (! spec.while && chosen.IterationSource)
    inputs = 1;
  else
    count = double (evaluate (params.(limit), kind, limit));
    if (isequal (count, -1) && spec.while)
      error ('ob_simulink:UnsupportedFeature', 'A While Iterator block needs a finite MaxIters');
    elseif (! isreal (count) || ! isscalar (count) || ! isfinite (count) || count < 0 || count != fix (count))
      error ('ob_simulink:InvalidParameter', 'ob_simulink: %s of a %s block must be a nonnegative integer', limit, kind);
    elseif (spec.while && chosen.WhileBlockType == 1 && count == 0)
      error ('ob_simulink:InvalidParameter', 'ob_simulink: MaxIters of a do-while WhileIterator block must be positive');
    endif
    spec.count = count;
  endif
  if (spec.while)
    spec.always = chosen.WhileBlockType == 1 && spec.count > 0;
    inputs = 2 - chosen.WhileBlockType;
  else
    spec.first = chosen.IndexMode;
    spec.always = spec.count > 0;
  endif
  value = ob_builder_block ();
  for k = 1:inputs, value = ob_builder_block (value, 'Inport', k, sprintf ('u%d', k), .1, k / 3); endfor
  [value, id] = ob_builder_block (value, 'Constant', 0, 'Iteration', .5, .5);
  if (chosen.ShowIterationPort)
    value = ob_builder_block (value, 'Outport', 1, 'y', .9, .5, id);
  endif
endfunction

function [body, source] = prepare_iterator (parent, id, label)
  % Check the body of an iterator subsystem, block ID of PARENT, and fill
  % in the settings that depend on its surroundings. SOURCE is the block
  % and port that give the initial condition of a while loop.
  body = parent.blocks(id).value;
  source = [];
  control = iterator_block (body);
  name = [label '/' body.blocks(control).name];
  if (isfield (body, 'simulink_ports') || ! strcmp (ob_execution_mode (body), 'virtual'))
    error ('ob_simulink:UnsupportedFeature', 'The iterator subsystem %s cannot have other control ports', label);
  elseif (for_each_block (body))
    error ('ob_simulink:UnsupportedFeature', 'The iterator subsystem %s cannot contain a For Each block', label);
  endif
  spec = body.blocks(control).simulink.IteratorSpec;
  body = ground_inputs (body, control);
  edges = ob_edges (body);
  port = 0;
  if (spec.while && ! spec.always && strcmp (body.blocks(control).simulink.Params.WhileBlockType, 'while')), port = 2;
  elseif (! spec.while && isnan (spec.count)), port = 1; endif
  if (port > 0)
    into = edges(edges(:,3) == control & edges(:,4) == port,1);
    outer = ob_edges (parent);
    if (! isempty (into) && strcmp (body.blocks(into).type, 'Inport'))
      source = outer(outer(:,3) == id & outer(:,4) == body.blocks(into).value,1:2);
    endif
    if (isempty (source))
      error ('ob_simulink:UnsupportedFeature', 'Input %d of %s must come directly from an input port of %s', port, name, label);
    endif
  endif
  if (port == 1)
    limit = parent.blocks(source(1));
    if (! strcmp (limit.type, 'Constant') || is_call_kind (limit, {'ForIterator'}) || ! isscalar (limit.value))
      error ('ob_simulink:UnsupportedFeature', ...
             'The external iteration limit of %s must come from a scalar Constant block', name);
    endif
    spec.count = max (0, floor (double (limit.value)));
    spec.always = spec.count > 0;
    source = [];
  endif
  if (! strcmp (spec.type, 'double') && spec.count + spec.first - 1 > intmax (spec.type))
    error ('ob_simulink:InvalidParameter', 'The iteration number of %s does not fit in %s', name, spec.type);
  endif
  spec.name = name;
  body.blocks(control).simulink.IteratorSpec = spec;
  body = check_iterated_body (body, label);
endfunction

function model = ground_inputs (model, id)
  % An open input of a loop reads zero. open_inputs has done this before a
  % simulation, but not before a query of sample times.
  for port = 1:ob_block_ports (model.blocks(id))
    edges = ob_edges (model);
    if (any (edges(:,3) == id & edges(:,4) == port)), continue; endif
    [model, zero] = add_hidden (model, 'Constant', 0, sprintf ('Open input %d of %s', port, model.blocks(id).name));
    model.edges = [edges; zero 1 id port];
  endfor
endfunction

function body = check_iterated_body (body, label)
  % All blocks run at the clock of the loop. One iteration takes no time.
  for id = 1:numel (body.blocks)
    block = body.blocks(id);
    name = [label '/' block.name];
    meta = block_meta (block);
    kind = '';
    if (! isempty (meta)), kind = meta_kind (meta); endif
    if (isstruct (meta) && isfield (meta, 'Params'))
      fields = fieldnames (meta.Params);
      for k = find (ismember (lower (fields), {'sampletime', 'sample_time', 'samptime', 'tsamp', 'systemsampletime'}))'
        if (strcmp (kind, 'Constant')), continue; endif
        timing = evaluate (meta.Params.(fields{k}), kind, fields{k});
        if (isnumeric (timing) && ! isempty (timing) && isfinite (timing(1)) && timing(1) >= 0)
          error ('ob_simulink:ActionSampleTime', ...
                 'Sample time %s of %s is not allowed inside an iterator subsystem; use -1', meta.Params.(fields{k}), name);
        endif
      endfor
    endif
    if (any (strcmp (block.type, {'Time', 'Step', 'Integrator', 'Limited Integrator', 'Transport Delay'})) || follows_steps (meta))
      error ('ob_simulink:ActionSampleTime', '%s is not allowed inside an iterator subsystem', name);
    elseif (strcmp (kind, 'StopSimulation'))
      error ('ob_simulink:UnsupportedFeature', 'Stop Simulation block %s is not supported in an iterator subsystem; place it outside', name);
    elseif (strcmp (block.type, 'Discrete Integrator'))
      error ('ob_simulink:UnsupportedFeature', '%s needs the time between its updates, but an iteration takes no time', name);
    elseif (strcmp (kind, 'Goto') && ! strcmp (meta.Params.TagVisibility, 'local'))
      error ('ob_simulink:UnsupportedFeature', 'Goto block %s in an iterator subsystem must be local', name);
    elseif (strcmp (kind, 'Terminator'))
      body.blocks(id).type = 'Gain'; body.blocks(id).value = 1;
    elseif (strcmp (block.type, 'Outport'))
      if (isfield (meta, 'Params') && isfield (meta.Params, 'InitialOutput'))
        text = strtrim (meta.Params.InitialOutput);
        body.blocks(id).simulink.InitialValue = 0;
        if (! strcmp (text, '[]')), body.blocks(id).simulink.InitialValue = double (evaluate (text, 'Outport', 'InitialOutput')); endif
      endif
    elseif (strcmp (block.type, 'Subsystem'))
      if (waits_for_clock (block))
        if (strcmp (kind, 'DiscreteDerivative'))
          error ('ob_simulink:UnsupportedFeature', '%s needs the time between its updates, but an iteration takes no time', name);
        endif
        [~, block.value] = clocked_body (meta, 1);
        block.value = clear_clocks (block.value);
        body.blocks(id) = block;
      endif
      child = block.value;
      if (any (strcmp (kind, {'If', 'SwitchCase'}))), check_action_outputs (body, ob_edges (body), id); endif
      if (strcmp (kind, 'Merge'))
        body.blocks(id).value.initial = merged_branch_check (body, id, name);
      elseif (is_masked (block) && (strcmp (kind, 'FunctionCallSplit') ...
          || any (isfield (child, {'fir_spec', 'delay_history', 'external_initial_storage', 'single_channel'}))))
        error ('ob_simulink:UnsupportedFeature', '%s block %s is not supported in an iterator subsystem', kind, name);
      elseif (isfield (child, 'simulink_ports') || ! (strcmp (ob_execution_mode (child), 'virtual') || is_held_branch (body, id)))
        error ('ob_simulink:UnsupportedFeature', ...
               'Conditional subsystem %s is not supported in an iterator subsystem; use an enabled or action subsystem that holds its states and outputs', name);
      elseif (! is_masked (block) && for_each_block (child))
        error ('ob_simulink:UnsupportedFeature', 'For Each Subsystem %s is not supported in an iterator subsystem', name);
      elseif (! is_masked (block) && iterator_block (child))
        body.blocks(id).value = prepare_iterator (body, id, name);
      elseif (! any (strcmp (kind, {'ForIterator', 'WhileIterator'})))
        body.blocks(id).value = check_iterated_body (child, name);
      endif
    elseif (strcmp (block.type, 'Rate Transition') && ! any (strcmp (kind, {'', 'ZeroOrderHold'})) ...
            || ! any (strcmp (block.type, {'Constant', 'Gain', 'Sum', 'Product', 'Function', 'Switch', 'Saturation', 'Dead Zone', ...
                                           'Unit Delay', 'Rate Transition', 'Inport', 'Goto', 'From', 'Multiple Function', 'Function Output'})))
      error ('ob_simulink:UnsupportedFeature', 'Block %s is not supported in an iterator subsystem', name);
    endif
  endfor
endfunction

function yes = is_held_branch (model, id)
  % An enabled or action subsystem without anything that resets.
  block = model.blocks(id);
  options = ob_execution_options (block.value, false);
  yes = strcmp (options.mode, 'enabled') && strcmp (options.states, 'held') ...
        && all (strcmp (options.outputs, 'held')) && ! is_called_block (block);
  if (yes && is_action_block (block)), check_activation (model, ob_edges (model), id); endif
endfunction

function initial = merged_branch_check (model, id, name)
  % The branches of a Merge in an iterator subsystem. Returns InitialOutput.
  edges = ob_edges (model);
  for source = edges(edges(:,3) == id,1)'
    branch = model.blocks(source);
    if (! strcmp (branch.type, 'Subsystem') || is_masked (branch) || ! is_held_branch (model, source))
      error ('ob_simulink:ActionConnection', 'The inputs of Merge block %s must come directly from action or enabled subsystems', name);
    elseif (sum (edges(:,1) == source & edges(:,3) != id) > 0)
      error ('ob_simulink:ActionConnection', 'The signals into Merge block %s cannot branch', name);
    endif
  endfor
  text = strtrim (model.blocks(id).simulink.Params.InitialOutput);
  initial = 0;
  if (! strcmp (text, '[]')), initial = double (evaluate (text, 'Merge', 'InitialOutput')); endif
endfunction

function text = as_text (value)
  if (ischar (value)), text = value;
  elseif (isnumeric (value) || islogical (value)), text = mat2str (value, 17);
  else error ('ob_simulink:InvalidParameter', 'ob_simulink: parameter values must be text or numeric');
  endif
endfunction

function params = pid_state_params (params)
  % The parameters of the R2026b profile. Those already set are kept, so a
  % saved block gets the defaults of the ones that it does not have.
  defaults = {'Controller', 'PID'; 'IntegratorMethod', 'Forward Euler'; 'FilterMethod', 'Forward Euler'; ...
              'UseFilter', 'on'; 'InitialConditionForIntegrator', '0'; 'InitialConditionForFilter', '0'; ...
              'DifferentiatorICPrevScaledInput', '0'; 'ExternalReset', 'none'; 'TrackingMode', 'off'; 'Kt', '1'; ...
              'AntiWindupMode', 'none'; 'Kb', '1'};
  for k = 1:rows (defaults)
    if (! isfield (params, defaults{k,1})), params.(defaults{k,1}) = defaults{k,2}; endif
  endfor
endfunction

function methods = pid_methods ()
  methods = {'Forward Euler', 'Backward Euler', 'Trapezoidal'};
endfunction

function modes = pid_resets ()
  modes = {'none', 'rising', 'falling', 'either', 'level'};
endfunction

function yes = needs_pid_period (p)
  % With these settings the sample period has to be known when the block is
  % built: it is part of a coefficient, or several inputs determine it.
  yes = false;
  if (! strcmpi (p.TimeDomain, 'Discrete-time') || ! isfield (p, 'IntegratorMethod')), return; endif
  integral = any (p.Controller == 'I');
  derivative = any (p.Controller == 'D');
  yes = (integral && ! strcmp (p.IntegratorMethod, 'Forward Euler')) ...
        || (derivative && (! strcmp (p.FilterMethod, 'Forward Euler') || ! is_true (p.UseFilter))) ...
        || ((integral || derivative) && ! strcmp (p.ExternalReset, 'none')) ...
        || several_pid_inputs (p);
endfunction

function yes = several_pid_inputs (p)
  % The clock of such a block comes from more than one signal.
  yes = isfield (p, 'b') || (any (p.Controller == 'I') && is_true (p.TrackingMode));
endfunction

function value = pid_controller (p, E, options)
  if (ob_r2026b ())
    for field = {'P', 'I', 'D', 'N', 'b', 'c'}
      if (isfield (p, field{1}) && ! isscalar (E(field{1})))
        error ('ob_simulink:UnsupportedFeature', 'PID Controller %s must be a scalar; the vector input can have any width', field{1});
      endif
    endfor
  endif
  gains = [E('P') E('I') E('D')];
  clamped = false;
  inverted = false;
  reset = false;
  edges = false;
  filter_width = 1;
  if (isfield (p, 'Controller'))
    p = pid_state_params (p);
    types = {'PID', 'PI', 'PD', 'P', 'I'};
    if (isfield (options, 'two_dof')), types = types(1:3); endif
    modes = {'none', 'back-calculation', 'clamping'};
    if (! any (strcmp (p.Controller, types)))
      error ('ob_simulink:InvalidParameter', 'PID Controller type must be one of %s', strjoin (types, ', '));
    elseif (! any (strcmp (p.AntiWindupMode, modes)))
      error ('ob_simulink:InvalidParameter', 'AntiWindupMode must be none, back-calculation or clamping');
    elseif (! all (ismember ({p.IntegratorMethod, p.FilterMethod}, pid_methods ())))
      error ('ob_simulink:InvalidParameter', 'IntegratorMethod and FilterMethod must be one of %s', strjoin (pid_methods (), ', '));
    elseif (! any (strcmp (p.ExternalReset, pid_resets ())))
      error ('ob_simulink:InvalidParameter', 'PID Controller ExternalReset must be one of %s', strjoin (pid_resets (), ', '));
    elseif (! all (ismember ({p.UseFilter, p.TrackingMode}, {'on', 'off'})))
      error ('ob_simulink:InvalidParameter', 'UseFilter and TrackingMode must be on or off');
    endif
    for field = {'Kb', 'Kt'}
      gain = E(field{1});
      if (! isnumeric (gain) || ! isreal (gain) || ! isscalar (gain) || ! isfinite (gain))
        error ('ob_simulink:InvalidParameter', 'PID Controller %s must be a finite real scalar', field{1});
      endif
    endfor
    discrete = isfield (options, 'domain') && strcmp (options.domain, 'discrete');
    % A term that the controller type leaves out has no state either.
    used = ismember ('PID', p.Controller);
    gains(! used) = 0;
    if (any (gains(3) != 0) && (! discrete || is_true (p.UseFilter)) && any (E('N') <= 0))
      error ('ob_simulink:InvalidParameter', 'PID Controller N must be positive');
    endif
    scale = 1;
    if (isfield (options, 'form') && strcmp (options.form, 'ideal'))
      % The ideal form multiplies the states and the anti-windup signal by P.
      if (used(1)), scale = gains(1); else options.form = 'parallel'; endif
      % Without a proportional term, clamping in the ideal form works the
      % other way round: it holds the integrator while its input leads back.
      inverted = ! used(1);
    endif
    states = {0, 0};
    fields = {'InitialConditionForIntegrator', 'InitialConditionForFilter'};
    % Simulink ignores the settings of a term that is left out, and has no
    % input for them. In continuous time it ignores the methods and UseFilter.
    if (discrete && used(2)), options.integrator_method = lower (p.IntegratorMethod); endif
    if (discrete && used(3))
      options.filter_method = lower (p.FilterMethod);
      options.use_filter = is_true (p.UseFilter);
      if (! options.use_filter), fields{2} = 'DifferentiatorICPrevScaledInput'; endif
    endif
    if (any (used(2:3)))
      options.external_reset = p.ExternalReset;
      reset = ! strcmp (p.ExternalReset, 'none');
      edges = ! discrete && reset && ! strcmp (p.ExternalReset, 'level');
    endif
    if (used(2) && is_true (p.TrackingMode))
      options.tracking = true;
      options.Kt = scale * E('Kt');
    endif
    for k = find (used(2:3))
      state = double (E(fields{k}));
      if (! isreal (state) || ! isvector (state) || any (! isfinite (state)))
        error ('ob_simulink:InvalidParameter', '%s must be a finite real scalar or vector', fields{k});
      elseif (isfield (options, 'limits') && any (state < options.limits(1) | state > options.limits(2)))
        error ('ob_simulink:InvalidParameter', '%s must lie within the output limits', fields{k});
      endif
      states{k} = scale * state;
    endfor
    options.x0_i = states{1};
    options.x0_d = states{2};
    % The other filter methods do not widen a scalar input.
    if (discrete && used(3) && is_true (p.UseFilter) && ! strcmp (p.FilterMethod, 'Forward Euler')), filter_width = numel (states{2}); endif
    options.keep_states = true;
    if (isfield (options, 'limits'))
      options.limits = min (max (options.limits, -realmax), realmax);
      options.clamp = strcmp (p.AntiWindupMode, 'clamping');
      if (strcmp (p.AntiWindupMode, 'back-calculation')), options.Kb = scale * used(2) * E('Kb'); endif
      clamped = options.clamp && ! isfield (options, 'domain');
    endif
  endif
  provisional = needs_pid_period (p) && options.Ts == -1;
  if (provisional), options.Ts = 1; endif
  value = ob_pid_controller (gains(1), gains(2), gains(3), E('N'), options);
  if (reset || filter_width > 1)
    % Widths are checked in ob_expand_initial_outputs.
    data = 1 + isfield (options, 'two_dof');
    value.pid_shapes = struct ('data', data, 'reset', reset * (data+1), 'filter', filter_width);
  endif
  if (provisional), value = pid_clock_graph (value); return; endif
  gate = find (strcmp ({value.blocks.name}, 'Clamp'));
  if (inverted && ! isempty (gate)), value.blocks(strcmp ({value.blocks.name}, 'Clamping')).value = 1; endif
  if (edges), value = sample_pid_reset (value, options.external_reset); endif
  if (! clamped || isempty (gate)), return; endif
  % A continuous controller clamps by the condition of the previous major
  % step, as if through a Memory block; see direct_steps.
  last = numel (value.blocks) + 1;
  edge = value.edges(:,3) == gate & value.edges(:,4) == 2;
  value.blocks(last) = struct ('type', 'Unit Delay', 'value', 0, 'name', 'Previous clamping', 'x', .45, 'y', .62);
  value.blocks(last).simulink = struct ('BlockType', 'Memory', 'MaskType', '', 'Kind', 'Memory', 'Params', struct ('InitialCondition', '0'));
  value.edges = [value.edges; value.edges(edge,1:2) last 1];
  value.edges(edge,1) = last;
endfunction

function body = sample_pid_reset (body, mode)
  % Two major steps in a row cannot both be edges in the same direction. The
  % native integrator does not know this rule, so it gets a signal that
  % changes sign at each edge; see direct_steps for variable-step runs.
  port = find (strcmp ({body.blocks.name}, 'Reset'));
  last = numel (body.blocks) + 1;
  body.blocks(last) = struct ('type', 'Subsystem', 'value', reset_edge_body (mode, [0 0]), 'name', 'Reset edges', 'x', .2, 'y', .92);
  for id = reshape (body.edges(body.edges(:,1) == port,3), 1, [])
    body.blocks(id).value.reset = 'either';
  endfor
  body.edges(body.edges(:,1) == port,1) = last;
  body.edges(end+1,:) = [port 1 last 1];
endfunction

function graph = pid_clock_graph (body)
  % Stands for a controller whose period is not known yet. Every input takes
  % part in the clock of the output; see inherit_pid_rates.
  graph = ob_builder_block ();
  source = [];
  for port = body.blocks(strcmp ({body.blocks.type}, 'Inport'))
    [graph, input] = ob_builder_block (graph, 'Inport', port.value, port.name, .1, port.y);
    if (! isempty (source)), [graph, input] = ob_builder_block (graph, 'Sum', [], 'Clock', .4, port.y, [source input]); endif
    source = input;
  endfor
  graph = ob_builder_block (graph, 'Outport', 1, 'u', .9, .5, source);
  graph.sample_times = zeros (numel (graph.blocks), 2);
  graph.needs_period = true;
endfunction

function model = direct_steps (model)
  % A variable-step run has no fixed major steps to remember.
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    body = model.blocks(id).value;
    if (is_call_kind (model.blocks(id), {'PIDController', 'PIDController2DOF'}))
      for k = find (strcmp ({body.blocks.name}, 'Previous clamping')), body.blocks(k).type = 'Gain'; body.blocks(k).value = 1; endfor
      for k = find (strcmp ({body.blocks.name}, 'Reset edges'))
        port = body.edges(body.edges(:,3) == k,1);
        for target = reshape (body.edges(body.edges(:,1) == k,3), 1, [])
          body.blocks(target).value.reset = block_meta (model.blocks(id)).Params.ExternalReset;
        endfor
        body.edges(body.edges(:,3) == k,:) = [];
        body.edges(body.edges(:,1) == k,1) = port;
        body.blocks(k).simulink = hidden_meta ();
      endfor
      body = remove_hidden (body);
    elseif (! is_masked (model.blocks(id)))
      body = direct_steps (body);
    endif
    model.blocks(id).value = body;
  endfor
endfunction

function [type, value, extra] = realize (meta, name, direct = false)
  % Octave Blocks type/value for a block's Simulink parameters.  EXTRA holds
  % optional 'rate' ([period offset]) and 'outputs' fields. DIRECT keeps to
  % the native builder in the R2026b profile.
  p = meta.Params; bt = meta_kind (meta);
  E = @(field) evaluate (p.(field), bt, field);
  extra = struct ();
  if (! direct && ob_r2026b () && ! isempty (clock_parameter (meta)))
    [type, value, extra] = realize_clocked (meta, name);
    return;
  endif
  if (ob_r2026b ())
    % Bodies for vector parameters and Simulink's own rules.
    value = ob_library_block (bt, p, E);
    if (isempty (value)), [value, extra] = element_copies (meta, name, E); endif
    if (! isempty (value)), type = 'Subsystem'; return; endif
  endif
  switch (bt)
    case 'Constant'
      type = 'Constant'; value = E('Value');
      if (islogical (value) && ob_r2026b ()), value = double (value); endif
    case 'Clock', type = 'Time'; value = [];
    case 'Ground', type = 'Constant'; value = 0;
    case 'ForEach'
      % The iteration number in the copies of the body.
      type = 'Constant'; value = 0;
      extra.for_each = partition_spec (p, name);
    case {'ForIterator', 'WhileIterator'}
      if (! ob_r2026b ())
        error ('ob_simulink:UnsupportedFeature', '%s blocks need ob_simulink (''compatibility'', ''R2026b'')', bt);
      endif
      type = 'Subsystem';
      [value, extra.iterator] = iterator_ports (p, bt);
    case 'Step'
      ts = 0;
      if (isfield (p, 'SampleTime'))
        ts = E('SampleTime');
        if (direct), ts = -1; endif    % clocked_body holds the value
        if (! (isequal (ts, 0) || isequal (ts, -1)))
          error ('ob_simulink:InvalidParameter', ['ob_simulink: Step SampleTime must be 0 (continuous) or -1 (inherited); ' ...
                  'a discrete Step is not supported']);
        endif
      endif
      extra.continuous_step = ts == 0;
      type = 'Step'; value = [E('Time') E('InitialValue') E('FinalValue')];
    case 'Sin'
      % y = Amplitude*sin(Frequency*t + Phase) + Bias from native blocks.
      type = 'Subsystem';
      value = sine_subsystem (E('Amplitude'), E('Bias'), E('Frequency'), E('Phase'));
    case 'Ramp'
      % y = InitialOutput + slope*(t - start) for t >= start.
      type = 'Subsystem';
      value = ramp_subsystem (E('slope'), E('start'), E('InitialOutput'));
    case 'Gain'
      gain = E('Gain');
      multiplication = strrep (p.Multiplication, ' ', '');
      if (! any (strcmp (multiplication, {'Element-wise(K.*u)', 'Matrix(K*u)', 'Matrix(u*K)', 'Matrix(K*u)(uvector)'})))
        error ('ob_simulink:InvalidParameter', ['ob_simulink: Gain Multiplication must be Element-wise(K.*u), Matrix(K*u), ' ...
                'Matrix(u*K) or Matrix(K*u) (u vector)']);
      endif
      if (isscalar (gain) || strcmp (multiplication, 'Matrix(K*u)'))
        type = 'Gain'; value = gain;        % the native Gain computes K*u
      else
        type = 'Subsystem'; value = gain_subsystem (gain, multiplication);
        if (ob_r2026b () && strcmp (multiplication, 'Matrix(u*K)')), value.input_rule = struct ('kind', 'columns', 'count', rows (gain));
        elseif (ob_r2026b () && strcmp (multiplication, 'Matrix(K*u)(uvector)'))
          value.input_rule = struct ('kind', 'elements', 'count', columns (gain));
        endif
      endif
    case 'Sum'
      signs = sum_signs (p.Inputs, '+-');
      if (isequal (signs, '++')), type = 'Sum'; value = [];
      else type = 'Subsystem'; value = signed_sum (signs);
      endif
    case 'Product'
      signs = sum_signs (p.Inputs, '*/');
      matrix = strcmp (p.Multiplication, 'Matrix(*)');
      if (matrix && isequal (signs, '**')), type = 'Product'; value = [];
      elseif (matrix), error ('ob_simulink:UnsupportedFeature', 'ob_simulink: matrix Product supports only two multiplied inputs');
      else type = 'Subsystem'; value = elementwise_product (signs);
      endif
    case 'Abs', type = 'Function'; value = []; extra.name = 'abs';
    case {'If', 'SwitchCase'}
      if (! ob_r2026b ())
        error ('ob_simulink:UnsupportedFeature', '%s blocks need ob_simulink (''compatibility'', ''R2026b'')', bt);
      endif
      type = 'Subsystem';
      value = action_conditions (p, bt);
    case {'FunctionCallGenerator', 'FunctionCallSplit'}
      if (! ob_r2026b ())
        error ('ob_simulink:UnsupportedFeature', '%s blocks need ob_simulink (''compatibility'', ''R2026b'')', bt);
      elseif (strcmp (bt, 'FunctionCallSplit'))
        count = E('NumOutputPorts');
        if (! isnumeric (count) || ! isscalar (count) || ! isreal (count) || ! (count >= 2) || count != fix (count) || isinf (count))
          error ('ob_simulink:InvalidParameter', 'ob_simulink: Function-Call Split NumOutputPorts must be an integer of at least 2');
        endif
        if (! strcmpi (p.OutputPortLayout, 'default'))
          error ('ob_simulink:UnsupportedFeature', 'Function-Call Split supports OutputPortLayout default only');
        endif
        type = 'Subsystem';
        value = call_split (count);
      else
        check_generator (p, E('SampleTime'), E('NumberOfIterations'));
        % The control of an enabled body that is always on. The clock of
        % the body, not this value, produces the calls.
        type = 'Constant'; value = 1;
      endif
    case 'Merge'
      if (! ob_r2026b ())
        error ('ob_simulink:UnsupportedFeature', 'Merge blocks need ob_simulink (''compatibility'', ''R2026b'')');
      elseif (is_true (p.AllowUnequalInputPortWidths))
        error ('ob_simulink:UnsupportedFeature', 'Merge supports inputs of equal width only');
      endif
      count = E('Inputs');
      if (! isnumeric (count) || ! isscalar (count) || ! isreal (count) || count < 2 || count != fix (count))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Merge Inputs must be an integer of at least 2');
      endif
      type = 'Subsystem';
      value = merge_interface (count);
    case 'Rounding'
      if (! any (strcmp (p.Operator, {'floor', 'ceil', 'round', 'fix'})))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Rounding Operator must be floor, ceil, round or fix');
      endif
      type = 'Function'; value = []; extra.name = p.Operator;
    case {'Sqrt', 'Math', 'Trigonometry'}
      operator = p.Operator;
      if (! isvarname (operator)), error ('ob_simulink:InvalidParameter', 'ob_simulink: unsupported %s operator ''%s''', bt, operator); endif
      if (strcmp (bt, 'Math') && strcmp (operator, 'square'))
        % Simulink's square is u.^2; an Octave function named square (the
        % signal package's square wave) computes something else.
        error ('ob_simulink:InvalidParameter', ['ob_simulink: Math operator ''square'' (u.^2) is not supported; ' ...
               'use a Product block with the signal on both inputs']);
      endif
      if (strcmp (bt, 'Sqrt') && strcmp (operator, 'sqrt'))
        operator = 'ob_simulink_sqrt';
      elseif (ob_r2026b () && ((strcmp (bt, 'Math') && any (strcmp (operator, {'log', 'log10', 'reciprocal'}))) ...
              || (strcmp (bt, 'Trigonometry') && any (strcmp (operator, {'asin', 'acos'})))))
        operator = ['ob_simulink_' operator];
      elseif (strcmp (bt, 'Trigonometry') && strcmp (operator, 'atan2'))
        operator = 'ob_simulink_atan2';
      endif
      type = 'Function'; value = []; extra.name = operator;
    case 'MATLABFcn', type = 'Function'; value = []; extra.name = function_name (p.MATLABFcn, bt);
    case 'Fcn', type = 'Function'; value = []; extra.name = function_name (p.Expr, bt);
    case 'ZeroOrderHold'
      % A sampled hold of the input at an explicit rate. An inherited or
      % continuous SampleTime (Simulink's default -1) is refused by sim
      % (library_context), so the block can be added before its period is set.
      timing = E('SampleTime');
      type = 'Rate Transition'; value = 0; extra.rate = sample_rate (timing);
      if (ob_r2026b ()), extra.inherit_state = timing(1) == -1; endif
    case 'Memory'
      % A fixed solver's output schedule is the major-step clock.
      type = 'Unit Delay'; value = state_value (E('InitialCondition')); extra.rate = [0 0];
      if (isfield (p, 'InheritSampleTime'))
        % It can also take the clock of its input, like a Unit Delay.
        if (! any (strcmpi (p.InheritSampleTime, {'on', 'off'})))
          error ('ob_simulink:InvalidParameter', 'ob_simulink: Memory InheritSampleTime must be on or off');
        endif
        extra.inherit_state = ob_r2026b () && is_true (p.InheritSampleTime);
      endif
    case {'UnitDelay','Delay'}
      n = 1;
      variable = false;
      if (strcmp (bt, 'Delay'))
        if (ob_r2026b () && isfield (p, 'DelayLengthSource'))
          variable = strcmp (p.DelayLengthSource, 'Input port');
          if (! variable && ! strcmp (p.DelayLengthSource, 'Dialog'))
            error ('ob_simulink:InvalidParameter', 'DelayLengthSource must be Dialog or Input port');
          endif
        endif
        if (variable)
          n = E('DelayLengthUpperLimit');
          if (! isnumeric (n) || ! isscalar (n) || ! isreal (n) || ! isfinite (n) || n < 1 || n != fix (n))
            error ('ob_simulink:InvalidParameter', 'DelayLengthUpperLimit must be a positive integer');
          endif
        else
          n = E('DelayLength');
        endif
      endif
      if (! ob_r2026b () && (! isnumeric (n) || ! isscalar (n) || ! isreal (n) ...
          || ! isfinite (n) || n < 1 || n != fix (n)))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Delay %s DelayLength must be a positive integer', name);
      endif
      if (! isnumeric (n) || ! isscalar (n) || ! isreal (n) || ! isfinite (n) || n < 0 || n != fix (n))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Delay %s DelayLength must be a nonnegative integer', name);
      endif
      external = ob_r2026b () && strcmp (bt, 'Delay') && isfield (p, 'InitialConditionSource') ...
                 && strcmp (p.InitialConditionSource, 'Input port');
      if (strcmp (bt, 'Delay') && isfield (p, 'InitialConditionSource') ...
          && ! external && ! strcmp (p.InitialConditionSource, 'Dialog'))
        error ('ob_simulink:InvalidParameter', 'InitialConditionSource must be Dialog or Input port');
      endif
      if (external)
        x0 = 0;
        if (n == 0)
          error ('ob_simulink:UnsupportedFeature', 'External initialization needs a positive delay capacity');
        endif
      else
        x0 = state_value (E('InitialCondition'));
      endif
      timing = E('SampleTime');
      single_channel = ob_r2026b () && n > 1 && ! isscalar (x0) && isvector (x0);
      if (ob_r2026b () && n > 1 && ! isscalar (x0))
        % The first history sample leaves the last delay on the first hit.
        if (isvector (x0)), x0 = x0(:).'; endif
        if (! ismatrix (x0) || columns (x0) != n || isempty (x0))
          error ('ob_simulink:InvalidParameter', ...
                 'Delay %s needs one initial history column per delay stage', name);
        endif
        x0 = num2cell (fliplr (x0), 1);
      endif
      rate = sample_rate (timing);
      if (ob_r2026b ()), extra.inherit_state = n > 0 && timing(1) == -1; endif
      if (variable || external)
        type = 'Subsystem'; value = sampled_chain (n, x0, rate, true, 'Unit Delay', variable, external);
      elseif (n == 0 && rate(1) > 0), type = 'Rate Transition'; value = 0; extra.rate = rate;
      elseif (n == 0), type = 'Gain'; value = 1;
      elseif (ob_r2026b () && rate(2) > 0)
        type = 'Subsystem'; value = sampled_chain (n, x0, rate, true);
      elseif (n == 1), type = 'Unit Delay'; value = x0; extra.rate = rate;
      else type = 'Subsystem'; value = sampled_chain (n, x0, rate); endif
      if (single_channel), value.single_channel = true; endif
      if (ob_r2026b () && iscell (x0) && ! single_channel), value.channel_history = true; endif
    case 'DiscreteIntegrator'
      type = 'Discrete Integrator';
      external = strcmp (p.InitialConditionSource, 'external');
      if (! any (strcmp (p.InitialConditionSetting, {'Auto','Output'})))
        error ('ob_simulink:InvalidParameter', 'InitialConditionSetting must be Auto or Output');
      endif
      if (! external && ! strcmp (p.InitialConditionSource, 'internal'))
        error ('ob_simulink:InvalidParameter', 'InitialConditionSource must be internal or external');
      endif
      if (external), value = 0; else value = state_value (E('InitialCondition')); endif
      timing = E('SampleTime'); rate = sample_rate (timing);
      reset = ! strcmp (p.ExternalReset, 'none');
      if (reset && ! any (strcmp (p.ExternalReset, {'rising','falling','either','level'})))
        error ('ob_simulink:InvalidParameter', 'Unknown discrete integrator ExternalReset: %s', p.ExternalReset);
      endif
      advanced = external || reset || is_true (p.LimitOutput) || ! strcmp (p.IntegratorMethod, 'Integration: Forward Euler');
      if (advanced && ! any (strcmp (p.IntegratorMethod, integrator_methods ())))
        error ('ob_simulink:InvalidParameter', 'Unknown IntegratorMethod: %s', p.IntegratorMethod);
      endif
      if (advanced && timing(1) == 0)
        error ('ob_simulink:InvalidParameter', 'Discrete integration requires a discrete or inherited sample time');
      endif
      if (advanced && timing(1) == -1 && ! ob_r2026b ())
        error ('ob_simulink:UnsupportedFeature', 'Use the R2026b profile or specify an explicit integrator period');
      endif
      if (ob_r2026b ()), extra.inherit_state = timing(1) == -1; endif
      if (advanced && rate(1) > 0)
        type = 'Subsystem'; value = integrator_body (value, rate, p);
      elseif (reset || external)
        % Before timing is known, expose all ports to the clock graph.
        % The executable pass replaces this dependency graph at the resolved rate.
        initial = value;
        type = 'Subsystem';
        value = ob_builder_block ();
        value = ob_builder_block (value, 'Inport', 1, 'u', .1, .3);
        source = 1;
        for port = 2:(1+reset+external)
          label = 'Initial';
          if (port == 2 && reset), label = 'Reset'; endif
          [value, input] = ob_builder_block (value, 'Inport', port, label, .1, .25*port);
          [value, source] = ob_builder_block (value, 'Sum', [], sprintf ('Clock%d', port), .15*port, .5, [source input]);
        endfor
        [value, state] = ob_builder_block (value, 'Unit Delay', initial, 'State', .6, .5, source);
        value = ob_builder_block (value, 'Outport', 1, 'y', .9, .5, state);
      elseif (ob_r2026b () && rate(2) > 0)
        value = sampled_chain (1, value, rate, true, type);
        type = 'Subsystem';
      else
        extra.rate = rate;
      endif
    case 'Integrator'
      x0 = state_value (E('InitialCondition'));
      limited = is_true (p.LimitOutput); reset = lower (p.ExternalReset);
      if (! any (strcmp (reset, {'none', 'rising', 'falling', 'either', 'level', 'level hold'})))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Integrator ExternalReset must be none, rising, falling, either, level or level hold');
      endif
      if (! limited && strcmp (reset, 'none')), type = 'Integrator'; value = x0;
      else
        type = 'Limited Integrator';
        value = struct ('initial', x0, 'lower', -Inf, 'upper', Inf, 'reset', reset);
        if (limited)
          value.lower = E('LowerSaturationLimit'); value.upper = E('UpperSaturationLimit');
          if (ob_r2026b ()), value = pair_limits (value, name); endif
        endif
      endif
    case 'TransportDelay'
      type = 'Transport Delay'; value = struct ('delay', E('DelayTime'), 'initial', E('InitialOutput'));
      if (ob_r2026b () && isequal (value.delay, 0) && isnumeric (value.initial) && isscalar (value.initial) ...
          && isreal (value.initial) && isfinite (value.initial))
        type = 'Gain'; value = 1;
      endif
    case 'Saturate'
      lo = E('LowerLimit'); hi = E('UpperLimit');
      if (! ob_r2026b () || (isscalar (lo) && isscalar (hi) && isfinite (lo) && isfinite (hi)))
        type = 'Saturation'; value = [lo hi];
      else
        type = 'Subsystem'; value = saturation_subsystem (lo, hi);
      endif
    case 'DeadZone', type = 'Dead Zone'; value = [E('LowerValue') E('UpperValue')];
    case 'Switch'
      switch (strrep (p.Criteria, ' ', ''))
        case 'u2>=Threshold', type = 'Switch'; value = E('Threshold');
        case 'u2>Threshold', type = 'Subsystem'; value = switch_subsystem ('greater', E('Threshold'));
        case 'u2~=0', type = 'Subsystem'; value = switch_subsystem ('nonzero', 0);
        otherwise
          error ('ob_simulink:InvalidParameter', 'ob_simulink: Switch Criteria must be ''u2 >= Threshold'', ''u2 > Threshold'' or ''u2 ~= 0''');
      endswitch
    case 'RateTransition'
      if (! any (strcmp (p.Integrity, {'on', 'off'})) || ! any (strcmp (p.Deterministic, {'on', 'off'})))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Rate Transition Integrity and Deterministic must be on or off');
      endif
      infer = ischar (p.OctaveInputSampleTime) && strcmpi (strtrim (p.OctaveInputSampleTime), 'auto');
      input_rate = -1;
      if (! infer), input_rate = E('OctaveInputSampleTime'); endif
      if (isequal (input_rate, -1))
        % Resolve direct input clocks once all producers have been realized.
        type = 'Rate Transition'; value = E('InitialCondition');
        extra.rate = sample_rate (E('OutPortSampleTime'));
        extra.transfer_rate = extra.rate;
        if (infer && extra.rate(1) <= 0)
          error ('ob_simulink:InvalidParameter', 'ob_simulink: automatic input rate needs a positive OutPortSampleTime');
        elseif (! infer && (! strcmp (p.Integrity, 'on') || ! strcmp (p.Deterministic, 'on')))
          error ('ob_simulink:InvalidParameter', 'ob_simulink: Rate Transition modes need OctaveInputSampleTime');
        endif
      else
        type = 'Subsystem';
        output_rate = E('OutPortSampleTime');
        extra.transfer_rate = sample_rate (output_rate);
        value = ob_rate_transition (input_rate, output_rate, E('InitialCondition'), ...
                                    strcmp (p.Deterministic, 'on'), strcmp (p.Integrity, 'on'));
      endif
    case {'Scope', 'Display', 'Terminator'}, type = 'Scope'; value = [];
    case 'StopSimulation'
      % Every backend recognizes the value: see ob_is_stop.
      if (! ob_r2026b ())
        error ('ob_simulink:UnsupportedBlock', 'Stop Simulation block %s needs the R2026b compatibility profile', name);
      endif
      type = 'Scope'; value = 'stop';
    case 'FromWorkspace'
      % A placeholder source keeps the public In1 numbering independent
      % of workspace data. Only the executable graph needs input tables.
      timing = E('SampleTime');
      if (! isnumeric (timing) || ! isreal (timing) || ! isrow (timing) ...
          || ! any (numel (timing) == [1 2]) || any (! isfinite (timing)))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: From Workspace %s SampleTime must be -1, 0, T or [T offset]', name);
      endif
      extra.workspace_rate = sample_rate (double (timing));
      % Retain the distinction between inherited and continuous sources
      % until we know the enclosing execution mode and downstream clocks.
      if (timing(1) == -1), extra.workspace_rate = [-1 0]; endif
      if (! any (strcmpi (p.Interpolate, {'on', 'off'})))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: From Workspace %s needs Interpolate on or off', name);
      endif
      if (strcmpi (p.Interpolate, 'off') && strcmpi (p.OutputAfterFinalValue, 'Extrapolation'))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: From Workspace %s cannot use Extrapolation with Interpolate off', name);
      endif
      if (strcmpi (p.OutputAfterFinalValue, 'Cyclic repetition') && strcmpi (p.Interpolate, 'on'))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: From Workspace %s OutputAfterFinalValue Cyclic repetition requires Interpolate off', name);
      endif
      if (! any (strcmpi (p.OutputAfterFinalValue, {'Holding final value', 'Extrapolation', 'Setting to zero', 'Cyclic repetition'})))
        error ('ob_simulink:InvalidParameter', ['ob_simulink: From Workspace %s OutputAfterFinalValue must be ' ...
               '''Holding final value'', ''Setting to zero'', ''Cyclic repetition'' or ''Extrapolation''' ], name);
      endif
      if (! ischar (p.VariableName) || isempty (strtrim (p.VariableName)))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: From Workspace %s needs a VariableName', name);
      endif
      type = 'Constant'; value = 0;
    case 'ToWorkspace'
      save_format (p.SaveFormat);
      type = 'Scope'; value = [];
    case {'Inport', 'Outport'}, type = bt; value = E('Port');
    case 'TransferFcn'
      type = 'Subsystem'; value = declare_width (ob_transfer_function (E('Numerator'), E('Denominator')), 1);
    case 'StateSpace'
      type = 'Subsystem';
      value = ob_state_space (E('A'), E('B'), E('C'), E('D'), initial_column (E('InitialCondition'), E('A')));
      value = declare_width (value, columns (E('B')));
    case 'ZeroPole', type = 'Subsystem'; value = declare_width (ob_zero_pole (E('Zeros'), E('Poles'), E('Gain')), 1);
    case 'DiscreteFir'
      if (! strcmpi (p.FilterStructure, 'Direct form'))
        error ('ob_simulink:UnsupportedFeature', 'Discrete FIR Filter supports direct form only');
      endif
      framed = strcmpi (p.InputProcessing, 'Columns as channels (frame based)');
      if (! framed && ! strcmpi (p.InputProcessing, 'Elements as channels (sample based)'))
        error ('ob_simulink:InvalidParameter', 'Unknown FIR InputProcessing mode');
      endif
      timing = E('SampleTime');
      [spec.period, spec.offset] = discrete_rate (timing);
      if (ob_r2026b ()), extra.inherit_state = timing(1) == -1; endif
      spec.source = p.CoefSource;
      spec.framed = framed;
      spec.frame = [];
      if (framed), spec.frame = E('FrameSize'); endif
      spec.initial = E('InitialStates');
      spec.taps = [];
      if (! ob_r2026b () || ! strcmpi (spec.source, 'Input port'))
        spec.taps = E('Coefficients');
      endif
      type = 'Subsystem';
      if (ob_r2026b ())
        % Preserve feedthrough and clock visibility until wiring is known.
        value = ob_discrete_fir ([1 0], spec.period, 0, spec.offset, spec.source);
        value.fir_spec = spec;
      else
        value = ob_fir_from_ports (spec);
      endif
    case 'DiscreteTransferFcn'
      [period, offset] = discrete_rate (E('SampleTime'));
      type = 'Subsystem'; value = ob_discrete_transfer_function (E('Numerator'), E('Denominator'), period, [], offset);
    case 'DiscreteStateSpace'
      [period, offset] = discrete_rate (E('SampleTime'));
      x0 = initial_column (E('InitialCondition'), E('A'));
      type = 'Subsystem'; value = ob_discrete_state_space (E('A'), E('B'), E('C'), E('D'), period, x0, offset);
      value = declare_width (value, columns (E('B')));
    case 'PIDController'
      options = struct ('form', lower (p.Form));
      if (strcmpi (p.TimeDomain, 'Discrete-time'))
        timing = E('SampleTime');
        [period, offset] = discrete_rate (timing);
        if (period == 0 && ! ob_r2026b ())
          error ('ob_simulink:InvalidParameter', 'ob_simulink: a discrete PID Controller needs an explicit SampleTime');
        endif
        if (timing(1) == -1), period = -1;
        elseif (period == 0), error ('ob_simulink:InvalidParameter', 'ob_simulink: a discrete PID Controller needs SampleTime -1 or a positive period'); endif
        options.domain = 'discrete'; options.Ts = period; options.offset = offset;
      endif
      if (is_true (p.LimitOutput))
        options.limits = [E('LowerSaturationLimit') E('UpperSaturationLimit')];
      endif
      type = 'Subsystem'; value = pid_controller (p, E, options);
    case 'Lookup_n-D'
      % Both linear interpolation methods give the same piecewise-linear table.
      if (! any (strcmpi (p.InterpMethod, {'Linear point-slope', 'Linear Lagrange', 'Linear'})))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: 1-D Lookup Table InterpMethod must be Linear point-slope or Linear Lagrange');
      endif
      method = lower (p.ExtrapMethod);
      if (! any (strcmp (method, {'clip', 'linear'})))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: 1-D Lookup Table ExtrapMethod must be Clip or Linear');
      endif
      type = 'Subsystem';
      dimensions = 1;
      if (isfield (p, 'NumberOfTableDimensions')), dimensions = E('NumberOfTableDimensions'); endif
      if (isequal (dimensions, 1))
        value = ob_lookup_table_1d (E('BreakpointsForDimension1'), E('Table'), method);
      elseif (isequal (dimensions, 2))
        value = ob_lookup_surface (E('BreakpointsForDimension1'), E('BreakpointsForDimension2'), E('Table'), method);
      else
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Lookup_n-D supports one or two dimensions');
      endif
    case 'Lookup'
      % Legacy Lookup Table block.
      switch (p.LookUpMeth)
        case 'Interpolation-Extrapolation', method = 'linear';
        case 'Interpolation-Use End Values', method = 'clip';
        otherwise
          error ('ob_simulink:InvalidParameter', ['ob_simulink: Lookup Table LookUpMeth must be Interpolation-Extrapolation ' ...
                  'or Interpolation-Use End Values']);
      endswitch
      type = 'Subsystem'; value = ob_lookup_table_1d (E('InputValues'), E('Table'), method);
    case 'RateLimiter'
      if (! any (strcmpi (p.SampleTimeMode, {'inherited', 'continuous'})))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Rate Limiter SampleTimeMode must be inherited or continuous');
      endif
      [period, offset] = discrete_rate (E('OctaveSampleTime'));
      type = 'Subsystem';
      value = ob_rate_limiter (E('RisingSlewLimit'), E('FallingSlewLimit'), period, E('InitialCondition'), offset);
    case 'Relay'
      [period, offset] = discrete_rate (E('SampleTime'));
      type = 'Subsystem';
      value = ob_relay (E('OnSwitchValue'), E('OffSwitchValue'), E('OnOutputValue'), E('OffOutputValue'), period, offset);
    % ---- 0.3.0 builders (see SIMULINK_API.md for the mapping and limits).
    case 'Backlash'
      [period, offset] = discrete_rate (E('SampleTime'));
      type = 'Subsystem'; value = ob_backlash (E('BacklashWidth'), E('InitialOutput'), period, offset);
    case 'Quantizer'
      [period, offset] = discrete_rate (E('SampleTime'));
      type = 'Subsystem'; value = ob_quantizer (E('QuantizationInterval'), period, offset);
    case 'MinMax'
      inherited_rate (E('SampleTime'), 'MinMax');
      count = E('Inputs');
      if (! any (strcmpi (p.Function, {'min', 'max'})))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: MinMax Function must be min or max');
      endif
      type = 'Subsystem';
      if (! ob_r2026b () || isequal (count, 1))
        value = ob_minmax (p.Function, count);
      else
        value = multi_minmax (lower (p.Function), count);
      endif
    case 'SaturationDynamic', type = 'Subsystem'; value = ob_saturation_dynamic ();
    case 'DeadZoneDynamic', type = 'Subsystem'; value = ob_dead_zone_dynamic ();
    case 'Signum'
      inherited_rate (E('SampleTime'), 'Sign');
      if (is_true (p.ZeroCross)), type = 'Subsystem'; value = ob_sign ();
      else type = 'Function'; value = []; extra.name = 'sign';     % no zero-crossing guard
      endif
    case 'CoulombViscousFriction'
      type = 'Subsystem'; value = ob_coulomb_viscous_friction (E('offset'), E('gain'));
    case 'RelationalOperator'
      inherited_rate (E('SampleTime'), 'Relational Operator');
      type = 'Subsystem'; value = ob_relational_operator (p.Operator);
    case 'Logic'
      inherited_rate (E('SampleTime'), 'Logical Operator');
      type = 'Subsystem';
      % With NOT, Simulink keeps Inputs (default 2) but shows one port.
      if (strcmpi (strtrim (p.Operator), 'NOT')), value = ob_logical_operator ('NOT');
      else value = ob_logical_operator (p.Operator, E('Inputs')); endif
    case 'MultiPortSwitch'
      inherited_rate (E('SampleTime'), 'Multiport Switch');
      if (! any (strcmpi (p.DiagnosticForDefault, {'None', 'Warning', 'Error'})))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Multiport Switch DiagnosticForDefault must be None, Warning or Error');
      endif
      type = 'Subsystem';
      if (strcmpi (p.DataPortOrder, 'Specify indices'))
        indices = E('DataPortIndices');
        [value, extra.switch_keys] = ob_multiport_switch (numel (indices), p.DataPortOrder, p.DataPortForDefault, indices);
      else
        [value, extra.switch_keys] = ob_multiport_switch (E('Inputs'), p.DataPortOrder, p.DataPortForDefault);
      endif
    case 'DiscretePulseGenerator'
      if (! strcmpi (p.TimeSource, 'Use simulation time'))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Pulse Generator TimeSource must be ''Use simulation time''');
      endif
      amplitude = E('Amplitude'); period = E('Period'); width = E('PulseWidth'); delay = E('PhaseDelay');
      switch (lower (p.PulseType))
        case 'time based'
          value = ob_pulse_generator (amplitude, period, width, delay);
          extra.pulse_times = [period period * (width / 100) abs(delay)];
        case 'sample based'
          % Period, PulseWidth and PhaseDelay count samples of SampleTime;
          % the held output equals the time-based pulse with those edges.
          ts = E('SampleTime');
          if (! isnumeric (ts) || ! isscalar (ts) || ! isreal (ts) || ! (ts > 0) || ! isfinite (ts))
            error ('ob_simulink:InvalidParameter', 'ob_simulink: a sample-based Pulse Generator needs a SampleTime T > 0');
          endif
          sample_count (period, 'Period'); sample_count (width, 'PulseWidth'); sample_count (delay, 'PhaseDelay');
          if (! (period > 0)), error ('ob_simulink:InvalidParameter', 'ob_simulink: sample-based Pulse Generator Period must be positive'); endif
          % Simulink refuses PulseWidth 0 and PulseWidth > Period; with
          % PulseWidth = Period the output stays at Amplitude (recorded in
          % scenarios.followup), realized as a pulse that falls half a
          % sample before the next rise, which no sample hit sees.
          if (! (width >= 1))
            error ('ob_simulink:InvalidParameter', 'ob_simulink: sample-based Pulse Generator PulseWidth (%g) must be a positive number of samples', ...
                   width);
          elseif (width > period)
            error ('ob_simulink:InvalidParameter', ['ob_simulink: sample-based Pulse Generator PulseWidth (%g samples) must be less than ' ...
                    'or equal to Period (%g samples)'], width, period);
          endif
          value = sampled_pulse (amplitude, period, width, delay, ts);
        otherwise
          error ('ob_simulink:InvalidParameter', 'ob_simulink: Pulse Generator PulseType must be ''Time based'' or ''Sample based''');
      endswitch
      type = 'Subsystem';
    case 'Chirp', type = 'Subsystem'; value = ob_chirp (E('f1'), E('T'), E('f2'));
    case {'Mux', 'Demux'}
      type = 'Subsystem';
      if (strcmp (bt, 'Mux')), spec = E('Inputs'); else spec = E('Outputs'); endif
      % While wiring, only the number of ports is known. Retain the
      % evaluated specification so executable copies can resolve it after
      % binding workspace data without evaluating the expression twice.
      provisional = spec;
      if (ob_r2026b () && isnumeric (spec) && isvector (spec) && ! isscalar (spec))
        provisional(spec == -1) = 1;
      endif
      if (strcmp (bt, 'Mux'))
        value = ob_mux (provisional);
      else
        value = ob_demux (provisional);
      endif
      if (ob_r2026b ()), extra.route_spec = double (spec(:)'); endif
    case {'BusCreator', 'BusSelector'}
      type = 'Subsystem'; value = bus_block (p, bt, name);
    case 'SecondOrderIntegrator'
      fixed = {'ICSourceX', 'internal'; 'ICSourceDXDT', 'internal'; 'LimitX', 'off'; 'LimitDXDT', 'off'; ...
               'WrapX', 'off'; 'ExternalReset', 'none'; 'ShowOutput', 'both'};
      for k = 1:rows (fixed)
        if (! strcmpi (p.(fixed{k, 1}), fixed{k, 2}))
          error ('ob_simulink:InvalidParameter', ['ob_simulink: Integrator, Second-Order supports only %s = ''%s''; ' ...
                  'set the initial conditions with ICX and ICDXDT'], fixed{k, 1}, fixed{k, 2});
        endif
      endfor
      type = 'Subsystem'; value = ob_second_order_integrator (E('ICX'), E('ICDXDT'));
    case 'DataTypeConversion'
      check_inherited_rate (p.SampleTime, bt, name);
      type = 'Subsystem'; value = conversion_body (p, name);
    case 'SignalSpecification'
      check_specification (p, name);
      spec = struct ('kind', 'specify', 'shape', E('Dimensions'), 'rate', sample_rate (E('SampleTime')));
      if (! isequal (spec.shape, -1)), spec.shape = signal_dimensions (spec.shape, 'Dimensions', name); endif
      type = 'Subsystem'; value = signal_interface (spec, 1);
    case 'SignalConversion'
      % ob_resolve_buses checks that a virtual bus is connected.
      if (! any (strcmpi (p.ConversionOutput, {'Signal copy', 'Virtual bus'})))
        error ('ob_simulink:UnsupportedFeature', 'Signal Conversion %s cannot make a %s; use Signal copy or Virtual bus', name, lower (p.ConversionOutput));
      endif
      type = 'Subsystem'; value = signal_interface (struct ('kind', 'copy'), 1);
    case 'Squeeze'
      type = 'Subsystem'; value = signal_interface (struct ('kind', 'copy'), 1);
    case 'BusToVector'
      type = 'Subsystem'; value = signal_interface (struct ('kind', 'concatenate', 'dimension', 0, 'bus', true), 1);
    case 'Width'
      type = 'Subsystem'; value = signal_interface (struct ('kind', 'width'), 1);
    case 'Reshape'
      spec = reshape_spec (p, name);
      type = 'Subsystem'; value = signal_interface (spec, 1 + isempty (spec.shape));
    case 'PermuteDimensions'
      order = double (E('Order')(:)');
      if (numel (order) < 2 || ! isequal (sort (order), 1:numel (order)))
        error ('ob_simulink:InvalidParameter', 'Order of %s must be a permutation of its dimensions', name);
      elseif (any (order(3:end) < 3))
        error ('ob_simulink:UnsupportedFeature', 'Order of %s gives more than two dimensions', name);
      endif
      type = 'Subsystem'; value = signal_interface (struct ('kind', 'permute', 'order', order), 1);
    case 'Selector'
      if (ob_r2026b ())
        spec = selector_spec (p, name);
        type = 'Subsystem'; value = signal_interface (spec, 1 + spec.ports);
        return;
      endif
      if (! strcmpi (p.IndexMode, 'One-based'))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Selector supports only IndexMode = ''One-based''');
      endif
      nd = E('NumberOfDimensions');
      if (! isnumeric (nd) || ! isscalar (nd) || ! any (nd == [1 2]))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Selector NumberOfDimensions must be 1 or 2');
      endif
      opts_arr = p.IndexOptionArray;
      if (ischar (opts_arr)), opts_arr = evaluate (opts_arr, 'Selector', 'IndexOptionArray'); endif
      if (! iscell (opts_arr) || numel (opts_arr) != nd)
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Selector IndexOptionArray must match NumberOfDimensions');
      endif
      if (any (cellfun (@(s) ischar (s) && ! isempty (strfind (lower (s), '(port)')), opts_arr)))
        error ('ob_simulink:UnsupportedFeature', 'ob_simulink: Selector dynamic index ports are not supported');
      endif
      params_arr = p.IndexParamArray;
      if (ischar (params_arr)), params_arr = evaluate (params_arr, 'Selector', 'IndexParamArray'); endif
      orient = 'column';
      if (nd == 1)
        if (! strcmpi (opts_arr{1}, 'Index vector (dialog)'))
          error ('ob_simulink:UnsupportedFeature', 'ob_simulink: Selector 1-D supports only ''Index vector (dialog)''');
        endif
        if (iscell (params_arr) && ! isempty (params_arr) && ! strcmp (strtrim (p.IndexParamArray), '{''1''}'))
          idx_raw = params_arr{1};
          if (ischar (idx_raw)), idx = evaluate (idx_raw, 'Selector', 'IndexParamArray'); else idx = idx_raw; endif
        else
          idx = E('Indices');
        endif
      else
        if (strcmpi (opts_arr{1}, 'Select all') && strcmpi (opts_arr{2}, 'Index vector (dialog)'))
          orient = 'row';
          idx_raw = params_arr{2};
          if (ischar (idx_raw)), idx = evaluate (idx_raw, 'Selector', 'IndexParamArray'); else idx = idx_raw; endif
        elseif (strcmpi (opts_arr{1}, 'Index vector (dialog)') && strcmpi (opts_arr{2}, 'Select all'))
          orient = 'column';
          idx_raw = params_arr{1};
          if (ischar (idx_raw)), idx = evaluate (idx_raw, 'Selector', 'IndexParamArray'); else idx = idx_raw; endif
        else
          error ('ob_simulink:UnsupportedFeature', 'ob_simulink: Selector 2-D supports selecting one vector axis with ''Select all'' on the other');
        endif
      endif
      w = E('InputPortWidth');
      if (isequal (w, -1)), w = []; endif
      type = 'Subsystem'; value = ob_selector (idx, w, orient);
    case 'Goto'
      if (! strcmpi (p.TagVisibility, 'local'))
        error ('ob_simulink:UnsupportedFeature', 'ob_simulink: Goto supports only TagVisibility = ''local''');
      endif
      tag = p.GotoTag;
      if (! ischar (tag) || rows (tag) != 1 || isempty (strtrim (tag)))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Goto GotoTag must be a nonempty string');
      endif
      type = 'Goto'; value = tag;
    case 'From'
      tag = p.GotoTag;
      if (! ischar (tag) || rows (tag) != 1 || isempty (strtrim (tag)))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: From GotoTag must be a nonempty string');
      endif
      type = 'From'; value = tag;
    case 'RepeatingSequence'
      type = 'Subsystem'; value = ob_repeating_sequence (E('rep_seq_t'), E('rep_seq_y'));
    case 'DigitalClock'
      ts = E('SampleTime');
      if (! isnumeric (ts) || isempty (ts) || numel (ts) > 2 || ! isreal (ts) || ts(1) <= 0)
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Digital Clock SampleTime must be a positive period T or [T offset]');
      endif
      period = ts(1); offset = 0;
      if (numel (ts) == 2), offset = ts(2); endif
      type = 'Subsystem'; value = ob_digital_clock (period, offset);
    case 'Bias'
      type = 'Subsystem'; bias = E('Bias');
      if (ob_r2026b () && islogical (bias)), bias = double (bias); endif
      if (ob_r2026b () && ! isscalar (bias) && isnumeric (bias) && isreal (bias) && ! isempty (bias) ...
          && ismatrix (bias) && all (isfinite (bias(:))))
        value = ob_bias (0);
        value.blocks(2).value = double (bias);
      else
        value = ob_bias (bias);
      endif
    case 'SignalGenerator'
      if (! strcmpi (p.TimeSource, 'Use simulation time'))
        error ('ob_simulink:UnsupportedFeature', 'ob_simulink: Signal Generator supports only TimeSource = ''Use simulation time''');
      endif
      wf = lower (strtrim (p.WaveForm));
      if (! any (strcmp (wf, {'sine', 'square', 'sawtooth'})))
        error ('ob_simulink:UnsupportedFeature', 'ob_simulink: Signal Generator WaveForm ''%s'' is not supported', p.WaveForm);
      endif
      units = strtrim (p.Units);
      if (strcmpi (units, 'hertz')), units = 'Hertz';
      elseif (strcmpi (units, 'rad/sec')), units = 'rad/sec';
      else error ('ob_simulink:InvalidParameter', 'ob_simulink: Signal Generator Units must be ''rad/sec'' or ''Hertz'''); endif
      type = 'Subsystem'; value = ob_signal_generator (wf, E('Amplitude'), E('Frequency'), units);
    case 'Lookup2D'
      if (! isequal (E('NumberOfTableDimensions'), 2))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: 2-D Lookup Table requires NumberOfTableDimensions = 2');
      endif
      if (! any (strcmpi (p.InterpMethod, {'Linear point-slope', 'Linear'})))
        error ('ob_simulink:UnsupportedFeature', 'ob_simulink: 2-D Lookup Table supports only linear interpolation');
      endif
      if (! strcmpi (p.ExtrapMethod, 'Clip'))
        error ('ob_simulink:UnsupportedFeature', 'ob_simulink: 2-D Lookup Table supports only ExtrapMethod = ''Clip''');
      endif
      type = 'Subsystem';
      value = ob_lookup_table_2d (E('BreakpointsForDimension1'), E('BreakpointsForDimension2'), E('Table'));
    case 'DiscreteFilter'
      [period, offset] = discrete_rate (E('SampleTime'));
      type = 'Subsystem';
      value = ob_discrete_filter (E('Numerator'), E('Denominator'), period, E('InitialStates'), offset);
    case 'PIDController2DOF'
      opts = struct ('two_dof', true, 'b', E('b'), 'c', E('c'));
      if (strcmpi (p.Form, 'Ideal')), opts.form = 'ideal';
      elseif (! strcmpi (p.Form, 'Parallel'))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: PID Controller (2DOF) Form must be ''Parallel'' or ''Ideal''');
      endif
      if (strcmpi (p.TimeDomain, 'Discrete-time'))
        opts.domain = 'discrete';
        [period, offset] = discrete_rate (E('SampleTime'));
        if (period > 0), opts.Ts = period; opts.offset = offset; else opts.Ts = -1; opts.offset = 0; endif
      elseif (! strcmpi (p.TimeDomain, 'Continuous-time'))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: PID Controller (2DOF) TimeDomain must be ''Continuous-time'' or ''Discrete-time''');
      endif
      if (is_true (p.LimitOutput))
        opts.limits = [E('LowerSaturationLimit'), E('UpperSaturationLimit')];
      endif
      type = 'Subsystem'; value = pid_controller (p, E, opts);
    case 'HitCross'
      if (! is_true (p.ShowOutputPort))
        error ('ob_simulink:UnsupportedFeature', 'ob_simulink: Hit Crossing requires ShowOutputPort = ''on''');
      endif
      [period, offset] = discrete_rate (E('SampleTime'));
      dir = lower (strtrim (p.HitCrossingDirection));
      if (! any (strcmp (dir, {'rising', 'falling', 'either'})))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Hit Crossing direction must be ''rising'', ''falling'', or ''either''');
      endif
      type = 'Subsystem'; value = ob_hit_crossing (E('HitCrossingOffset'), dir, period, offset);
    case 'UnaryMinus'
      type = 'Subsystem'; value = ob_unary_minus ();
    case 'SliderGain'
      type = 'Subsystem'; value = ob_slider_gain (E('gain'), E('low'), E('high'));
    case 'Polyval'
      type = 'Subsystem'; value = ob_polynomial (E('coefs'));
    case 'DotProduct'
      type = 'Subsystem'; value = ob_dot_product ();
    case 'ReciprocalSqrt'
      type = 'Subsystem'; value = ob_reciprocal_sqrt ();
    case 'SignedSqrt'
      type = 'Subsystem'; value = ob_signed_sqrt ();
    case 'SumOfElements'
      type = 'Subsystem'; value = ob_sum_of_elements ();
    case 'ProductOfElements'
      type = 'Subsystem'; value = ob_product_of_elements (E('Width'));
    case 'MinMaxRunningResettable'
      type = 'Subsystem'; value = ob_minmax_running_resettable (p.Function, E('vinit'), E('SampleTime'));
    case 'SineWaveFunction'
      type = 'Subsystem'; value = ob_sine_wave_function (E('Amplitude'), E('Bias'), E('Frequency'), E('Phase'));
    case 'CompareToConstant'
      type = 'Subsystem'; value = ob_compare_to_constant (p.relop, E('const'));
    case 'CompareToZero'
      type = 'Subsystem'; value = ob_compare_to_zero (p.relop);
    case 'IntervalTest'
      type = 'Subsystem'; value = ob_interval_test (E('lowlimit'), E('uplimit'), is_true (p.IntervalClosedLeft), is_true (p.IntervalClosedRight));
    case 'IntervalTestDynamic'
      type = 'Subsystem'; value = ob_interval_test_dynamic (is_true (p.IntervalClosedLeft), is_true (p.IntervalClosedRight));
    case 'DetectChange'
      type = 'Subsystem'; value = ob_detect_change (E('vinit'), E('SampleTime'));
    case 'DetectIncrease'
      type = 'Subsystem'; value = ob_detect_increase (E('vinit'), E('SampleTime'));
    case 'DetectDecrease'
      type = 'Subsystem'; value = ob_detect_decrease (E('vinit'), E('SampleTime'));
    case 'DetectRisePositive'
      type = 'Subsystem'; value = ob_detect_rise_positive (E('vinit'), E('SampleTime'));
    case 'DetectRiseNonnegative'
      type = 'Subsystem'; value = ob_detect_rise_nonnegative (E('vinit'), E('SampleTime'));
    case 'DetectFallNegative'
      type = 'Subsystem'; value = ob_detect_fall_negative (E('vinit'), E('SampleTime'));
    case 'DetectFallNonpositive'
      type = 'Subsystem'; value = ob_detect_fall_nonpositive (E('vinit'), E('SampleTime'));
    case 'CombinatorialLogic'
      type = 'Subsystem'; value = ob_combinatorial_logic (E('TruthTable'));
    case 'ArithShift'
      type = 'Subsystem'; value = ob_shift_arithmetic (E('BitShiftNumber'), lower (p.BitShiftDirection), E('BinPtShiftNumber'));
    case 'CounterFreeRunning'
      type = 'Subsystem'; value = ob_counter_free_running (E('NumBits'), E('tsamp'));
    case 'CounterLimited'
      type = 'Subsystem'; value = ob_counter_limited (E('uplimit'), E('tsamp'));
    case 'WrapToZero'
      type = 'Subsystem'; value = ob_wrap_to_zero (E('Threshold'));
    case 'DiscreteZeroPole'
      type = 'Subsystem'; value = declare_width (ob_discrete_zero_pole (E('Zeros'), E('Poles'), E('Gain'), E('SampleTime')), 1);
    case 'TransferFcnFirstOrder'
      type = 'Subsystem'; value = ob_transfer_fcn_first_order (E('PoleZ'), E('ICPrevOutput'), E('SampleTime'));
    case 'TransferFcnLeadOrLag'
      type = 'Subsystem'; value = ob_transfer_fcn_lead_or_lag (E('PoleZ'), E('ZeroZ'), E('ICPrevOutput'), E('SampleTime'));
    case 'TransferFcnRealZero'
      type = 'Subsystem'; value = ob_transfer_fcn_real_zero (E('ZeroZ'), E('ICPrevInput'), E('SampleTime'));
    case 'Difference'
      type = 'Subsystem'; value = ob_difference (E('ICPrevInput'), E('SampleTime'));
    case 'DiscreteDerivative'
      type = 'Subsystem'; value = ob_discrete_derivative (E('gainval'), E('ICPrevScaledInput'), E('SampleTime'));
    case 'TappedDelay'
      type = 'Subsystem'; value = ob_tapped_delay (E('NumDelays'), E('vinit'), E('samptime'), lower (p.DelayOrder));
    case 'FirstOrderHold'
      type = 'Subsystem'; value = ob_first_order_hold (E('SampleTime'), E('InitialCondition'));
    case 'UnitDelayEnabled'
      type = 'Subsystem'; value = ob_unit_delay_enabled (E('vinit'), E('tsamp'));
    case 'UnitDelayResettable'
      type = 'Subsystem'; value = ob_unit_delay_resettable (E('vinit'), E('tsamp'));
    case 'RepeatingSequenceStair'
      type = 'Subsystem'; value = ob_repeating_sequence_stair (E('OutValues'), E('tsamp'));
    case 'RepeatingSequenceInterpolated'
      type = 'Subsystem';
      if (ob_r2026b ())
        value = interpolated_samples (E('OutValues'), E('TimeValues'), E('tsamp'));
      else
        value = ob_repeating_sequence_interpolated (E('OutValues'), E('TimeValues'), E('tsamp'));
      endif
    case 'UniformRandomNumber'
      type = 'Subsystem'; value = ob_uniform_random_number (E('Minimum'), E('Maximum'), E('Seed'), E('SampleTime'));
    case 'RandomNumber'
      type = 'Subsystem'; value = ob_random_number (E('Mean'), E('Variance'), E('Seed'), E('SampleTime'));
    case 'BandLimitedWhiteNoise'
      type = 'Subsystem'; value = ob_band_limited_white_noise (E('Cov'), E('Ts'), E('seed'));
    case 'Derivative'
      type = 'Subsystem'; value = ob_derivative (E('CoefficientInTFapproximation'), E('InitialCondition'));
    case 'SecondOrderIntegratorLimited'
      type = 'Subsystem'; value = ob_second_order_integrator_limited (E('ICX'), E('ICDXDT'), E('LowerLimitX'), E('UpperLimitX'), E('LowerLimitDXDT'), E('UpperLimitDXDT'));
    case 'PWM'
      type = 'Subsystem'; value = ob_pwm (E('Period'), E('Amplitude'), p.Carrier);
    case 'VectorConcatenate'
      type = 'Subsystem';
      if (! isfield (p, 'NumInputs') || ! strcmp (strtrim (p.Widths), '[]'))
        value = ob_vector_concatenate (E('Widths'));
        return;
      endif
      count = E('NumInputs');
      if (! isnumeric (count) || ! isscalar (count) || count < 1 || count != fix (count))
        error ('ob_simulink:InvalidParameter', 'NumInputs of %s must be a positive integer', name);
      endif
      dimension = 0;
      if (strcmpi (p.Mode, 'Multidimensional array'))
        dimension = E('ConcatenateDimension');
        if (! isnumeric (dimension) || ! isscalar (dimension) || dimension < 1 || dimension != fix (dimension))
          error ('ob_simulink:InvalidParameter', 'ConcatenateDimension of %s must be a positive integer', name);
        elseif (dimension > 2)
          error ('ob_simulink:UnsupportedFeature', '%s cannot concatenate along dimension %d', name, dimension);
        endif
      elseif (! strcmpi (p.Mode, 'Vector'))
        error ('ob_simulink:InvalidParameter', 'Mode of %s must be Vector or Multidimensional array', name);
      endif
      value = signal_interface (struct ('kind', 'concatenate', 'dimension', double (dimension)), double (count));
    case 'Assignment'
      type = 'Subsystem'; value = ob_assignment (E('Indices'), E('OutputLength'));
    case 'ManualSwitch'
      type = 'Subsystem'; value = ob_manual_switch (E('sw'));
    case 'IndexVector'
      type = 'Subsystem'; value = ob_index_vector (E('Inputs'));
    case 'PreLookup'
      type = 'Subsystem'; value = ob_prelookup (E('BreakpointsData'));
    case 'InterpolationPrelookup'
      type = 'Subsystem'; value = ob_interpolation_prelookup (E('Table'));
    otherwise
      error ('ob_simulink:UnsupportedBlock', 'ob_simulink: block %s has unsupported BlockType %s', name, meta.BlockType);
  endswitch
endfunction

function value = pair_limits (value, name)
  % Limits and an initial condition with several elements belong together
  % one by one.
  parts = {value.initial, value.lower, value.upper};
  wide = find (! cellfun (@isscalar, parts));
  if (! isempty (wide))
    shape = size (parts{wide(1)});
    for k = 1:3
      if (isscalar (parts{k})), parts{k} = repmat (parts{k}, shape);
      elseif (isequal (size (parts{k}), shape) || (any (shape == 1) && isvector (parts{k}) && numel (parts{k}) == prod (shape)))
        parts{k} = reshape (parts{k}, shape);
      else
        error ('ob_simulink:InvalidParameter', 'The limits and the initial condition of %s have different sizes', name);
      endif
    endfor
  endif
  if (! all (parts{2}(:) < parts{3}(:)))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Integrator LowerSaturationLimit must be less than UpperSaturationLimit');
  endif
  value.initial = parts{1};
  % The limits keep one value for all channels where they can.
  if (! isempty (wide) && any (wide > 1)), value.lower = parts{2}; value.upper = parts{3}; endif
endfunction

function x0 = initial_column (x0, A)
  % The initial state of a state-space block: one value for all states, or
  % in the R2026b profile a row as well as a column.
  if (isscalar (x0)), x0 = x0 * ones (rows (A), 1);
  elseif (ob_r2026b () && isvector (x0)), x0 = x0(:); endif
endfunction

function body = declare_width (body, width)
  % A dynamic system with coefficients takes a signal of WIDTH elements.
  % Several of them become a column, whatever the signal is stored as.
  if (! ob_r2026b () || width < 1), return; endif
  body.input_rule = struct ('kind', 'width', 'count', width);
  if (width == 1), return; endif
  input = find (strcmp ({body.blocks.type}, 'Inport'), 1);
  [body, column] = ob_builder_block (body, 'Function', [], 'vec', .15, .5);
  body.edges(body.edges(:,1) == input,1) = column;
  body.edges(end+1,:) = [input 1 column 1];
  if (isfield (body, 'sample_times') && ! isempty (body.sample_times)), body.sample_times(end+1:numel (body.blocks),:) = 0; endif
endfunction

function [body, extra] = element_copies (meta, name, E, rate = [])
  % A source with vector parameters: one scalar source per element, placed
  % in the output. [] when all parameters are scalars. With a RATE each of
  % them is a clocked_body.
  body = []; extra = struct ();
  switch (meta_kind (meta))
    case 'Step', fields = {'Time', 'InitialValue', 'FinalValue'};
    case 'Sin', fields = {'Amplitude', 'Bias', 'Frequency', 'Phase'};
    case 'Ramp', fields = {'slope', 'start', 'InitialOutput'};
    case 'DiscretePulseGenerator', fields = {'Amplitude', 'Period', 'PulseWidth', 'PhaseDelay'};
    case 'Chirp', fields = {'f1', 'T', 'f2'};
    case 'SignalGenerator', fields = {'Amplitude', 'Frequency'};
    otherwise, return;
  endswitch
  fields = fields(isfield (meta.Params, fields));
  values = cellfun (E, fields, 'UniformOutput', false);
  if (all (cellfun (@isscalar, values))), return; endif
  wide = values(! cellfun (@isscalar, values));
  shape = size (wide{1});
  same = @(value) isequal (size (value), shape) || (isvector (value) && any (shape == 1) && numel (value) == prod (shape));
  if (isempty (wide{1}) || numel (shape) > 2 || ! all (cellfun (@(value) isnumeric (value) && isreal (value), values)) || ! all (cellfun (same, wide)))
    error ('ob_simulink:InvalidParameter', 'The parameters %s of %s must be real scalars or have one common size', strjoin (fields, ', '), name);
  elseif (isempty (rate) && strcmp (meta_kind (meta), 'Step') && isfield (meta.Params, 'SampleTime') && ! isequal (E ('SampleTime'), 0))
    error ('ob_simulink:UnsupportedFeature', 'Step %s with vector parameters cannot inherit its sample time; set SampleTime to 0 or a period', name);
  endif
  count = prod (shape);
  body = ob_builder_block ();
  total = []; sources = zeros (1, count); times = {};
  for k = 1:count
    for j = 1:numel (fields)
      meta.Params.(fields{j}) = sprintf ('%.17g', double (values{j}(min (k, end))));
    endfor
    if (isempty (rate)), [type, value, part] = realize (meta, name, true);
    else
      [type, value] = clocked_body (meta, rate); part = struct ();
    endif
    label = sprintf ('Element %d', k);
    [body, term] = ob_builder_block (body, type, value, label, .2, k / (count + 1));
    sources(k) = term;
    place = zeros (shape); place(k) = 1;
    [body, term] = ob_builder_block (body, 'Gain', place, 'Place', .5, k / (count + 1), term);
    if (! isempty (total)), [body, term] = ob_builder_block (body, 'Sum', [], 'Join', .7, k / (count + 1), [total term]); endif
    total = term;
    if (isfield (part, 'pulse_times')), times{k} = part.pulse_times; endif
  endfor
  body = ob_builder_block (body, 'Outport', 1, 'Out1', .95, .5, total);
  if (! isempty (times)), extra.pulse_times = [times{:}]; endif
  if (strcmp (meta_kind (meta), 'Step') && isempty (rate))
    for k = sources, body.blocks(k).simulink = setfield (hidden_meta (), 'ContinuousStep', true); endfor
  endif
endfunction

function field = clock_parameter (meta)
  % The sample time setting of a library block that is built from states
  % with one common clock, or ''.
  kind = meta_kind (meta);
  field = '';
  switch (kind)
    case {'CounterFreeRunning', 'CounterLimited', 'RepeatingSequenceStair', 'UnitDelayEnabled', 'UnitDelayResettable'}
      field = 'tsamp';
    case 'TappedDelay', field = 'samptime';
    case 'DiscretePulseGenerator'
      if (strcmpi (meta.Params.PulseType, 'Sample based')), field = 'SampleTime'; endif
    case 'Constant'
      % Only a constant with a clock needs a state.
      if (isfield (meta.Params, 'SampleTime') && ! strcmpi (meta.Params.SampleTime, 'inf'))
        timing = evaluate (meta.Params.SampleTime, kind, 'SampleTime');
        if (! isequal (timing, Inf) && ! isequal (timing(:)', [Inf 0])), field = 'SampleTime'; endif
      endif
    case {'Sin', 'Step'}
      % These are continuous with 0. An inherited Step keeps its own block.
      if (isfield (meta.Params, 'SampleTime'))
        timing = evaluate (meta.Params.SampleTime, kind, 'SampleTime');
        if (! (isequal (timing, 0) || isequal (timing, [0 0]) || (strcmp (kind, 'Step') && isequal (timing, -1))))
          field = 'SampleTime';
        endif
      endif
    case {'UniformRandomNumber', 'RandomNumber', 'DigitalClock', 'DiscreteZeroPole', 'TransferFcnFirstOrder', ...
          'TransferFcnLeadOrLag', 'TransferFcnRealZero', 'Difference', 'DiscreteDerivative', 'MinMaxRunningResettable', ...
          'DetectChange', 'DetectIncrease', 'DetectDecrease', 'DetectRisePositive', 'DetectRiseNonnegative', ...
          'DetectFallNegative', 'DetectFallNonpositive'}
      field = 'SampleTime';
  endswitch
endfunction

function [type, value, extra] = realize_clocked (meta, name)
  % A block of clock_parameter in the R2026b profile. With an inherited
  % sample time it is one state that reads every input, which shows the clock
  % graph where the clock comes from, until settle_clocks builds the block.
  field = clock_parameter (meta);
  timing = evaluate (meta.Params.(field), meta_kind (meta), field);
  % A continuous constant reads the solver step from a clock.
  continuous = strcmp (meta_kind (meta), 'Constant') && (isequal (timing, 0) || isequal (timing(:)', [0 0]));
  extra.inherit_state = continuous || isequal (timing, -1) || isequal (timing(:)', [-1 0]);
  if (extra.inherit_state), timing = 1; endif
  [type, value] = clocked_body (meta, timing, name);
  if (! extra.inherit_state), return; endif
  count = ob_block_ports (struct ('type', type, 'value', value));
  value = ob_builder_block ();
  if (strcmp (meta_kind (meta), 'Sin'))
    % A source without a state, which can also become continuous.
    value = ob_builder_block (value, 'Step', [0 0 1], 'Source', .2, .5);
    value = ob_builder_block (value, 'Outport', 1, 'y', .9, .5, 1);
    value.waits_for_clock = true;
    return;
  endif
  if (continuous)
    [value, source] = ob_builder_block (value, 'Time', [], 'Time', .1, .1);
  else
    [value, source] = ob_builder_block (value, 'Constant', 0, 'Zero', .1, .1);
  endif
  for port = 1:count
    [value, input] = ob_builder_block (value, 'Inport', port, sprintf ('In%d', port), .1, .2*port);
    [value, source] = ob_builder_block (value, 'Sum', [], 'Clock', .2*port, .5, [source input]);
  endfor
  [value, state] = ob_builder_block (value, 'Unit Delay', 0, 'State', .7, .5, source);
  value = ob_builder_block (value, 'Outport', 1, 'y', .9, .5, state);
  value.waits_for_clock = true;
endfunction

function [type, body] = clocked_body (meta, timing, name = '')
  % The block with the explicit sample time TIMING. These forms follow
  % Simulink where a native builder does not: pulses count the hits of their
  % own subsystem, a reset replaces the input, and the initial condition is
  % that of the signal which the block stores.
  p = meta.Params; kind = meta_kind (meta);
  E = @(field) evaluate (p.(field), kind, field);
  B = @ob_builder_block;
  type = 'Subsystem';
  rate = sample_rate (timing);
  if (any (strcmp (kind, {'Step', 'DiscretePulseGenerator'})))
    body = element_copies (meta, name, E, rate);
    if (! isempty (body)), return; endif
  endif
  body = B ();
  switch (kind)
    case 'Constant'
      [~, number] = realize (meta, '', true);
      [body, source] = B (body, 'Constant', number, 'Value', .2, .5);
      [body, state] = B (body, 'Rate Transition', number, 'Hold', .5, .5, source);
      y = state;
    case {'Sin', 'Step'}
      [kind, source] = realize (meta, '', true);
      if (strcmp (kind, 'Step') && source(1) > 0)
        % Change at a hit, so that a variable-step solver adds no step.
        [~, source(1)] = ob_clock_rebase (rate, true, 0, source(1));
      endif
      [body, now] = B (body, kind, source, 'Value', .2, .5);
      if (strcmp (kind, 'Step')), initial = 0;
      else
        % The shape of the first wide parameter, as in element_copies.
        initial = 0;
        for field = {'Amplitude', 'Bias', 'Frequency', 'Phase'}
          if (isscalar (initial)), initial = zeros (size (E(field{1}))); endif
        endfor
      endif
      [body, state] = B (body, 'Rate Transition', initial, 'Hold', .5, .5, now);
      y = state;
    case {'DetectRisePositive', 'DetectRiseNonnegative', 'DetectFallNegative', 'DetectFallNonpositive'}
      % VINIT says whether the comparison was true before.
      k = find (strcmp (kind, {'DetectRisePositive', 'DetectRiseNonnegative', 'DetectFallNegative', 'DetectFallNonpositive'}));
      [body, u] = B (body, 'Inport', 1, 'u', .1, .5);
      [body, now] = B (body, 'Subsystem', ob_compare_to_zero ({'>', '>=', '<', '<='}{k}), 'Now', .3, .3, u);
      [body, not_now] = B (body, 'Subsystem', ob_compare_to_zero ({'<=', '<', '>=', '>'}{k}), 'Not now', .3, .7, u);
      [body, state] = B (body, 'Unit Delay', double (state_value (E('vinit')) == 0), 'Not before', .5, .7, not_now);
      [body, y] = B (body, 'Function', [], 'times', .7, .5, [now state]);
    case 'DiscreteDerivative'
      % The state is the scaled input.
      if (! isscalar (E('gainval')))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: gainval of a Discrete Derivative block must be a scalar');
      endif
      [body, u] = B (body, 'Inport', 1, 'u', .1, .5);
      [body, scaled] = B (body, 'Gain', E('gainval') / rate(1), 'K/Ts', .3, .5, u);
      [body, state] = B (body, 'Unit Delay', state_value (E('ICPrevScaledInput')), 'Previous', .5, .3, scaled);
      [body, minus] = B (body, 'Gain', -1, 'Minus', .6, .3, state);
      [body, y] = B (body, 'Sum', [], 'Difference', .75, .5, [scaled minus]);
    case {'UnitDelayResettable', 'MinMaxRunningResettable'}
      initial = state_value (E('vinit'));
      [body, u] = B (body, 'Inport', 1, 'u', .1, .3);
      [body, reset] = B (body, 'Inport', 2, 'R', .1, .7);
      [body, gate] = B (body, 'Subsystem', ob_compare_to_zero ('~='), 'Reset', .25, .7, reset);
      [body, start] = B (body, 'Constant', initial, 'Initial', .25, .1);
      [body, state] = B (body, 'Unit Delay', initial, 'State', .4, .3);
      if (strcmp (kind, 'UnitDelayResettable'))
        [body, next] = B (body, 'Switch', .5, 'Next state', .55, .3, [start gate u]);
        [body, y] = B (body, 'Switch', .5, 'Output', .75, .5, [start gate state]);
      else
        func = lower (p.Function);
        if (! any (strcmp (func, {'min', 'max'})))
          error ('ob_simulink:InvalidParameter', 'ob_simulink: MinMax Running Resettable Function must be min or max');
        endif
        [body, found] = B (body, 'Function', [], func, .55, .3, [u state]);
        [body, next] = B (body, 'Switch', .5, 'Output', .75, .5, [start gate found]);
        y = next;
      endif
      body.edges(end+1,:) = [next 1 state 1];
    case 'DiscretePulseGenerator'
      % The native builder checks the settings.
      meta.Params.SampleTime = rate(1);
      realize (meta, '', true);
      amplitude = E('Amplitude'); period = E('Period'); delay = E('PhaseDelay');
      first = -delay;
      if (delay < 0), first = mod (first, period); endif
      [body, state] = B (body, 'Unit Delay', first, 'Sample', .2, .5);
      [body, one] = B (body, 'Constant', 1, 'One', .2, .8);
      [body, zero] = B (body, 'Constant', 0, 'First', .4, .9);
      [body, off] = B (body, 'Constant', zeros (size (amplitude)), 'Low', .4, .1);
      [body, high] = B (body, 'Constant', amplitude, 'High', .4, .2);
      [body, next] = B (body, 'Sum', [], 'Next', .4, .7, [state one]);
      [body, wrapped] = B (body, 'Switch', period - .5, 'Wrap', .6, .7, [zero next next]);
      body.edges(end+1,:) = [wrapped 1 state 1];
      [body, y] = B (body, 'Switch', E('PulseWidth') - .5, 'Width', .6, .4, [off state high]);
      [body, y] = B (body, 'Switch', -.5, 'Delay', .8, .4, [y state off]);
    otherwise
      % Not every native builder takes an offset.
      meta.Params.(clock_parameter (meta)) = rate(1);
      [type, body] = realize (meta, '', true);
      if (strcmp (kind, 'Difference'))
        % The output does not follow the input between two samples.
        body = ob_hold_builder_output (body, find (strcmp ({body.blocks.type}, 'Outport')), 0, rate);
      endif
      body = move_clocks (body, rate);
      return;
  endswitch
  [body, port] = B (body, 'Outport', 1, 'y', .9, .5, y);
  body.sample_times = zeros (numel (body.blocks), 2);
  body.sample_times(state,:) = rate;
  if (strcmp (kind, 'DiscreteDerivative')), body = ob_hold_builder_output (body, port, 0, rate); endif
endfunction

function value = interpolated_samples (out_values, time_values, timing)
  % Repeating Sequence Interpolated in the R2026b profile: a counter reads
  % the samples of one cycle, which ends with the sample at or before the
  % last time value. The inherited sample time is the smallest time step.
  if (isequal (timing, -1))
    timing = 1;
    if (isnumeric (time_values) && numel (time_values) > 1), timing = min (diff (double (time_values(:)))); endif
    if (! isfinite (timing) || timing <= 0), timing = 1; endif    % the builder reports the time values
  elseif (numel (timing) > 1)
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Repeating Sequence Interpolated tsamp must be a period or -1');
  endif
  % The native builder checks the values, but needs a first time of zero.
  % Simulink outputs the first value until the first time.
  shifted = time_values;
  if (isnumeric (time_values) && ! isempty (time_values) && time_values(1) > 0), shifted = double (time_values) - double (time_values(1)); endif
  ob_repeating_sequence_interpolated (out_values, shifted, timing);
  times = double (time_values(:)); ts = timing(1);
  count = floor (times(end) / ts * (1 + 4*eps)) + 1;
  if (! (count <= 1e6))
    error ('ob_simulink:UnsupportedFeature', 'Repeating Sequence Interpolated supports at most 1e6 samples in a cycle');
  endif
  points = min (max ((0:max (count, 1)-1)' * ts, times(1)), times(end));
  value = ob_repeating_sequence_stair (interp1 (times, double (out_values(:)), points), timing);
endfunction

function inherited_rate (value, label)
  % The 0.3.0 builders without a sample-time argument run at the rate of
  % their inputs: only Simulink's inherited -1 (or continuous 0, the same
  % thing for these algebraic blocks) is accepted.
  if (! any (cellfun (@(v) isequal (value, v), {-1, 0, [-1 0], [0 0]})))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: %s SampleTime must be -1 (inherited) or 0; a discrete sample time is not supported', label);
  endif
endfunction

function sample_count (value, label)
  if (! isnumeric (value) || ! isscalar (value) || ! isreal (value) || ! isfinite (value) || value != fix (value))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: sample-based Pulse Generator %s must be an integer number of samples', label);
  endif
endfunction

function format = save_format (text)
  % Timeseries uses the same data struct as Dataset values.
  format = text;
  if (strcmp (format, 'Timeseries') && ! ob_r2026b ())
    error ('ob_simulink:InvalidParameter', 'To Workspace Timeseries requires R2026b compatibility');
  endif
  if (! any (strcmp (format, {'Structure With Time', 'Structure', 'Array', 'Timeseries'})))
    error ('ob_simulink:InvalidParameter', ['ob_simulink: To Workspace SaveFormat must be ''Structure With Time'', ''Structure'' ' ...
            '''Array'' or ''Timeseries''']);
  endif
endfunction

function signs = sum_signs (inputs, alphabet)
  % '++-' style sign lists, '|' spacers, or an input count.
  if (isnumeric (inputs)), inputs = num2str (inputs); endif
  inputs = strrep (inputs, '|', '');
  count = str2double (inputs);
  if (! isnan (count))
    if (count < 1 || count != fix (count)), error ('ob_simulink:InvalidParameter', 'ob_simulink: input count must be a positive integer'); endif
    signs = repmat (alphabet(1), 1, count);
  else
    signs = inputs;
  endif
  if (isempty (signs) || any (! ismember (signs, alphabet)))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Inputs must use only ''%s'' characters or be a count', alphabet);
  endif
  if (numel (signs) == 1)
    error ('ob_simulink:UnsupportedFeature', 'ob_simulink: single-input %s reduction is not supported', alphabet);
  endif
endfunction

function text = default_fcn_expr ()
  text = 'sin(u(1)*exp(2.3*(-u(2))))';
endfunction

function name = function_name (text, block_type)
  % Accept 'name' or 'name(u)', the forms with an Octave function equivalent.
  text = strtrim (text);
  if (strcmp (block_type, 'Fcn') && strcmp (text, default_fcn_expr ()))
    name = 'ob_simulink_fcn_default';
    return;
  elseif (strcmp (block_type, 'Fcn') && strcmp (text, 'sin(u[1])'))
    name = 'ob_simulink_fcn_builtin';
    return;
  endif
  token = regexp (text, '^([A-Za-z]\w*)(\s*\(\s*u\s*\))?$', 'tokens', 'once');
  if (isempty (token))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: %s expression ''%s'' must be a function name or name(u)', block_type, text);
  endif
  name = token{1};
endfunction

function rate = sample_rate (value)
  [period, offset] = discrete_rate (value);
  rate = [period offset];
endfunction

function value = sampled_pulse (amplitude, period, width, delay, ts)
  % PERIOD, WIDTH and DELAY count samples of TS; sample 0 is at time zero.
  duty = 100 * min (width, period - 0.5) / period;
  value = ob_pulse_generator (amplitude, period * ts, duty, delay * ts);
  % Sampled and held at [Ts 0], so the block has Simulink's discrete
  % rate: it counts for FixedStep 'auto' and inherited (-1) blocks
  % downstream run at Ts.  The edges fall on sample hits.
  outport = find (strcmp ({value.blocks.type}, 'Outport'), 1);
  value = ob_hold_builder_output (value, outport, zeros (size (amplitude)), [ts 0]);
endfunction

function [period, offset] = discrete_rate (value)
  % -1 inherits; T or [T offset] is explicit.
  if (! isnumeric (value) || isempty (value) || numel (value) > 2 || ! isreal (value))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: SampleTime must be -1, T, or [T offset]');
  endif
  if (isequal (value, -1) || isequal (value, 0) || isequal (value, [-1 0]))
    period = 0; offset = 0;
  else
    period = value(1); offset = 0;
    if (numel (value) == 2), offset = value(2); endif
    if (period <= 0 || offset < 0 || offset >= period)
      error ('ob_simulink:InvalidParameter', 'ob_simulink: SampleTime needs T > 0 and 0 <= offset < T');
    endif
  endif
endfunction

function methods = integrator_methods ()
  methods = {'Integration: Forward Euler', 'Integration: Backward Euler', 'Integration: Trapezoidal', ...
             'Accumulation: Forward Euler', 'Accumulation: Backward Euler', 'Accumulation: Trapezoidal'};
endfunction

function [x0, lo, hi] = integrator_limits (x0, params)
  lo = evaluate (params.LowerSaturationLimit, 'DiscreteIntegrator', 'LowerSaturationLimit');
  hi = evaluate (params.UpperSaturationLimit, 'DiscreteIntegrator', 'UpperSaturationLimit');
  shape = [];
  for item = {x0, lo, hi}
    value = item{1};
    if (! isnumeric (value) || ! isreal (value) || isempty (value) || ndims (value) > 2 ...
        || any (isnan (value(:))) || (! isscalar (value) && ! isempty (shape) && ! isequal (size (value), shape)))
      error ('ob_simulink:InvalidParameter', 'Discrete integrator initial condition and limits must have matching dimensions or be scalar');
    endif
    if (! isscalar (value)), shape = size (value); endif
  endfor
  if (isscalar (x0) && ! isempty (shape)), x0 = repmat (x0, shape); endif
  if (strcmp (params.InitialConditionSource, 'external'))
    % This placeholder is replaced by the sampled input on the first hit.
    x0 = min (hi, max (lo, x0));
  endif
  if (any (lo(:) >= hi(:)) || any (! isfinite (x0(:))) || any (x0(:) < lo(:) | x0(:) > hi(:)))
    error ('ob_simulink:InvalidParameter', 'Each discrete integrator channel requires ordered limits containing its initial condition');
  endif
  % Native constant blocks require finite values. For a finite signal,
  % the largest representable magnitude leaves an unbounded lane unchanged.
  if (! isscalar (lo)), lo(lo == -Inf) = -realmax; endif
  if (! isscalar (hi)), hi(hi == Inf) = realmax; endif
endfunction

function body = integrator_body (x0, rate, params)
  method = params.IntegratorMethod;
  external = strcmp (params.InitialConditionSource, 'external');
  reset = ! strcmp (params.ExternalReset, 'none');
  lo = -Inf; hi = Inf;
  limited = is_true (params.LimitOutput);
  if (limited), [x0, lo, hi] = integrator_limits (x0, params); endif
  % Auto initialization uses x0 as the state. The current input also
  % contributes to the output for backward Euler and trapezoidal rules.
  step = rate(1);
  if (strncmp (method, 'Accumulation:', 13)), step = 1; endif
  direct = step;
  if (! isempty (strfind (method, 'Trapezoidal'))), direct /= 2;
  elseif (! isempty (strfind (method, 'Forward Euler'))), direct = 0; endif
  % Every channel has the same coefficients. Scalar gains keep the
  % realization linear in the signal width without dense identity matrices.
  body = ob_discrete_state_space (1, step, 1, direct, rate(1), 0, rate(2));
  state = find (strcmp ({body.blocks.type}, 'Unit Delay'));
  body.blocks(state).value = x0;
  % The scalar builder also creates a scalar hold for direct feedthrough.
  % Match its storage to the state even when the first hit is at time zero.
  hold_id = find (strcmp ({body.blocks.type}, 'Rate Transition'));
  if (! isempty (hold_id))
    body.blocks(hold_id).value = zeros (size (x0));
  elseif (rate(2) > 0 || reset || external)
    port = find (strcmp ({body.blocks.type}, 'Outport'));
    body = ob_hold_builder_output (body, port, zeros (size (x0)), rate);
    hold_id = numel (body.blocks);
  endif
  if (external), body.external_initial_storage = [state hold_id]; endif
  output_initial = direct != 0 && strcmp (params.InitialConditionSetting, 'Output');
  if (reset || external || output_initial)
    [body, load_initial, selected] = reset_integrator_state (body, state, rate, params.ExternalReset, external, lo, hi, output_initial);
    if (output_initial)
      body = initialize_integrator_output (body, state, hold_id, load_initial, selected, step-direct);
    endif
  endif
  if (limited)
    if (any (isfinite (lo(:))) || any (isfinite (hi(:))))
      % Clamp the next state separately from the direct output. The
      % trapezoidal output uses only half the increment.
      body = limit_integrator_input (body, state, lo, hi, 'State limit');
      if (direct != 0)
        body = limit_integrator_input (body, hold_id, lo, hi, 'Output limit');
      endif
    endif
  endif
endfunction

function body = initialize_integrator_output (body, state, hold_id, load_initial, selected, carry)
  % On the first hit and resets, bypass the direct term completely.
  % The next state retains only the part of the input not used by the
  % direct term. Avoid subtracting two large increments to recover x0.
  output_row = find (body.edges(:,3) == hold_id);
  state_row = find (body.edges(:,3) == state);
  [body, output] = ob_builder_block (body, 'Switch', .5, 'Initial output', .8, .3, ...
                                    [selected load_initial body.edges(output_row,1)]);
  body.edges(output_row,1) = output;
  next = selected;
  if (carry != 0)
    input = find (strcmp ({body.blocks.type}, 'Inport') & cellfun (@(v) isequal (v, 1), {body.blocks.value}));
    [body, inc] = ob_builder_block (body, 'Gain', carry, 'Initial increment', .2, .45, input);
    [body, next] = ob_builder_block (body, 'Sum', [], 'Initial update', .35, .45, [selected inc]);
  endif
  [body, update] = ob_builder_block (body, 'Switch', .5, 'Next state', .5, .45, ...
                                    [next load_initial body.edges(state_row,1)]);
  body.edges(state_row,1) = update;
  body.sample_times(update,:) = [0 0];
endfunction

function [body, reset, selected] = reset_integrator_state (body, state, rate, mode, external, lo, hi, output_initial)
  % Select the initial state before both the output and update equations.
  % Sampling the output prevents a reset change between hits leaking out.
  uses = find (body.edges(:,1) == state);
  reset = [];
  if (! strcmp (mode, 'none'))
    [body, gate] = ob_builder_block (body, 'Inport', 2, 'Reset', .1, .92);
    [body, reset] = ob_reset_hits (body, gate, mode, rate, 'sign');
  endif
  if (external)
    % Port order is data, optional reset, then initial condition. A sampled
    % flag stays high until the first hit, including a nonzero offset.
    port = 2 + ! isempty (reset);
    [body, initial] = ob_builder_block (body, 'Inport', port, 'Initial', .1, .13);
  else
    [body, initial] = ob_builder_block (body, 'Constant', body.blocks(state).value, 'Initial', .75, .92);
  endif
  if (external || output_initial)
    [body, zero] = ob_builder_block (body, 'Constant', 0, 'Zero', .25, .13);
    [body, first] = ob_builder_block (body, 'Unit Delay', 1, 'First hit', .42, .13, zero);
    body.sample_times(first,:) = rate;
    if (isempty (reset)), reset = first;
    else
      [body, reset] = ob_builder_block (body, 'Sum', [], 'Load initial', .57, .13, [first reset]);
    endif
  endif
  [body, selected] = ob_builder_block (body, 'Switch', .5, 'Select state', .68, .78, [initial reset state]);
  body.edges(uses,1) = selected;
  body.sample_times(selected,:) = [0 0];
  if (external && (any (isfinite (lo(:))) || any (isfinite (hi(:)))))
    body = limit_integrator_input (body, selected, lo, hi, 'Initial limit', 1);
  endif
endfunction

function body = limit_integrator_input (body, target, lo, hi, label, port = 1)
  row = find (body.edges(:,3) == target & body.edges(:,4) == port);
  source = body.edges(row,1);
  if (isscalar (lo) && isscalar (hi) && isfinite (lo) && isfinite (hi))
    kind = 'Saturation'; value = [lo hi];
  else
    kind = 'Subsystem'; value = saturation_subsystem (lo, hi);
  endif
  node = body.blocks(target);
  [body, id] = ob_builder_block (body, kind, value, label, node.x, node.y-.1, source);
  body.edges(row,1) = id;
  body.sample_times(id,:) = [0 0];
endfunction

function model = sampled_chain (n, x0, rate, hold_output = false, kind = 'Unit Delay', variable = false, external = false)
  % A delay line or a single discrete integrator at a shared clock.
  model = ob_builder_block ();
  [model, previous] = ob_builder_block (model, 'Inport', 1, 'u', 0.1, 0.5);
  initial = x0;
  taps = zeros (1,n+1);
  taps(1) = previous;
  if (external), storage = zeros (1, n); endif
  for k = 1:n
    if (iscell (x0)), initial = x0{k}; endif
    [model, previous] = ob_builder_block (model, kind, initial, sprintf ('z%d', k), ...
                                          0.1 + 0.8 * k / (n + 1), 0.5, previous);
    if (external), storage(k) = previous; endif
    taps(k+1) = previous;
  endfor
  if (external)
    % Capture the initial input once, at the first hit, and count the hits.
    % The stages start at zero. Until a sample has crossed the requested
    % number of stages, the output reads the captured history instead.
    [model, seed] = ob_builder_block (model, 'Inport', 2+variable, 'Initial', .1, .15);
    [model, one] = ob_builder_block (model, 'Constant', 1, 'One', .1, .05);
    [model, hits] = ob_builder_block (model, 'Unit Delay', 0, 'Hits', .3, .05);
    [model, next] = ob_builder_block (model, 'Sum', [], 'Next', .2, .05, [hits one]);
    [model, kept] = ob_builder_block (model, 'Unit Delay', 0, 'Captured', .2, .25);
    [model, history] = ob_builder_block (model, 'Switch', .5, 'History', .3, .15, [kept hits seed]);
    model.edges(end+1:end+2,:) = [next 1 hits 1; history 1 kept 1];
    storage(n+1) = kept;
  endif
  if (variable)
    % A request in [k,k+1) selects tap k. Outside the range the
    % threshold chain naturally selects the current input or last tap.
    [model, request] = ob_builder_block (model, 'Inport', 2, 'Length', .1, .85);
    model.port_shapes = {[], [1 1]};
    previous = taps(1);
    for k = 1:n
      [model, previous] = ob_builder_block (model, 'Switch', k, sprintf ('Tap%d', k), ...
        .1 + .65*k/(n+1), .75, [taps(k+1) request previous]);
    endfor
  endif
  if (external)
    position = hits; first = 0;
    if (variable)
      % Count from the hit at which the requested tap holds real data.
      [model, zero] = ob_builder_block (model, 'Constant', 0, 'Zero', .1, .95);
      [model, limit] = ob_builder_block (model, 'Constant', n, 'Limit', .2, .95);
      [model, tap] = ob_builder_block (model, 'Function', [], 'max', .2, .85, [request zero]);
      [model, tap] = ob_builder_block (model, 'Function', [], 'min', .3, .85, [tap limit]);
      [model, tap] = ob_builder_block (model, 'Function', [], 'floor', .4, .85, tap);
      [model, position] = ob_builder_block (model, 'Function', [], 'minus', .5, .85, [hits tap]);
      first = -n;
    endif
    [model, previous] = ob_builder_block (model, 'Switch', first+n-.5, 'Select', .75, .5, ...
                                          [previous position history]);
    chosen = previous;
  endif
  if (hold_output)
    % The state starts at x0, but the output port stays zero until
    % the first sample hit. Use the same hold in Octave and generated C.
    [model, previous] = ob_builder_block (model, 'Rate Transition', zeros (size (initial)), ...
                                          'Sample', 0.8, 0.5, previous);
  endif
  if (external)
    % Resolve data and history dimensions once the parent is wired.
    model.delay_history = struct ('data', taps(1), 'seed', seed, ...
      'stages', storage(1:n), 'captured', kept, 'history', history, ...
      'position', position, 'first', first, 'select', chosen, 'hold', previous);
  endif
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.9, 0.5, previous);
  if (rate(1) > 0)
    model.sample_times = zeros (numel (model.blocks), 2);
    clocked = find (ismember ({model.blocks.type}, {kind,'Rate Transition'}));
    model.sample_times(clocked, :) = repmat (rate, numel (clocked), 1);
  endif
endfunction

function library_context (model, name, fixed_grid)
  % With adaptive integration, a major step can differ from the output schedule.
  holds = library_blocks (model, name, 'ZeroOrderHold');
  for k = 1:numel (holds)
    ts = evaluate (holds{k}{2}.Params.SampleTime, 'ZeroOrderHold', 'SampleTime');
    if (ob_r2026b () && ts(1) == -1), continue; endif
    if (isequal (ts, -1) || isequal (ts, [-1 0]) || isequal (ts, 0))
      error ('ob_simulink:InvalidParameter', ['sim: Zero-Order Hold %s needs an explicit SampleTime T ' ...
             'or [T offset]; inherited (-1) and continuous (0) sample times are not supported'], holds{k}{1});
    endif
  endfor
  if (fixed_grid || ! ob_has_continuous (model)), return; endif
  paths = cellfun (@(item) item{1}, library_blocks (model, name, 'Memory'), 'UniformOutput', false);
  if (! isempty (paths) && ! ob_r2026b ())
    error ('ob_simulink:UnsupportedFeature', 'sim: Memory block %s is in a model with continuous states; Memory is supported only in discrete models', strjoin (paths, ', '));
  endif
  if (! isempty (paths))
    error ('ob_simulink:UnsupportedFeature', ['sim: Memory block %s is in a model with continuous ' ...
           'states; Memory needs a fixed-step grid or a discrete model (use a Unit Delay or Transport ' ...
           'Delay)'], strjoin (paths, ', '));
  endif
endfunction

function found = library_blocks (model, prefix, kind)
  % {path, metadata} of every block of the command-API KIND in the hierarchy.
  found = {};
  for k = 1:numel (model.blocks)
    block = model.blocks(k);
    here = [prefix '/' block.name];
    if (isfield (block, 'simulink') && isstruct (block.simulink) && ! isempty (block.simulink) ...
        && strcmp (meta_kind (block.simulink), kind))
      found{end+1} = {here, block.simulink};
    elseif (strcmp (block.type, 'Subsystem') && isstruct (block.value) && isfield (block.value, 'blocks') ...
            && ! is_call_kind (block, {'PIDController', 'PIDController2DOF'}))
      found = [found library_blocks(block.value, here, kind)];
    endif
  endfor
endfunction

function model = signed_sum (signs)
  % Virtual subsystem: In_k (negated by Gain -1 for '-') chained through Sum.
  n = numel (signs);
  model = empty_model ();
  for k = 1:n
    model.blocks(end+1) = leaf ('Inport', k, sprintf ('In%d', k), 0.1, 1 - k/(n+1));
  endfor
  terms = 1:n;
  for k = 1:n
    if (signs(k) == '-')
      model.blocks(end+1) = leaf ('Gain', -1, sprintf ('Negate%d', k), 0.3, 1 - k/(n+1));
      model.edges(end+1, :) = [k 1 numel(model.blocks) 1];
      terms(k) = numel (model.blocks);
    endif
  endfor
  model = chain (model, terms, @(k) leaf ('Sum', [], sprintf ('Sum%d', k), 0.5 + 0.05*k, 0.5));
endfunction

function model = elementwise_product (signs)
  n = numel (signs);
  if (signs(1) == '/')
    error ('ob_simulink:UnsupportedFeature', 'ob_simulink: a Product whose first input divides is not supported');
  endif
  model = empty_model ();
  for k = 1:n
    model.blocks(end+1) = leaf ('Inport', k, sprintf ('In%d', k), 0.1, 1 - k/(n+1));
  endfor
  previous = 1;
  for k = 2:n
    operation = 'times'; if (signs(k) == '/'), operation = 'rdivide'; endif
    block = leaf ('Function', [], operation, 0.4 + 0.05*k, 0.5);
    model.blocks(end+1) = block;
    id = numel (model.blocks);
    model.edges(end+1:end+2, :) = [previous 1 id 1; k 1 id 2];
    previous = id;
  endfor
  model.blocks(end+1) = leaf ('Outport', 1, 'Out1', 0.9, 0.5);
  model.edges(end+1, :) = [previous 1 numel(model.blocks) 1];
endfunction

function model = chain (model, terms, make)
  previous = terms(1);
  for k = 2:numel (terms)
    model.blocks(end+1) = make (k);
    id = numel (model.blocks);
    model.edges(end+1:end+2, :) = [previous 1 id 1; terms(k) 1 id 2];
    previous = id;
  endfor
  model.blocks(end+1) = leaf ('Outport', 1, 'Out1', 0.9, 0.5);
  model.edges(end+1, :) = [previous 1 numel(model.blocks) 1];
endfunction

function model = sine_subsystem (amplitude, bias, frequency, phase)
  model = empty_model ();
  model.blocks = [leaf('Time', [], 'Clock', 0.1, 0.5) leaf('Gain', frequency, 'Frequency', 0.25, 0.5) ...
                  leaf('Constant', phase, 'Phase', 0.25, 0.3) leaf('Sum', [], 'Argument', 0.4, 0.45) ...
                  leaf('Function', [], 'sin', 0.55, 0.45) leaf('Gain', amplitude, 'Amplitude', 0.7, 0.45) ...
                  leaf('Constant', bias, 'Bias', 0.7, 0.25) leaf('Sum', [], 'Offset', 0.82, 0.4) ...
                  leaf('Outport', 1, 'Out1', 0.94, 0.4)];
  model.edges = [1 1 2 1; 2 1 4 1; 3 1 4 2; 4 1 5 1; 5 1 6 1; 6 1 8 1; 7 1 8 2; 8 1 9 1];
endfunction

function model = ramp_subsystem (slope, start, initial)
  model = empty_model ();
  model.blocks = [leaf('Time', [], 'Clock', 0.1, 0.5) leaf('Constant', -start, 'Start', 0.1, 0.3) ...
                  leaf('Sum', [], 'Elapsed', 0.25, 0.45) leaf('Step', [start 0 1], 'Active', 0.25, 0.7) ...
                  leaf('Product', [], 'Gate', 0.4, 0.55) leaf('Gain', slope, 'Slope', 0.55, 0.55) ...
                  leaf('Constant', initial, 'Initial', 0.55, 0.3) leaf('Sum', [], 'Output', 0.75, 0.5) ...
                  leaf('Outport', 1, 'Out1', 0.92, 0.5)];
  model.edges = [1 1 3 1; 2 1 3 2; 4 1 5 1; 3 1 5 2; 5 1 6 1; 6 1 8 1; 7 1 8 2; 8 1 9 1];
endfunction

function value = state_value (value)
  % States hold doubles whatever the class of their initial condition.
  if (ob_r2026b () && (islogical (value) || isinteger (value))), value = double (value); endif
endfunction

function model = gain_subsystem (gain, multiplication)
  % Non-scalar Gain modes from native blocks: K.*u is a 'times' Function
  % of a Constant K (exportable to C), u*K a Product, and K*u(:) a Gain
  % after a 'vec' Function.
  model = empty_model ();
  switch (multiplication)
    case 'Element-wise(K.*u)'
      model.blocks = [leaf('Inport', 1, 'u', 0.1, 0.4) leaf('Constant', gain, 'K', 0.1, 0.7) ...
                      leaf('Function', [], 'times', 0.5, 0.5) leaf('Outport', 1, 'Out1', 0.9, 0.5)];
      model.edges = [2 1 3 1; 1 1 3 2; 3 1 4 1];
    case 'Matrix(u*K)'
      model.blocks = [leaf('Inport', 1, 'u', 0.1, 0.4) leaf('Constant', gain, 'K', 0.1, 0.7) ...
                      leaf('Product', [], 'uK', 0.5, 0.5) leaf('Outport', 1, 'Out1', 0.9, 0.5)];
      model.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
    otherwise                                % 'Matrix(K*u) (u vector)'
      model.blocks = [leaf('Inport', 1, 'u', 0.1, 0.5) leaf('Function', [], 'vec', 0.35, 0.5) ...
                      leaf('Gain', gain, 'K', 0.6, 0.5) leaf('Outport', 1, 'Out1', 0.9, 0.5)];
      model.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1];
  endswitch
endfunction

function model = multi_minmax (op, count)
  % Binary min/max ignore one NaN and retain the first argument on ties.
  % Give the newer port first place to preserve Simulink's signed zero.
  validateattributes (count, {'numeric'}, {'scalar','real','finite','integer','positive'}, 'MinMax', 'Inputs');
  count = double (count);
  model = ob_builder_block ();
  for k = 1:count
    model = ob_builder_block (model, 'Inport', k, sprintf ('u%d', k), .1, k/(count+1));
  endfor
  acc = 1;
  for k = 2:count
    [model, acc] = ob_builder_block (model, 'Function', [], op, .2+.6*k/count, .5, [k acc]);
  endfor
  model = ob_builder_block (model, 'Outport', 1, 'y', .95, .5, acc);
endfunction

function model = saturation_subsystem (lo, hi)
  % Omit an unbounded side entirely. Scalar and array limits broadcast
  % against the signal without introducing a zero gain or rounding it.
  if (! isnumeric (lo) || ! isnumeric (hi) || ! isreal (lo) || ! isreal (hi) ...
      || isempty (lo) || isempty (hi) || ndims (lo) > 2 || ndims (hi) > 2 ...
      || (! isscalar (lo) && ! isscalar (hi) && ! size_equal (lo, hi)) ...
      || (! all (isfinite (lo(:))) && ! (isscalar (lo) && lo == -Inf)) ...
      || (! all (isfinite (hi(:))) && ! (isscalar (hi) && hi == Inf)) ...
      || any ((lo > hi)(:)))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Saturation needs ordered limits of compatible size');
  endif
  model = empty_model ();
  model.blocks = leaf ('Inport', 1, 'u', .1, .5);
  src = 1;
  limits = {lo, hi};
  names = {'ob_simulink_lower', 'ob_simulink_upper'};
  for k = 1:2
    if (isscalar (limits{k}) && isinf (limits{k})), continue; endif
    id = numel (model.blocks) + 1;
    model.blocks(id) = leaf ('Constant', limits{k}, sprintf ('Limit%d', k), .3*k, .8);
    model.blocks(id+1) = leaf ('Function', [], names{k}, .3*k, .5);
    model.edges(end+1:end+2, :) = [src 1 id+1 1; id 1 id+1 2];
    src = id+1;
  endfor
  model.blocks(end+1) = leaf ('Outport', 1, 'Out1', .9, .5);
  model.edges(end+1, :) = [src 1 numel(model.blocks) 1];
endfunction

function model = switch_subsystem (criterion, threshold)
  % The native Switch passes u1 when u2 >= Threshold.  Since
  % u2 > T == !(-u2 >= -T) and u2 ~= 0 == !(-|u2| >= 0), the other
  % criteria negate the control (after abs) and swap the data inputs,
  % which keeps the realization exportable to C.
  model = empty_model ();
  model.blocks = [leaf('Inport', 1, 'u1', 0.1, 0.8) leaf('Inport', 2, 'u2', 0.1, 0.5) ...
                  leaf('Inport', 3, 'u3', 0.1, 0.2)];
  control = 2;
  if (strcmp (criterion, 'nonzero'))
    model.blocks(end+1) = leaf ('Function', [], 'abs', 0.3, 0.5);
    model.edges(end+1, :) = [control 1 numel(model.blocks) 1];
    control = numel (model.blocks);
  endif
  model.blocks(end+1) = leaf ('Gain', -1, 'Negate', 0.45, 0.5);
  model.edges(end+1, :) = [control 1 numel(model.blocks) 1];
  control = numel (model.blocks);
  model.blocks(end+1) = leaf ('Switch', 0 - threshold, 'Switch', 0.65, 0.5);   % +0, not -0
  id = numel (model.blocks);
  model.edges(end+1:end+3, :) = [3 1 id 1; control 1 id 2; 1 1 id 3];
  model.blocks(end+1) = leaf ('Outport', 1, 'Out1', 0.9, 0.5);
  model.edges(end+1, :) = [id 1 numel(model.blocks) 1];
endfunction

function [x, y] = default_position (count)
  x = 0.12 + 0.16 * mod (count, 6);
  y = 0.85 - 0.2 * mod (floor (count / 6), 5);
endfunction

function block = leaf (type, value, name, x, y)
  block = struct ('type', type, 'value', value, 'name', name, 'x', x, 'y', y);
endfunction

%% ---------------------------------------------------------------- blocks

function [systems, path] = add_block (systems, source, destination, varargin)
  if (! ischar (source) || ! ischar (destination))
    error ('ob_simulink:Usage', 'add_block: supply a library source and a destination path');
  endif
  parts = split_path (destination);
  if (numel (parts) < 2), error ('ob_simulink:Usage', 'add_block: destination must be system/name'); endif
  options = varargin;
  unique_name = false;
  position = [];
  keep = true (size (options));
  for k = 1:2:numel (options) - 1
    if (strcmpi (options{k}, 'MakeNameUnique'))
      unique_name = is_true (options{k+1}); keep(k:k+1) = false;
    elseif (strcmp (options{k}, 'Name'))
      parts{end} = options{k+1};
      if (! ischar (parts{end}) || isempty (parts{end}) || rows (parts{end}) != 1)
        error ('ob_simulink:InvalidName', 'add_block: expected a nonempty Name');
      endif
      keep(k:k+1) = false;
    elseif (strcmp (options{k}, 'Position'))
      position = options{k+1};
      position_to_xy (position);
      keep(k:k+1) = false;
    endif
  endfor
  options = options(keep);
  if (mod (numel (options), 2)), error ('ob_simulink:Usage', 'add_block: parameters must be name/value pairs'); endif
  parent = strjoin (parts(1:end-1), '/');
  [index, levels] = resolve_diagram (systems, parent);
  name = parts{end};
  model = systems(index).model;
  diagram = ob_model_at (model, levels);
  existing = display_names (diagram);
  if (any (strcmp (existing, name)))
    if (! unique_name)
      error ('ob_simulink:NameInUse', 'add_block: A new block named ''%s'' cannot be added: a block with that name already exists', ...
             destination);
    endif
    base = regexprep (name, '\d+$', ''); counter = 1;
    while (any (strcmp (existing, sprintf ('%s%d', base, counter)))), counter += 1; endwhile
    name = sprintf ('%s%d', base, counter);
  endif
  path = [parent '/' name];
  % A block can also be copied from another loaded diagram by its path.
  copied = [];
  copied_rate = [0 0];
  try
    if (! isempty (find_entry (systems, root_name (source))))
      [source_index, source_levels, source_id] = resolve (systems, source);
      if (! isempty (source_id))
        source_diagram = ob_model_at (systems(source_index).model, source_levels);
        copied = source_diagram.blocks(source_id);
        if (isfield (source_diagram, 'sample_times') && rows (source_diagram.sample_times) >= source_id)
          copied_rate = source_diagram.sample_times(source_id,:);
        endif
      endif
    endif
  catch
    copied = [];
  end_try_catch
  if (! isempty (copied))
    meta = block_meta (copied);
    if (isempty (meta)), error ('ob_simulink:UnsupportedFeature', 'add_block: only blocks created by add_block can be copied'); endif
  else
    meta = library_block (source);
  endif
  kind = meta_kind (meta);
  if (strcmp (kind, 'ForEach'))
    if (isempty (levels)), error ('ob_simulink:Usage', 'add_block: a For Each block belongs inside a subsystem'); endif
    if (for_each_block (diagram)), error ('ob_simulink:Usage', 'add_block: this subsystem already contains a For Each block'); endif
  endif
  if (any (strcmp (kind, {'ForIterator', 'WhileIterator'})))
    if (isempty (levels)), error ('ob_simulink:Usage', 'add_block: a %s block belongs inside a subsystem', kind); endif
    if (iterator_block (diagram)), error ('ob_simulink:Usage', 'add_block: this subsystem already contains an iterator block'); endif
  endif
  if (any (strcmp (kind, {'EnablePort', 'TriggerPort', 'ResetPort', 'ActionPort'})))
    if (isempty (levels)), error ('ob_simulink:Usage', 'add_block: %s blocks belong inside a subsystem', meta.BlockType); endif
    systems(index).model = add_control_port (model, levels, name, meta, options);
    return;
  endif
  meta = subsystem_params (meta);
  for k = 1:2:numel (options)
    meta = set_block_param (meta, options{k}, options{k+1}, name);
  endfor
  count = numel (diagram.blocks);
  [x, y] = default_position (count);
  if (! isempty (position)), [x, y] = position_to_xy (position); endif
  block = leaf ('Constant', 0, name, x, y);
  block.simulink = meta;
  if (strcmp (kind, 'SubSystem') && ! isempty (copied))
    block.type = 'Subsystem';
    block.value = copied.value;
  elseif (strcmp (kind, 'SubSystem'))
    child = empty_model ();
    mode = meta.Params.Mode;
    each = strcmp (mode, 'for-each');
    iterated = any (strcmp (mode, {'for-iterator', 'while-iterator'}));
    while_loop = strcmp (mode, 'while-iterator');
    if (strcmp (mode, 'atomic') || each || iterated), mode = 'virtual'; endif
    if (strcmp (mode, 'empty'))
      mode = 'virtual';                  % built-in/SubSystem starts without ports
    else
      child.blocks = [leaf('Inport', 1, 'In1', 0.2, 0.5) leaf('Outport', 1, 'Out1', 0.8, 0.5)];
      child.edges = [1 1 2 1];
      child.blocks = ob_store_meta (child.blocks, 1, port_meta ('Inport'));
      child.blocks = ob_store_meta (child.blocks, 2, port_meta ('Outport'));
    endif
    % Library conditional subsystems contain their Enable/Trigger/Reset block.
    ports = struct ('name', {}, 'BlockType', {}, 'Params', {});
    if (strcmp (mode, 'enabled') || strncmp (mode, 'enabled_', 8))
      ports(end+1) = struct ('name', 'Enable', 'BlockType', 'EnablePort', 'Params', struct ('StatesWhenEnabling', 'held', 'ZeroCross', 'on'));
    endif
    if (any (strcmp (mode, {'rising', 'enabled_rising', 'function-call'})))
      ports(end+1) = struct ('name', 'Trigger', 'BlockType', 'TriggerPort', 'Params', ...
                             struct ('TriggerType', 'rising', 'InitialTriggerSignalState', compatibility_state (), 'ZeroCross', 'on'));
      if (strcmp (mode, 'function-call'))
        ports(end).Params.TriggerType = 'function-call';
        ports(end).Params.StatesWhenEnabling = 'held';
        ports(end).Params.SampleTimeType = 'triggered';
        ports(end).Params.SampleTime = '1';
      endif
    endif
    if (strcmp (mode, 'reset_rising'))
      ports(end+1) = struct ('name', 'Reset', 'BlockType', 'ResetPort', 'Params', struct ('ResetTriggerType', 'rising', 'ZeroCross', 'on'));
    endif
    if (strcmp (mode, 'action'))
      ports(end+1) = struct ('name', 'Action Port', 'BlockType', 'ActionPort', 'Params', ...
                             struct ('InitializeStates', 'held', 'PropagateVarSize', 'Only when execution is resumed'));
    endif
    if (! isempty (ports)), child.simulink_ports = ports; endif
    child = set_mode (child, control_mode (ports), ports);
    if (each)
      control = leaf ('Constant', 0, 'For Each', 0.5, 0.1);
      control.simulink = library_block ('built-in/ForEach');
      child.blocks = ob_store_meta_block (child.blocks, 3, control);
      child = match_partitions (child);
      child.blocks(3).simulink.Params.InputPartition = {'on'};
    elseif (iterated)
      path = {'built-in/ForIterator', 'built-in/WhileIterator'}{1 + while_loop};
      control = leaf ('Constant', 0, {'For Iterator', 'While Iterator'}{1 + while_loop}, 0.3, 0.1);
      control.simulink = library_block (path);
      child.blocks = ob_store_meta_block (child.blocks, 3, control);
      child = realize_block (child, 3);
      if (while_loop)
        start = leaf ('Inport', 2, 'IC', 0.1, 0.1);
        start.simulink = port_meta ('Inport');
        start.simulink.Params.Port = '2';
        child.blocks = ob_store_meta_block (child.blocks, 4, start);
        child.edges(end+1,:) = [4 1 3 2];
      endif
    endif
    meta.Params = rmfield (meta.Params, 'Mode');
    block.simulink = meta;
    block.type = 'Subsystem'; block.value = child;
  elseif (any (strcmp (kind, {'Inport', 'Outport'})) && isempty (meta.Params.Port))
    meta.Params.Port = num2str (sum (strcmp ({diagram.blocks.type}, kind)) + 1);
    block.simulink = meta;
  endif
  diagram.blocks = ob_store_meta_block (diagram.blocks, count + 1, block);
  if (isfield (diagram, 'sample_times')), diagram.sample_times(end+1, :) = [0 0]; endif
  diagram = realize_block (diagram, count + 1);
  if (strcmp (kind, 'SubSystem') && any (copied_rate))
    if (! isfield (diagram, 'sample_times')), diagram.sample_times = zeros (count + 1, 2); endif
    diagram.sample_times(count+1,:) = copied_rate;
  endif
  if (strcmp (kind, 'Outport') && isfield (diagram, 'execution') ...
      && isfield (diagram.execution, 'initial_outputs'))
    diagram.execution.initial_outputs{end+1} = 0;
    % A per-port OutputWhenDisabled list grows with the Outports.
    if (isfield (diagram.execution, 'outputs') && iscell (diagram.execution.outputs))
      diagram.execution.outputs{end+1} = 'held';
    endif
  endif
  diagram = match_partitions (diagram);
  model = ob_set_model_at (model, levels, diagram);
  if (strcmp (kind, 'Inport') && ! isempty (levels) && isfield (diagram, 'simulink_ports'))
    % Data inputs precede every control, including both combined controls.
    model = shift_control_wires (model, levels, sum (strcmp ({diagram.blocks.type}, 'Inport')));
  endif
  systems(index).model = model;
endfunction

function meta = port_meta (kind)
  params = struct ('Port', '1');
  if (strcmp (kind, 'Outport')), params.OutputWhenDisabled = 'held'; params.InitialOutput = '[]'; endif
  meta = struct ('BlockType', kind, 'MaskType', '', 'Kind', kind, 'Params', params);
endfunction

function meta = block_meta (block)
  meta = [];
  if (isfield (block, 'simulink') && isstruct (block.simulink) && ! isempty (block.simulink))
    meta = block.simulink;
    if (! isfield (meta, 'Kind')), meta = upgrade_meta (meta); endif
    if (any (strcmp (meta.Kind, {'MultiPortSwitch', 'DiscreteIntegrator', 'PIDController', 'PIDController2DOF'})))
      meta = add_new_params (meta);
    endif
  endif
endfunction

function meta = add_new_params (meta)
  if (strcmp (meta_kind (meta), 'DiscreteIntegrator') && ! isfield (meta.Params, 'IntegratorMethod'))
    meta.Params.IntegratorMethod = 'Integration: Forward Euler';
  endif
  if (strcmp (meta_kind (meta), 'DiscreteIntegrator') && ! isfield (meta.Params, 'ExternalReset'))
    meta.Params.ExternalReset = 'none';
  endif
  if (strcmp (meta_kind (meta), 'DiscreteIntegrator') && ! isfield (meta.Params, 'InitialConditionSource'))
    meta.Params.InitialConditionSource = 'internal';
  endif
  if (strcmp (meta_kind (meta), 'DiscreteIntegrator') && ! isfield (meta.Params, 'InitialConditionSetting'))
    meta.Params.InitialConditionSetting = 'Auto';
  endif
  if (strcmp (meta_kind (meta), 'DiscreteIntegrator') && ! isfield (meta.Params, 'LimitOutput'))
    meta.Params.LimitOutput = 'off';
    meta.Params.LowerSaturationLimit = '-inf';
    meta.Params.UpperSaturationLimit = 'inf';
  endif
  if (ob_r2026b () && any (strcmp (meta_kind (meta), {'PIDController', 'PIDController2DOF'})) ...
      && ! isfield (meta.Params, 'TrackingMode'))
    meta.Params = pid_state_params (meta.Params);
  endif
  % Parameters added after 1.0.0 get their library defaults on metadata
  % that already has a Kind, which upgrade_meta leaves unchanged.
  if (strcmp (meta_kind (meta), 'MultiPortSwitch') && isstruct (meta.Params) ...
      && ! isfield (meta.Params, 'DataPortIndices'))
    names = fieldnames (meta.Params);
    meta.Params.DataPortIndices = '{1,2,3}';
    % Keep the library's parameter order (DataPortIndices after Inputs).
    at = find (strcmp (names, 'Inputs'), 1);
    if (! isempty (at))
      meta.Params = orderfields (meta.Params, [names(1:at); {'DataPortIndices'}; names(at+1:end)]);
    endif
  endif
endfunction

function blocks = ob_store_meta_block (blocks, id, block)
  % Keep a common struct schema while adding the 'simulink' metadata field.
  for name = fieldnames (block)'
    if (! isfield (blocks, name{1}))
      if (isempty (blocks))
        template = cell2struct (cell (numel (fieldnames (blocks)) + 1, 1), [fieldnames(blocks); name], 1);
        blocks = template([]);
      else
        [blocks.(name{1})] = deal ([]);
      endif
    endif
  endfor
  for name = fieldnames (blocks)'
    if (! isfield (block, name{1})), block.(name{1}) = []; endif
  endfor
  block = orderfields (block, fieldnames (blocks));
  if (isempty (blocks)), blocks = block; else blocks(id) = block; endif
endfunction

function blocks = ob_store_meta (blocks, id, meta)
  block = blocks(id); block.simulink = meta;
  blocks = ob_store_meta_block (blocks, id, block);
endfunction

function yes = has_input_clock (meta)
  % Library blocks with states whose inherited clock is that of their input.
  kind = meta_kind (meta);
  if (strcmp (kind, 'RateLimiter'))
    yes = strcmpi (meta.Params.SampleTimeMode, 'inherited') && evaluate (meta.Params.OctaveSampleTime, kind, 'OctaveSampleTime')(1) == -1;
    return;
  endif
  yes = any (strcmp (kind, {'DiscreteFilter', 'DiscreteTransferFcn', 'DiscreteStateSpace', 'Relay', 'Backlash'})) ...
        && evaluate (meta.Params.SampleTime, kind, 'SampleTime')(1) == -1;
endfunction

function diagram = realize_block (diagram, id)
  % Recompute one block's Octave Blocks fields from its Simulink parameters.
  block = diagram.blocks(id);
  meta = block_meta (block);
  if (isempty (meta)), return; endif
  if (strcmp (meta_kind (meta), 'SubSystem'))
    if (isfield (meta.Params, 'SystemSampleTime')), atomic_clock (meta); endif
    return;
  endif
  block.simulink = meta;
  if (ob_r2026b () && any (strcmp (meta_kind (meta), {'PIDController', 'PIDController2DOF'})) ...
      && strcmpi (meta.Params.TimeDomain, 'Discrete-time') ...
      && ! isscalar (evaluate (meta.Params.SampleTime, meta_kind (meta), 'SampleTime')))
    error ('ob_simulink:InvalidParameter', 'SampleTime of the discrete PID Controller %s must be a scalar, without an offset', block.name);
  endif
  [type, value, extra] = realize (meta, block.name);
  if (isfield (extra, 'continuous_step')), block.simulink.ContinuousStep = extra.continuous_step; endif
  if (isfield (extra, 'workspace_rate')), block.simulink.WorkspaceRate = extra.workspace_rate; endif
  if (isfield (extra, 'transfer_rate')), block.simulink.TransferRate = extra.transfer_rate; endif
  if (isfield (extra, 'pulse_times')), block.simulink.PulseTimes = extra.pulse_times; endif
  if (isfield (extra, 'switch_keys')), block.simulink.SwitchKeys = extra.switch_keys; endif
  if (isfield (extra, 'route_spec')), block.simulink.RouteSpec = extra.route_spec; endif
  if (isfield (extra, 'for_each')), block.simulink.ForEachSpec = extra.for_each; endif
  if (isfield (extra, 'iterator')), block.simulink.IteratorSpec = extra.iterator; endif
  if (isfield (extra, 'inherit_state')), block.simulink.InheritState = extra.inherit_state; endif
  if (ob_r2026b () && has_input_clock (block.simulink)), block.simulink.InheritInput = true;
  elseif (isfield (block.simulink, 'InheritInput')), block.simulink = rmfield (block.simulink, 'InheritInput'); endif
  block.type = type; block.value = value;
  if (strcmp (type, 'Function'))
    % Octave Blocks keys Function blocks by name; keep the display name in
    % the metadata and use the function name for execution.
    if (! isfield (block.simulink, 'DisplayName')), block.simulink.DisplayName = block.name; endif
    if (! any (exist (extra.name) == [2 3 5]))
      error ('ob_simulink:InvalidParameter', 'ob_simulink: %s function ''%s'' is not on the Octave path', meta.BlockType, extra.name);
    endif
    block.name = extra.name;
  elseif (isfield (block.simulink, 'DisplayName'))
    block.name = block.simulink.DisplayName;
    block.simulink = rmfield (block.simulink, 'DisplayName');
  endif
  diagram.blocks(id) = block;
  rate = [0 0];
  if (isfield (extra, 'rate')), rate = extra.rate; endif
  if (any (rate) || isfield (diagram, 'sample_times'))
    if (! isfield (diagram, 'sample_times')), diagram.sample_times = zeros (numel (diagram.blocks), 2); endif
    diagram.sample_times(id, :) = rate;
  endif
  % Drop wires to ports that no longer exist.
  [inputs, outputs] = ob_block_ports (diagram.blocks(id));
  if (! isempty (diagram.edges))
    edges = ob_edges (diagram);
    stale = (edges(:, 3) == id & edges(:, 4) > inputs) | (edges(:, 1) == id & edges(:, 2) > outputs);
    if (any (stale)), edges(stale, :) = []; diagram.edges = edges; endif
  endif
endfunction

function model = realize_entry (entry, strict = true, resolve_clocks = true, bind_inputs = false)
  model = realize_model (entry.model, strict, true, resolve_clocks, entry.params);
  % Analysis and state queries also need the actual number of FIR delays.
  % Simulation and compiled-port queries bind workspace signals first.
  if (resolve_clocks && ! bind_inputs && ob_r2026b () && (has_pending_fir (model) || has_held_widths (model)))
    try
      if (strict && has_for_each (model) && ! isfield (model, 'inputs'))
        % A root Inport without data counts as a scalar.
        model.inputs = scalar_inports (model, {});
        model = rmfield (ob_expand_initial_outputs (model, [], true), 'inputs');
      else
        model = ob_expand_initial_outputs (model, [], true);
      endif
    catch err
      if (strict || ! has_for_each (model)), rethrow (err); endif    % still being wired
    end_try_catch
    check_fir_dimensions (model);
  elseif (resolve_clocks && ! bind_inputs && has_conditions (model))
    try
      model = ob_expand_initial_outputs (model, [], true);
    catch err
      if (strict), rethrow (err); endif       % still being wired
    end_try_catch
  endif
endfunction

function inputs = scalar_inports (model, inputs)
  % Give the In1 blocks among the root inputs a zero signal unless they
  % have data. The width of a From Workspace block stays open.
  for id = find (strcmp ({model.blocks.type}, 'Inport'))
    k = model.blocks(id).value;
    if (is_call_kind (model.blocks(id), {'FromWorkspace'})), continue; endif
    if (k > numel (inputs) || isempty (inputs{k})), inputs{k} = ob_input_signal (0, 0, [1 1]); endif
  endfor
endfunction

function yes = has_for_each (model)
  yes = for_each_block (model) > 0;
  if (yes), return; endif
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    if (has_for_each (model.blocks(id).value)), yes = true; return; endif
  endfor
endfunction

function yes = has_conditions (model)
  % If and Switch Case inputs are checked and selected by their width.
  yes = false;
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    body = model.blocks(id).value;
    if (isfield (body, 'scalar_inputs') || has_conditions (body))
      yes = true;
      return;
    endif
  endfor
endfunction

function yes = is_wide_input (signal)
  yes = isstruct (signal) && ((isfield (signal, 'shape') && prod (signal.shape) > 1) ...
                              || (isfield (signal, 'values') && columns (signal.values) > 1));
endfunction

function yes = has_held_widths (model)
  % The branches of a Merge, and a subsystem that starts after an offset,
  % need their output widths before they first run.
  yes = for_each_block (model) > 0;
  if (yes), return; endif
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    meta = block_meta (model.blocks(id));
    if ((! isempty (meta) && strcmp (meta_kind (meta), 'Merge')) || is_atomic_block (model.blocks(id)) || has_held_widths (model.blocks(id).value))
      yes = true;
      return;
    endif
  endfor
endfunction

function yes = has_pending_fir (model)
  yes = false;
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    body = model.blocks(id).value;
    if (isfield (body, 'fir_spec') || has_pending_fir (body))
      yes = true;
      return;
    endif
  endfor
endfunction

function check_fir_dimensions (model)
  if (has_pending_fir (model))
    error ('ob_simulink:RoutingShape', 'Cannot resolve Discrete FIR Filter input dimensions');
  endif
endfunction

function [model, needs_clock, solver_clock] = realize_model (model, strict = true, root = true, resolve_clocks = true, params = [])
  % SOLVER_CLOCK: inherited states follow the steps of a variable-step solver
  % because the model has no periodic clock.
  needs_clock = solver_clock = major_clock = false;
  if (isfield (model,'simulink_ports'))
    for port = model.simulink_ports
      if (is_function_call (struct ('simulink_ports', port))), check_function_port (port, numel (model.simulink_ports)); endif
    endfor
  endif
  % Re-evaluate every Simulink parameter (workspace variables may change).
  for id = 1:numel (model.blocks)
    meta = block_meta (model.blocks(id));
    if (strcmp (model.blocks(id).type, 'Subsystem') && (isempty (meta) || strcmp (meta_kind (meta), 'SubSystem')))
      action = is_action (model.blocks(id).value);
      called = [];
      if (strict && resolve_clocks && for_each_block (model.blocks(id).value))
        check_for_each (model.blocks(id).value, model.blocks(id).name);
      endif
      if (is_function_call (model.blocks(id).value))
        action = true;
        called = model.blocks(id).value.simulink_ports;
        if (strict && resolve_clocks), check_called_body (model.blocks(id).value, model.blocks(id).name); endif
      elseif (isfield (meta, 'FunctionCall'))
        model.blocks(id).simulink = rmfield (model.blocks(id).simulink, 'FunctionCall');
      endif
      [model.blocks(id).value, child_clock] = realize_model (model.blocks(id).value, strict, false, resolve_clocks, params);
      needs_clock |= child_clock;
      if (action)
        % The controlling block supplies the clock (assign_action_rates).
        % A saved model carries the rate of its last run.
        model.blocks(id).simulink.ActionRate = [NaN NaN];
        if (isfield (meta, 'Idle')), model.blocks(id).simulink = rmfield (model.blocks(id).simulink, 'Idle'); endif
        if (isempty (called))
          model.blocks(id).value.execution.control = 'sampled';
        else
          model.blocks(id).simulink.FunctionCall = struct ('Name', called.name, 'Params', called.Params, 'Caller', 0, 'Order', 0);
          model.blocks(id).value.execution = called_execution (model.blocks(id).value);
        endif
        if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), model.sample_times(id,:) = 0; endif
      elseif (isfield (meta, 'ActionRate'))
        model.blocks(id).simulink = rmfield (model.blocks(id).simulink, 'ActionRate');
      endif
    elseif (! isempty (meta))
      model = realize_block (model, id);
      if (strcmp (meta_kind (meta), 'Step') && ob_r2026b () && ! continuous_step_source (model.blocks(id)))
        needs_clock = true;
        model.blocks(id).simulink.ContinuousInputStep = 0;
        model.blocks(id).simulink.ConstantInputRate = [0 0];
      endif
      if (ob_r2026b () && any (strcmp (meta_kind (meta), {'DiscreteIntegrator','UnitDelay','Delay','DiscreteFir'})))
        % A positive-length delay driven by continuous data samples at
        % the model base rate, independently of requested output times.
        needs_clock |= model.blocks(id).simulink.InheritState;
        model.blocks(id).simulink.ContinuousInputStep = 0;
        model.blocks(id).simulink.ConstantInputRate = [0 0];
      elseif (ob_r2026b () && isfield (model.blocks(id).simulink, 'InheritState'))
        % A Zero-Order Hold of a constant is constant.
        fields = {'ContinuousInputStep', 'ConstantInputRate'};
        inherited = model.blocks(id).simulink.InheritState;
        needs_clock |= inherited;
        if (inherited), model.blocks(id).simulink.ContinuousInputStep = 0; fields(1) = []; endif
        if (inherited && ! strcmp (meta_kind (meta), 'ZeroOrderHold'))
          model.blocks(id).simulink.ConstantInputRate = [0 0]; fields(1) = [];
        endif
        model.blocks(id).simulink = rmfield (model.blocks(id).simulink, intersect (fields, fieldnames (model.blocks(id).simulink)));
      elseif (isfield (model.blocks(id).simulink, 'InheritInput') && ! any (strcmp (meta_kind (meta), {'Relay', 'Backlash', 'RateLimiter'})))
        % A Relay, Backlash or Rate Limiter of continuous data stays continuous.
        needs_clock = true;
        model.blocks(id).simulink.ContinuousInputStep = 0;
        model.blocks(id).simulink.ConstantInputRate = [0 0];
      elseif (ob_r2026b () && strcmp (meta_kind (meta), 'RateLimiter'))
        needs_clock = true;
        model.blocks(id).simulink.ConstantRate = [0 0];    % see clock_limiter
      elseif (strcmp (meta_kind (meta), 'FunctionCallGenerator'))
        % An inherited caller of continuous data runs at the base rate.
        inherited = evaluate (meta.Params.SampleTime, 'FunctionCallGenerator', 'SampleTime')(1) <= 0;
        needs_clock |= inherited;
        model.blocks(id).simulink.ContinuousInputStep = 0;
        model.blocks(id).simulink.ConstantInputRate = [0 0];
      endif
    endif
  endfor
  if (strict && resolve_clocks && ob_r2026b () && ! isempty (params)), model = open_inputs (model, params.UnconnectedInputMsg); endif
  if (root && resolve_clocks && ob_r2026b ()), model = resolve_buses (model, strict); endif
  if (root && strict && resolve_clocks && ob_r2026b ()), check_integer_use ({model}, []); endif
  if (root && resolve_clocks && ob_r2026b ())
    needs_clock |= has_iterator (model);
    model = link_function_calls (clock_atomic_units (model, strict), strict);
  elseif (root && strict && ! ob_r2026b ()), check_native_units (model); endif
  if (root)
    % From Workspace blocks are root Inports numbered after the In1 ports.
    sources = from_workspace_ids (model);
    count = sum (strcmp ({model.blocks.type}, 'Inport'));
    for k = 1:numel (sources)
      model.blocks(sources(k)).type = 'Inport'; model.blocks(sources(k)).value = count + k;
    endfor
  endif
  if (root && is_function_call (model)), model.execution = called_execution (model); endif
  if (strict && resolve_clocks && ob_r2026b ()), check_reset_outputs (model); endif
  if (root && strict && resolve_clocks && ob_r2026b ()), check_memory_clocks (model); endif
  if (isfield (model, 'simulink_ports'))
    % Only the settings that differ from Simulink's default need a record.
    off = {};
    for port = model.simulink_ports
      if (isfield (port.Params, 'ZeroCross') && ! is_true (port.Params.ZeroCross)), off{end+1} = port.BlockType; endif
    endfor
    if (! isempty (off)), model.simulink_unlocated = off; endif
    model = rmfield (model, 'simulink_ports');
  endif
  if (root && needs_clock && ! isempty (params))
    % Only the fully realized hierarchy includes clocks from later siblings
    % and outer diagrams. Solver substeps do not clock discrete states.
    [config, options] = run_settings (params, model);
    [periods, fastest] = discrete_times (model);
    if (fixed_solver (options.solver))
      step = config(3);
    elseif (! isempty (periods))
      step = common_step (periods);
    else
      solver_clock = true;
      step = (config(2) - config(1)) / 50;
      if (step == 0), step = 1; endif
      step = min (step, options.maxstep);
    endif
    major_clock = ! fixed_solver (options.solver) && (isempty (fastest) || fastest(1) == 0);
    if (fixed_solver (options.solver) && ob_r2026b () && ! isempty (library_blocks (model, '', 'Memory')))
      fastest = [step 0];    % a Memory block runs at every step
    elseif (isempty (fastest) || fastest(1) == 0), fastest = [step 0]; endif
    model = seed_inherited_clocks (model, step, fastest, major_clock);
    if (! fixed_solver (options.solver)), model = remove_call_steps (model); endif
  endif
  if (root && ob_r2026b () && ! isempty (params) && ! isempty (library_blocks (model, '', 'Memory')))
    step = fixed_step (model, params);
    if (! isnan (step)), model = mark_memories (model, step); endif
  endif
  if (resolve_clocks && root)
    if (ob_r2026b ())
      model = assign_action_rates (model, strict);
      resolver = virtual_clock_resolver (model, @common_clock, strict);
      % Read the clocks of a body without the states that will follow them.
      free = virtual_clock_resolver (free_constant_states (model), @common_clock);
      [model, seeded] = seed_enabled_states (model, resolver, free);
      if (seeded), resolver = virtual_clock_resolver (model, @common_clock, strict); endif
      [model, settled] = settle_clocks (model, resolver, strict, major_clock);
      if (settled), resolver = virtual_clock_resolver (model, @common_clock, strict); endif
      model = inherit_state_rates (model, resolver, strict);
    endif
    model = resolve_hierarchy_rates (model, strict);
    if (ob_r2026b ())
      resolver = virtual_clock_resolver (model, @common_clock);
      step = fixed_step (model, params);
      fixed = ! isnan (step);
      if (! isempty (params) && has_major_steps (model))
        model = settle_major_steps (model, step, run_settings (params, model)(1), ob_has_continuous (model), strict, '');
      endif
      model = resolve_merges (model, strict, resolver, step);
      if (ob_has_continuous (model)), step = NaN; endif
      model = hold_enabled_outputs (model, resolver, step);
      model = inherit_call_clocks (sample_resets (model, resolver));
      if (fixed), model = single_resets (model); endif
    endif
  endif
  model = conditional_outputs (model, strict);
endfunction

function model = open_inputs (model, choice)
  % Simulink reads an open input as zero, like a Ground block, and reports
  % it as UnconnectedInputMsg says. A conditional subsystem with an open
  % control port therefore never runs, and a resettable one never resets.
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    % An open function-call wire has no signal to replace.
    if (is_call_kind (block, {'FunctionCallSplit'})), continue; endif
    [count, ~, minimum] = ob_block_ports (block);
    if (isinf (count)), count = minimum; endif
    body = strcmp (block.type, 'Subsystem') && ! is_masked (block);
    data = count;
    if (body), data = sum (strcmp ({block.value.blocks.type}, 'Inport')); endif
    for port = 1:count
      edges = ob_edges (model);
      into = edges(:,3) == id & edges(:,4) == port;
      control = port > data;
      grounded = false;
      if (any (into))
        % A Ground block on these inputs means the same as no line.
        if (! (is_call_kind (block, {'Merge'}) || (control && is_called_block (block))) ...
            || ! is_call_kind (model.blocks(edges(find (into, 1),1)), {'Ground'}))
          continue;
        endif
        grounded = true;
        model.edges = edges(! into,:);
      endif
      % Simulink does not report an open action port.
      if (! grounded && ! (control && is_action_block (block) && ! is_called_block (block)))
        report_open_input (block, port, port - data, choice);
      endif
      if (is_call_kind (block, {'Merge'}))
        [model, source] = add_idle_branch (model, id);
      else
        [model, source] = add_hidden (model, 'Constant', 0, sprintf ('Open input %d of %s', port, block.name));
        model.blocks(source).simulink.OpenInput = true;
      endif
      model.edges = [ob_edges(model); source 1 id port];
      if (control && is_action_block (block)), model.blocks(id).simulink.Idle = true; endif
    endfor
  endfor
endfunction

function [model, id] = add_hidden (model, type, value, name)
  id = numel (model.blocks) + 1;
  model.blocks(id).type = type;
  model.blocks(id).value = value;
  model.blocks(id).name = name;
  model.blocks(id).x = 0;
  model.blocks(id).y = 0;
  model.blocks(id).simulink = hidden_meta ();
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), model.sample_times(id,2) = 0; endif
endfunction

function [model, id] = add_idle_branch (model, merge)
  % An open Merge input never supplies the merged value, like a branch
  % that never runs. It takes the kind of the wired branches.
  body = ob_builder_block ();
  body = ob_builder_block (body, 'Constant', 0, 'Zero', .3, .5);
  body = ob_builder_block (body, 'Outport', 1, 'y', .9, .5, 1);
  body.execution = struct ('mode', 'enabled', 'states', 'held', 'outputs', 'held', ...
                           'initial_outputs', {{0}}, 'control', 'sampled');
  [model, off] = add_hidden (model, 'Constant', 0, 'Open branch control');
  [model, id] = add_hidden (model, 'Subsystem', body, 'Open branch');
  model.blocks(id).simulink = struct ('BlockType', 'SubSystem', 'MaskType', '', 'Kind', 'SubSystem', ...
                                      'Params', struct (), 'Hidden', true);
  edges = ob_edges (model);
  for source = edges(edges(:,3) == merge,1)'
    if (! is_action_block (model.blocks(source)) || is_called_block (model.blocks(source))), continue; endif
    model.blocks(id).simulink.ActionRate = [NaN NaN];
    model.blocks(id).simulink.Idle = true;
  endfor
  model.edges = [edges; off 1 id 1];
endfunction

function report_open_input (block, port, control, choice)
  if (strcmp (choice, 'none')), return; endif
  name = sprintf ('Input port %d', port);
  if (control > 0)
    mode = ob_execution_mode (block.value);
    name = 'The Trigger port';
    if (ob_is_resettable_mode (mode)), name = 'The Reset port';
    elseif (! is_called_block (block) && control == 1 && (strcmp (mode, 'enabled') || ob_is_combined_mode (mode))), name = 'The Enable port'; endif
  endif
  text = sprintf ('%s of %s is not connected', name, block.name);
  if (strcmp (choice, 'error')), error ('ob_simulink:InputNotConnected', '%s', text); endif
  warning ('ob_simulink:InputNotConnected', '%s; it reads zero', text);
endfunction

function yes = is_idle_block (block)
  % An action or function-call subsystem whose control port is open.
  yes = isfield (block, 'simulink') && isstruct (block.simulink) && isfield (block.simulink, 'Idle');
endfunction

function yes = follows_steps (meta)
  % A Memory block that does not take the clock of its input.
  yes = ! isempty (meta) && strcmp (meta_kind (meta), 'Memory') ...
        && ! (isfield (meta.Params, 'InheritSampleTime') && is_true (meta.Params.InheritSampleTime));
endfunction

function check_memory_clocks (model, label = '', clocked = false)
  % Bodies that run at a trigger or at their own period do not see every
  % step, which a Memory block needs.
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    name = [label block.name];
    if (clocked && follows_steps (block_meta (block)))
      error ('ob_simulink:ActionSampleTime', 'Memory block %s in a triggered or periodic subsystem needs InheritSampleTime on', name);
    endif
    if (! strcmp (block.type, 'Subsystem') || is_masked (block)), continue; endif
    mode = ob_execution_mode (block.value);
    meta = block_meta (block);
    inner = clocked || ob_is_combined_mode (mode) || any (strcmp (mode, {'rising', 'falling', 'either'})) ...
            || (! isempty (meta) && isfield (meta.Params, 'TreatAsAtomicUnit') && is_true (meta.Params.TreatAsAtomicUnit) ...
                && atomic_clock (meta) > 0);
    check_memory_clocks (block.value, [name '/'], inner);
  endfor
endfunction

function check_reset_outputs (model)
  % An output that resets needs an InitialOutput to reset to.
  mode = ob_execution_mode (model);
  if (! (strcmp (mode, 'enabled') || ob_is_combined_mode (mode) || is_function_call (model))), return; endif
  for id = find (strcmp ({model.blocks.type}, 'Outport'))
    meta = block_meta (model.blocks(id));
    if (isempty (meta) || ! all (isfield (meta.Params, {'OutputWhenDisabled', 'InitialOutput'}))), continue; endif
    if (strcmp (meta.Params.OutputWhenDisabled, 'reset') && strcmp (strtrim (as_text (meta.Params.InitialOutput)), '[]'))
      error ('ob_simulink:InvalidParameter', ...
             'Outport %s resets when disabled, so it needs an InitialOutput; set one or use held', model.blocks(id).name);
    endif
  endfor
endfunction

function value = initial_source (diagrams, owners, id, port, start = [])
  % The value that an Outport with InitialOutput [] shows before its
  % subsystem first runs: the constant, or the initial output of a
  % conditional subsystem or Merge, that reaches input PORT of block ID in
  % DIAGRAMS{end} through virtual blocks only. [] when there is none, or
  % when the constant has its first hit after START.
  value = [];
  model = diagrams{end};
  edges = ob_edges (model);
  into = find (edges(:,3) == id & edges(:,4) == port, 1);
  if (isempty (into)), return; endif
  id = edges(into,1);
  port = edges(into,2);
  block = model.blocks(id);
  meta = block_meta (block);
  kind = '';
  if (! isempty (meta)), kind = meta_kind (meta); endif
  switch (block.type)
    case 'Constant'
      if (! strcmp (kind, 'FunctionCallGenerator')), value = double (block.value); endif
    case 'From'
      for level = numel (diagrams):-1:1
        blocks = diagrams{level}.blocks;
        for source = find (strcmp ({blocks.type}, 'Goto'))
          if (! isequal (blocks(source).value, block.value)), continue; endif
          value = initial_source (diagrams(1:level), owners(1:level-1), source, 1, start);
          return;
        endfor
      endfor
    case 'Inport'
      if (! isempty (owners)), value = initial_source (diagrams(1:end-1), owners(1:end-1), owners(end), block.value, start); endif
    case 'Subsystem'
      if (any (strcmp (kind, {'', 'SubSystem'})))
        mode = ob_execution_mode (block.value);
        if (strcmp (mode, 'virtual'))
          for out = find (strcmp ({block.value.blocks.type}, 'Outport'))
            if (! isequal (block.value.blocks(out).value, port)), continue; endif
            value = initial_source ([diagrams {block.value}], [owners id], out, 1, start);
          endfor
        elseif (! ob_is_resettable_mode (mode))
          value = ob_execution_options (block.value, false).initial_outputs{port};
        endif
      elseif (strcmp (kind, 'Constant'))
        rate = state_clock (block.value);
        if (! isempty (start) && ! isempty (rate) && clock_phase (rate, start) > 0), return; endif
        [~, value] = realize (meta, '', true);    % with a sample time
        value = double (value);
      elseif (strcmp (kind, 'Merge'))
        value = 0;
        if (! strcmp (strtrim (meta.Params.InitialOutput), '[]')), value = evaluate (meta.Params.InitialOutput, 'Merge', 'InitialOutput'); endif
      elseif (strcmp (kind, 'Mux'))
        for k = 1:ob_block_ports (block)
          part = initial_source (diagrams, owners, id, k, start);
          if (isempty (part)), value = []; return; endif
          value = [value; part(:)];
        endfor
      elseif (any (strcmp (kind, {'Demux', 'Selector'})))
        whole = initial_source (diagrams, owners, id, 1, start);
        if (isempty (whole)), return; endif
        if (strcmp (kind, 'Demux')), value = whole(demux_elements (block.simulink.RouteSpec, numel (whole), port));
        elseif (isfield (block.value, 'signal_spec')), value = selected_elements (block.value.signal_spec, whole); endif
        value = value(:);
      endif
  endswitch
endfunction

function value = selected_elements (spec, whole)
  % What a Selector with fixed indices takes from the vector WHOLE.
  value = [];
  if (numel (spec.options) > 1 || spec.ports > 0 || ! any (size (whole) == 1)), return; endif
  value = whole(:);
  if (strcmp (spec.options{1}, 'vector')), value = value(spec.indices{1}); endif
endfunction

function elements = demux_elements (spec, width, port)
  % The elements of a WIDTH vector at output PORT; see resolve_route.
  if (isscalar (spec)), spec = -ones (1, spec); endif
  open = find (spec == -1);
  n = numel (open);
  available = width - sum (spec(spec > 0));
  if (n > 0), spec(open) = floor (available / n) + ((1:n) <= mod (available, n)); endif
  if (any (spec < 1) || sum (spec) != width)
    error ('ob_simulink:DemuxWidth', 'A Demux cannot split width %d', width);
  endif
  elements = sum (spec(1:port-1)) + (1:spec(port));
endfunction

function meta = subsystem_params (meta)
  % Subsystems from native mode or older files have no atomic settings.
  if (ob_r2026b () && strcmp (meta_kind (meta), 'SubSystem') && ! isfield (meta.Params, 'TreatAsAtomicUnit'))
    meta.Params.TreatAsAtomicUnit = 'off';
    meta.Params.SystemSampleTime = '-1';
    if (isfield (meta.Params, 'Mode') && strcmp (meta.Params.Mode, 'atomic')), meta.Params.TreatAsAtomicUnit = 'on'; endif
  endif
endfunction

function model = clock_atomic_units (model, strict = true)
  % An atomic subsystem without its own sample time gives the same signals
  % as a virtual one. SystemSampleTime makes it run as one unit at that
  % clock: an enabled subsystem whose control is always on.
  units = zeros (0, 3);
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    meta = block_meta (model.blocks(id));
    if (! isempty (meta) && ! strcmp (meta_kind (meta), 'SubSystem')), continue; endif
    if (iterator_block (model.blocks(id).value))
      model = run_iterator (model, id, strict);
      continue;
    endif
    model.blocks(id).value = clock_atomic_units (model.blocks(id).value, strict);
    if (isempty (meta) || ! isfield (meta.Params, 'TreatAsAtomicUnit') ...
        || ! is_true (meta.Params.TreatAsAtomicUnit))
      continue;
    endif
    [period, offset] = atomic_clock (meta);
    if (period == 0), continue; endif
    if (! strcmp (ob_execution_mode (model.blocks(id).value), 'virtual'))
      error ('ob_simulink:UnsupportedFeature', 'SystemSampleTime of the conditional subsystem %s is not supported', ...
             model.blocks(id).name);
    endif
    units(end+1,:) = [id period offset];
  endfor
  if (isempty (units)), return; endif
  last = numel (model.blocks) + 1;
  model.blocks(last).type = 'Constant';
  model.blocks(last).value = 1;
  model.blocks(last).name = 'Atomic subsystem control';
  model.blocks(last).x = 0;
  model.blocks(last).y = 0;
  model.blocks(last).simulink = hidden_meta ();
  edges = ob_edges (model);
  if (! isfield (model, 'sample_times') || isempty (model.sample_times)), model.sample_times = zeros (last - 1, 2); endif
  model.sample_times(last,:) = 0;
  for unit = units'
    id = unit(1);
    body = model.blocks(id).value;
    types = {body.blocks.type};
    body.execution = struct ('mode', 'enabled', 'states', 'held', 'outputs', 'held', ...
                             'initial_outputs', {repmat({0}, 1, sum (strcmp (types, 'Outport')))}, 'control', 'sampled');
    model.blocks(id).value = body;
    model.blocks(id).simulink.ActionRate = unit(2:3)';
    model.blocks(id).simulink.AtomicUnit = true;
    model.sample_times(id,:) = unit(2:3)';
    edges(end+1,:) = [last, 1, id, sum(strcmp (types, 'Inport')) + 1];
  endfor
  model.edges = edges;
endfunction

function model = run_iterator (model, id, strict)
  % An iterator subsystem runs as one unit, with all iterations at one
  % instant, by default at the common clock of its inputs.
  block = model.blocks(id);
  try
    model = ground_inputs (model, id);
    [body, source] = prepare_iterator (model, id, block.name);
    [period, offset] = atomic_clock (subsystem_params (block_meta (block)));
    unit = ob_unroll_iterator (body, loop_delay ());
  catch err
    if (strict), rethrow (err); endif    % still being wired
    return;
  end_try_catch
  unit.repeated.template = block.value;
  outputs = body.blocks(strcmp ({body.blocks.type}, 'Outport'));
  initial = repmat ({0}, 1, numel (outputs));
  for k = 1:numel (outputs)
    if (isfield (outputs(k).simulink, 'InitialValue')), initial{outputs(k).value} = outputs(k).simulink.InitialValue; endif
  endfor
  unit.execution = struct ('mode', 'enabled', 'states', 'held', 'outputs', 'held', 'initial_outputs', {initial}, 'control', 'sampled');
  spec = body.blocks(iterator_block (body)).simulink.IteratorSpec;
  if (isempty (source) || spec.count == 0)
    [model, control] = add_hidden (model, 'Constant', double (spec.always), 'Iterator control');
  else
    % Any nonzero initial condition starts the loop.
    [model, control] = add_hidden (model, 'Function', [], 'abs');
    model.blocks(control).simulink.Condition = spec.name;
    model.edges = [ob_edges(model); source control 1];
  endif
  model.blocks(id).value = unit;
  model.blocks(id).simulink.AtomicUnit = true;
  model.blocks(id).simulink.ActionRate = [period offset];
  if (period == 0)
    model.blocks(id).simulink.ActionRate = [NaN NaN];    % see update_action_rates
    model.blocks(id).simulink.InputClock = true;
  endif
  if (! isfield (model, 'sample_times') || isempty (model.sample_times)), model.sample_times = zeros (numel (model.blocks), 2); endif
  model.sample_times(id,:) = [period offset];
  model.edges = [ob_edges(model); control, 1, id, sum(strcmp ({body.blocks.type}, 'Inport')) + 1];
endfunction

function delay = loop_delay ()
  % A Unit Delay that inherits its clock.
  delay = leaf ('Constant', 0, 'State', .5, .5);
  delay.simulink = library_block ('simulink/Discrete/Unit Delay');
  delay = realize_block (struct ('blocks', delay, 'edges', zeros (0, 4)), 1).blocks(1);
  delay.simulink.ContinuousInputStep = 0;
  delay.simulink.ConstantInputRate = [0 0];
endfunction

function yes = has_iterator (model)
  yes = iterator_block (model) > 0;
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    yes = yes || has_iterator (model.blocks(id).value);
  endfor
endfunction

function [period, offset] = atomic_clock (meta)
  [period, offset] = discrete_rate (evaluate (meta.Params.SystemSampleTime, 'SubSystem', 'SystemSampleTime'));
  if (! isfinite (period)), error ('ob_simulink:InvalidParameter', 'ob_simulink: SystemSampleTime must be finite'); endif
endfunction

function check_native_units (model)
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    meta = block_meta (model.blocks(id));
    if (! isempty (meta) && ! strcmp (meta_kind (meta), 'SubSystem')), continue; endif
    if (! isempty (meta) && isfield (meta.Params, 'TreatAsAtomicUnit') && is_true (meta.Params.TreatAsAtomicUnit) ...
        && atomic_clock (meta) > 0)
      error ('ob_simulink:UnsupportedFeature', 'SystemSampleTime of %s needs ob_simulink (''compatibility'', ''R2026b'')', ...
             model.blocks(id).name);
    endif
    check_native_units (model.blocks(id).value);
  endfor
endfunction

function meta = hidden_meta ()
  % Marks blocks that exist only in the executable copy of a model.
  meta = struct ('BlockType', 'Hidden', 'MaskType', '', 'Kind', 'Hidden', 'Params', struct ());
endfunction

function yes = has_activation (model)
  % Action and function-call subsystems and Merge blocks have connection
  % rules that the native runtime does not check, and a For Each block, an
  % unresolved bus or a block that waits for its clock has no meaning to it.
  yes = has_for_each (model);
  if (yes), return; endif
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    block = model.blocks(id);
    yes = is_action_block (block) || is_call_kind (block, {'If', 'SwitchCase', 'Merge', 'FunctionCallSplit', 'ForIterator', 'WhileIterator', ...
                                                              'BusCreator', 'BusSelector'}) ...
          || waits_for_clock (block) || (! is_masked (block) && has_activation (block.value));
    if (yes), return; endif
  endfor
endfunction

function model = block_execution (model, reason)
  % A hidden block without its input makes every runtime reject the model.
  last = numel (model.blocks) + 1;
  model.blocks(last).type = 'Scope';
  model.blocks(last).value = [];
  model.blocks(last).name = ['Cannot run: ' regexprep(reason, '\s+', ' ')];
  model.blocks(last).x = 0;
  model.blocks(last).y = 0;
  model.blocks(last).simulink = hidden_meta ();
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), model.sample_times(last,:) = 0; endif
endfunction

function model = remove_hidden (model)
  % The editor can add blocks after the hidden ones, so find them by mark.
  if (! isfield (model.blocks, 'simulink')), return; endif
  keep = ! cellfun (@(meta) isstruct (meta) && (isfield (meta, 'Hidden') || (isfield (meta, 'Kind') && strcmp (meta.Kind, 'Hidden'))), ...
                    {model.blocks.simulink});
  if (all (keep)), return; endif
  edges = ob_edges (model);
  edges = edges(keep(edges(:,1)) & keep(edges(:,3)),:);
  number = cumsum (keep);
  edges(:,1) = number(edges(:,1));
  edges(:,3) = number(edges(:,3));
  model.edges = edges;
  model.blocks = model.blocks(keep);
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), model.sample_times = model.sample_times(keep,:); endif
endfunction

function model = restore_atomic_units (model)
  % Undo clock_atomic_units in a loaded diagram.
  model = remove_hidden (model);
  for id = 1:numel (model.blocks)
    if (! is_atomic_block (model.blocks(id))), continue; endif
    body = model.blocks(id).value;
    body.execution = struct ('mode', 'virtual');
    model.blocks(id).value = body;
    model.blocks(id).simulink = rmfield (model.blocks(id).simulink, {'ActionRate', 'AtomicUnit'});
    if (isfield (model.blocks(id).simulink, 'InputClock')), model.blocks(id).simulink = rmfield (model.blocks(id).simulink, 'InputClock'); endif
    model.sample_times(id,:) = 0;
    edges = ob_edges (model);
    model.edges = edges(edges(:,3) != id | edges(:,4) <= sum (strcmp ({body.blocks.type}, 'Inport')),:);
  endfor
endfunction

function yes = is_atomic_block (block)
  yes = isfield (block, 'simulink') && isstruct (block.simulink) && isfield (block.simulink, 'AtomicUnit');
endfunction

function check_function_port (port, count)
  % The supported form of a function-call Trigger port.
  if (! ob_r2026b ())
    error ('ob_simulink:UnsupportedFeature', 'Function-Call Subsystems need ob_simulink (''compatibility'', ''R2026b'')');
  elseif (count > 1)
    error ('ob_simulink:UnsupportedFeature', 'A function-call Trigger port cannot be combined with other control ports');
  elseif (isfield (port.Params, 'SampleTimeType') && ! strcmpi (port.Params.SampleTimeType, 'triggered'))
    error ('ob_simulink:UnsupportedFeature', 'A function-call Trigger port supports SampleTimeType triggered only');
  endif
endfunction

function check_generator (params, timing, iterations)
  if (is_true (params.ShowEnablePort))
    error ('ob_simulink:UnsupportedFeature', 'Function-Call Generator does not support ShowEnablePort');
  elseif (! isnumeric (iterations) || isempty (iterations) || ! isreal (iterations) ...
          || any (iterations(:) < 1 | iterations(:) != fix (iterations(:)) | ! isfinite (iterations(:))))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Function-Call Generator NumberOfIterations must be a positive integer');
  elseif (! isscalar (iterations))
    error ('ob_simulink:UnsupportedFeature', 'Function-Call Generator supports one NumberOfIterations value only');
  endif
  if (any (! isfinite (discrete_rate (timing))))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Function-Call Generator SampleTime must be finite');
  endif
endfunction

function body = call_split (count)
  % Every output carries the generator's control. The call order is only a
  % property of the wiring (see link_function_calls and check_call_loops).
  body = ob_builder_block ();
  body = ob_builder_block (body, 'Inport', 1, 'u', .1, .5);
  for k = 1:count
    body = ob_builder_block (body, 'Outport', k, sprintf ('y%d', k), .9, 1 - k / (count + 1), 1);
  endfor
endfunction

function execution = called_execution (body)
  % Function calls reach the body through its sample time, so its control
  % is always on. States keep their values between calls: only an enabled
  % caller, which is not supported, can restart them.
  execution = struct ('mode', 'enabled', 'states', 'held', 'outputs', 'held', ...
                      'initial_outputs', {ob_execution_options(body, false).initial_outputs}, 'control', 'sampled');
endfunction

function yes = is_function_call (child)
  yes = false;
  if (! isfield (child, 'simulink_ports')), return; endif
  for port = reshape (child.simulink_ports, 1, [])
    yes = yes || (strcmp (port.BlockType, 'TriggerPort') && strcmpi (port.Params.TriggerType, 'function-call'));
  endfor
endfunction

function yes = is_called_block (block)
  % The realized form of is_function_call.
  yes = isfield (block, 'simulink') && isstruct (block.simulink) && isfield (block.simulink, 'FunctionCall');
endfunction

function yes = is_call_kind (block, kinds)
  yes = isfield (block, 'simulink') && isstruct (block.simulink) && isfield (block.simulink, 'Kind') ...
        && any (strcmp (block.simulink.Kind, kinds));
endfunction

function model = remove_call_steps (model)
  % A variable-step solver has no base rate for an inherited caller.
  for id = 1:numel (model.blocks)
    if (is_call_kind (model.blocks(id), {'FunctionCallGenerator'}))
      model.blocks(id).simulink.ContinuousInputStep = 0;
    elseif (strcmp (model.blocks(id).type, 'Subsystem') && ! is_masked (model.blocks(id)))
      model.blocks(id).value = remove_call_steps (model.blocks(id).value);
    endif
  endfor
endfunction

function model = link_function_calls (model, strict, context = 'virtual')
  % Follow the wires from each Function-Call Generator through its splits,
  % in call order, and give the called subsystems an explicit clock.
  edges = ob_edges (model);
  linked = false (1, numel (model.blocks));
  model = mark_called_integrators (model, strcmp (context, 'called'));
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    if (strcmp (block.type, 'Subsystem') && ! is_masked (block))
      model.blocks(id).value = link_function_calls (block.value, strict, call_context (block, context));
    elseif (is_call_kind (block, {'FunctionCallGenerator'}))
      timing = evaluate (block.simulink.Params.SampleTime, 'FunctionCallGenerator', 'SampleTime');
      if (strict), check_call_context (block, timing, context); endif
      targets = called_by (model, edges, id, strict);
      [period, offset] = discrete_rate (timing);
      model.blocks(id).simulink.CallRate = [NaN NaN];
      for k = 1:numel (targets)
        target = targets(k);
        linked(target) = true;
        if (! is_called_block (model.blocks(target)))
          model.blocks(target).simulink.CallRate = [NaN NaN];
          model.blocks(target).simulink.Caller = id;
          continue;
        endif
        model.blocks(target).simulink.FunctionCall.Caller = id;
        model.blocks(target).simulink.FunctionCall.Order = k;
        params = model.blocks(target).simulink.Params;
        if (strict && isfield (params, 'SystemSampleTime') ...
            && discrete_rate (evaluate (params.SystemSampleTime, 'SubSystem', 'SystemSampleTime')) > 0)
          error ('ob_simulink:UnsupportedFeature', 'SystemSampleTime of function-call subsystem %s must be -1', model.blocks(target).name);
        endif
        if (strict && strcmp (context, 'enabled') && uses_elapsed_time (model.blocks(target)))
          error ('ob_simulink:UnsupportedFeature', ...
                 '%s needs the time between its calls; this is not supported when an enabled subsystem can stop Function-Call Generator %s', ...
                 model.blocks(target).name, block.name);
        endif
        if (strict && evaluate (block.simulink.Params.NumberOfIterations, 'FunctionCallGenerator', 'NumberOfIterations') > 1 ...
            && ! repeatable (model.blocks(target).value))
          error ('ob_simulink:UnsupportedFeature', ...
                 'Function-Call Generator %s calls %s more than once in a step; this needs a body without states or conditional subsystems', ...
                 block.name, model.blocks(target).name);
        endif
      endfor
      if (period > 0), model = set_call_rate (model, id, [period offset]); endif
    endif
  endfor
  if (! strict), return; endif
  for id = find (! linked)
    block = model.blocks(id);
    if (is_idle_block (block)), continue; endif
    % An unwired split gets the normal message about unconnected inputs.
    if (! (is_called_block (block) || (is_call_kind (block, {'FunctionCallSplit'}) && any (edges(:,3) == id)))), continue; endif
    error ('ob_simulink:FunctionCallConnection', ...
           'Connect the function-call input of %s to a Function-Call Generator or Function-Call Split in the same diagram', block.name);
  endfor
endfunction

function model = mark_called_integrators (model, called)
  if (! isfield (model.blocks, 'simulink')), return; endif
  for id = 1:numel (model.blocks)
    if (! is_call_kind (model.blocks(id), {'DiscreteIntegrator'})), continue; endif
    if (called), model.blocks(id).simulink.Called = true;
    elseif (isfield (model.blocks(id).simulink, 'Called'))
      model.blocks(id).simulink = rmfield (model.blocks(id).simulink, 'Called');
    endif
  endfor
endfunction

function context = call_context (block, context)
  % Where the generators of a subsystem run. The innermost conditional
  % subsystem decides, but the calls can stop anywhere below an enable.
  if (is_called_block (block)), inner = 'called';
  elseif (is_atomic_block (block)), inner = 'atomic';
  elseif (is_action_block (block)), inner = 'unsupported';
  elseif (strcmp (ob_execution_mode (block.value), 'virtual')), inner = context;
  elseif (strcmp (ob_execution_mode (block.value), 'enabled')), inner = 'enabled';
  else inner = 'unsupported'; endif
  if (! (strcmp (context, 'unsupported') || (strcmp (context, 'enabled') && ! strcmp (inner, 'unsupported'))))
    context = inner;
  endif
endfunction

function check_call_context (block, timing, context)
  if (strcmp (context, 'unsupported') || (strcmp (context, 'enabled') && timing(1) <= 0))
    error ('ob_simulink:UnsupportedFeature', ...
           'Function-Call Generator %s is not supported inside this conditional subsystem with SampleTime %s', ...
           block.name, block.simulink.Params.SampleTime);
  endif
endfunction

function targets = called_by (model, edges, id, strict)
  % Splits and called subsystems reached from ID, depth first by port.
  targets = zeros (1, 0);
  wires = sortrows (edges(edges(:,1) == id,:), [2 3 4]);
  for wire = wires'
    target = wire(3);
    block = model.blocks(target);
    if (sum (wires(:,2) == wire(2)) > 1)
      if (strict)
        error ('ob_simulink:FunctionCallConnection', ...
               'The function-call signal of %s cannot branch; use a Function-Call Split block', model.blocks(id).name);
      endif
    elseif (is_call_kind (block, {'FunctionCallSplit'}))
      targets = [targets target called_by(model, edges, target, strict)];
    elseif (is_called_block (block) && wire(4) == ob_block_ports (block))
      targets(end+1) = target;
    elseif (strict && ! is_call_kind (block, {'Terminator'}))
      error ('ob_simulink:FunctionCallConnection', ...
             'Output %d of %s must drive the trigger port of a Function-Call Subsystem or a Function-Call Split', ...
             wire(2), model.blocks(id).name);
    endif
  endfor
endfunction

function yes = repeatable (body)
  % Several calls at one time give the result of one call when nothing in
  % the body remembers the previous call.
  yes = all (ismember ({body.blocks.type}, {'Constant', 'Gain', 'Sum', 'Product', 'Function', 'Switch', 'Saturation', ...
                                             'Dead Zone', 'Scope', 'Inport', 'Outport', 'Goto', 'From', 'Subsystem'}));
  for id = find (strcmp ({body.blocks.type}, 'Subsystem'))
    child = body.blocks(id).value;
    yes = yes && strcmp (ob_execution_mode (child), 'virtual') && repeatable (child);
  endfor
endfunction

function [model, changed] = set_call_rate (model, caller, rate)
  changed = ! isequaln (model.blocks(caller).simulink.CallRate, rate);
  model.blocks(caller).simulink.CallRate = rate;
  if (! isfield (model, 'sample_times') || isempty (model.sample_times))
    model.sample_times = zeros (numel (model.blocks), 2);
  endif
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    if (is_called_block (block) && block.simulink.FunctionCall.Caller == caller)
      model.blocks(id).simulink.ActionRate = rate;
      model.sample_times(id,:) = rate;
    elseif (is_call_kind (block, {'FunctionCallSplit'}) && isfield (block.simulink, 'Caller') && block.simulink.Caller == caller)
      model.blocks(id).simulink.CallRate = rate;
    endif
  endfor
endfunction

function rate = inherited_call_rate (model, graph, prefix, id, strict)
  % SampleTime -1 takes the common clock of the data that the called
  % subsystems read. Continuous and constant data give the base rate.
  rate = [NaN NaN];
  block = model.blocks(id);
  timing = evaluate (block.simulink.Params.SampleTime, 'FunctionCallGenerator', 'SampleTime');
  rates = zeros (0, 2);
  called = false;
  for target = 1:numel (model.blocks)
    if (! is_called_block (model.blocks(target)) || model.blocks(target).simulink.FunctionCall.Caller != id), continue; endif
    called = true;
    if (timing(1) == 0), break; endif
    for port = 1:ob_block_ports (model.blocks(target)) - 1
      edges = ob_edges (model);
      source = edges(edges(:,3) == target & edges(:,4) == port, 1);
      if (isempty (source)), return; endif
      % The data of one member can come from another member of the group.
      if (is_called_block (model.blocks(source(1))) && model.blocks(source(1)).simulink.FunctionCall.Caller == id), continue; endif
      rates(end+1,:) = graph_input_rate (graph, [prefix target], port);
    endfor
  endfor
  if (! called), return; endif
  rate = merge_input_clocks (rates);
  if (isfinite (rate(1)) && rate(1) > 0), return; endif
  step = block.simulink.ContinuousInputStep;
  if (step > 0), rate = [step 0];
  elseif (strict)
    error ('ob_simulink:UnsupportedFeature', ...
           'Function-Call Generator %s would run at the solver''s own steps; set a positive SampleTime or use a fixed-step solver', block.name);
  else rate = [NaN NaN]; endif
endfunction

function rate = graph_input_rate (graph, path, port)
  % The clock of the signal at data input PORT of the subsystem at PATH.
  id = find (cellfun (@(p) isequal (p, [path 0]), graph.locations), 1);
  if (! isempty (id))
    source = graph.sources{id}(port);
    rate = input_clock (graph, graph.locations{source});
    return;
  endif
  rate = [0 0];
  for id = find (! cellfun (@isempty, graph.children))
    child = graph.children{id};
    prefix = graph.locations{id}(1:end-1);
    n = numel (prefix);
    if (isfield (child, 'graph') && numel (path) > n && isequal (path(1:n), prefix))
      rate = graph_input_rate (child.graph, path(n+1:end), port);
      return;
    endif
  endfor
endfunction

function yes = has_function_calls (model)
  yes = false;
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    yes = is_called_block (block) ...
          || (strcmp (block.type, 'Subsystem') && ! is_masked (block) && has_function_calls (block.value));
    if (yes), return; endif
  endfor
endfunction

function check_call_loops (model)
  % All subsystems called by one generator run together, in call order,
  % before anything that reads them. Their inputs therefore cannot depend
  % on their outputs in the same step, whatever their bodies contain.
  if (! has_function_calls (model)), return; endif
  try
    [flat, ~, paths] = ob_compile_model (model, true);
  catch
    return;                              % reported by the normal checks
  end_try_catch
  types = {flat.blocks.type};
  n = numel (types);
  node = 1:n;
  order = zeros (1, n);
  names = cell (1, 0);
  groups = zeros (1, 0);
  for id = find (strcmp (types, 'Conditional Subsystem'))
    check_call_loops (flat.blocks(id).value);
    path = paths{id}(1:end-1);
    block = ob_model_at (model, path(1:end-1)).blocks(path(end));
    if (! is_called_block (block) || is_idle_block (block)), continue; endif
    call = block.simulink.FunctionCall;
    name = mat2str ([path(1:end-1) call.Caller]);
    group = find (strcmp (names, name), 1);
    if (isempty (group))
      names{end+1} = name;
      groups(end+1) = id;
      group = numel (names);
    endif
    node(id) = groups(group);
    order(id) = call.Order;
  endfor
  if (isempty (groups)), return; endif
  delayed = ismember (types, {'Unit Delay', 'Discrete Integrator', 'Integrator', 'Transport Delay', 'Limited Integrator'});
  wire = strcmp (types, 'Conditional Output') | strcmp (types, 'Inport') | strcmp (types, 'Outport');
  edges = ob_edges (flat)(:,[1 3]);
  edges = edges(! delayed(edges(:,2)),:);
  [~, consumers] = ob_c_adjacency (n, edges);
  for first = groups
    members = find (node == first);
    pending = zeros (0, 2);              % [node, member it comes from directly]
    for member = members, pending(end+1,:) = [member member]; endfor
    seen = false (n, 1);
    while (! isempty (pending))
      item = pending(end,:); pending(end,:) = [];
      for target = reshape (consumers{item(1)}, 1, [])
        if (any (members == target))
          if (item(2) == 0 || item(2) == target)
            error ('ob_simulink:FunctionCallLoop', ...
                   'An input of function-call subsystem %s depends on the outputs of the same function call; insert a delay', ...
                   flat.blocks(target).name);
          elseif (order(item(2)) > order(target))
            error ('ob_simulink:UnsupportedFeature', ...
                   'Function-call subsystem %s reads the previous output of %s, which is called after it; insert a delay', ...
                   flat.blocks(target).name, flat.blocks(item(2)).name);
          endif
        elseif (wire(target) && item(2) > 0)
          pending(end+1,:) = [target item(2)];
        elseif (! seen(target))
          seen(target) = true;
          pending(end+1,:) = [target 0];
        endif
      endfor
    endwhile
  endfor
endfunction

function model = inherit_call_clocks (model)
  % A body runs as one unit only while its blocks have no clocks of their
  % own; otherwise its stateless blocks would run between the calls. The
  % clocks resolved for its states are the clock of the calls.
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    if (is_called_block (model.blocks(id)))
      model.blocks(id).value = clear_clocks (model.blocks(id).value);
    else
      model.blocks(id).value = inherit_call_clocks (model.blocks(id).value);
    endif
  endfor
endfunction

function yes = has_sampled_state (block)
  yes = any (strcmp (block.type, {'Unit Delay', 'Discrete Integrator', 'Rate Transition'}));
  if (! strcmp (block.type, 'Subsystem')), return; endif
  for inner = block.value.blocks
    yes = yes || has_sampled_state (inner);
  endfor
endfunction

function yes = uses_elapsed_time (block)
  % Integrating blocks multiply by the time since the previous call.
  meta = block_meta (block);
  yes = strcmp (block.type, 'Discrete Integrator') || is_discrete_pid (meta) ...
        || (is_call_kind (block, {'DiscreteIntegrator'}) && strncmp (meta.Params.IntegratorMethod, 'Integration:', 12));
  if (yes || ! strcmp (block.type, 'Subsystem') || is_masked (block)), return; endif
  for inner = block.value.blocks
    yes = yes || uses_elapsed_time (inner);
  endfor
endfunction

function model = clear_clocks (model)
  if (isfield (model, 'sample_times')), model.sample_times(:) = 0; endif
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    model.blocks(id).value = clear_clocks (model.blocks(id).value);
  endfor
endfunction

function check_called_body (model, label, conditional = false)
  % Every block of a called body inherits its clock from the calls, even
  % when an explicit sample time would be the same. CONDITIONAL is true in
  % a conditional subsystem of the body, which some calls do not run.
  verified = {'UnitDelay', 'Memory', 'Delay', 'DiscreteIntegrator', 'DiscreteFir', 'DiscreteFilter', 'DiscreteTransferFcn', ...
              'DiscreteStateSpace', 'PIDController', 'Relay', 'Backlash', 'ZeroOrderHold'};
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    name = [label '/' block.name];
    meta = block_meta (block);
    if (! isempty (meta) && isfield (meta, 'Params'))
      fields = fieldnames (meta.Params);
      fields = fields(ismember (lower (fields), {'sampletime', 'sample_time', 'samptime', 'tsamp'}));
      if (is_atomic_block (block)), fields{end+1} = 'SystemSampleTime'; endif
      for k = 1:numel (fields)
        timing = evaluate (meta.Params.(fields{k}), meta_kind (meta), fields{k});
        if (isnumeric (timing) && ! isempty (timing) && isfinite (timing(1)) && timing(1) > 0)
          error ('ob_simulink:ActionSampleTime', ...
                 'Sample time %s of %s is not allowed inside a function-call subsystem; use -1', meta.Params.(fields{k}), name);
        endif
      endfor
      % The limiter needs elapsed time between calls. Its provisional
      % library body may have no sampled state until clocks are resolved.
      if (strcmp (meta_kind (meta), 'RateLimiter'))
        error ('ob_simulink:UnsupportedFeature', ...
               'Rate Limiter %s cannot track elapsed time inside a function-call subsystem', name);
      endif
      if (isfield (block.value, 'needs_period'))
        error ('ob_simulink:UnsupportedFeature', ...
               ['%s supports one input, Forward Euler methods and UseFilter on inside a function-call subsystem, ' ...
                'without ExternalReset or TrackingMode'], name);
      elseif (follows_steps (meta))
        error ('ob_simulink:ActionSampleTime', 'Memory block %s in a function-call subsystem needs InheritSampleTime on', name);
      elseif (is_masked (block) && ! any (strcmp (meta_kind (meta), verified)) && has_sampled_state (block) ...
              && (isempty (clock_parameter (meta)) || strcmp (meta_kind (meta), 'DiscreteDerivative')))
        error ('ob_simulink:UnsupportedFeature', '%s block %s is not supported inside a function-call subsystem', meta_kind (meta), name);
      elseif (conditional && uses_elapsed_time (block))
        error ('ob_simulink:UnsupportedFeature', ...
               '%s needs the time since its last execution; it is not supported in a conditional subsystem of a function-call subsystem', name);
      endif
    endif
    if (any (strcmp (block.type, {'Time', 'Integrator', 'Limited Integrator', 'Transport Delay'})) ...
        || (strcmp (block.type, 'Step') && continuous_step_source (block)))
      error ('ob_simulink:ActionSampleTime', 'Continuous block %s is not allowed inside a function-call subsystem', name);
    endif
    if (strcmp (block.type, 'Subsystem'))
      check_called_body (block.value, name, conditional || (! is_function_call (block.value) ...
                                                            && ! strcmp (ob_execution_mode (block.value), 'virtual')));
    endif
  endfor
endfunction

function yes = is_action (child)
  yes = isfield (child, 'simulink_ports') && ! isempty (child.simulink_ports) ...
        && any (strcmp ({child.simulink_ports.BlockType}, 'ActionPort'));
endfunction

function yes = is_action_block (block)
  % The realized form of is_action, after the port records are removed.
  yes = isfield (block, 'simulink') && isstruct (block.simulink) && isfield (block.simulink, 'ActionRate');
endfunction

function value = action_conditions (params, kind)
  % Native activation logic of an If or Switch Case block.
  if (strcmp (kind, 'If'))
    count = evaluate (params.NumInputs, kind, 'NumInputs');
    if (! isnumeric (count) || ! isscalar (count) || ! isreal (count) || count < 1 || count != fix (count))
      error ('ob_simulink:InvalidParameter', 'ob_simulink: If NumInputs must be a positive integer');
    endif
    conditions = [{params.IfExpression}, split_expressions(params.ElseIfExpressions)];
    value = ob_action_conditions (count, conditions, is_true (params.ShowElse), @(name) evaluate (name, kind, 'IfExpression'));
    return;
  endif
  conditions = evaluate (params.CaseConditions, kind, 'CaseConditions');
  used = [];
  valid = iscell (conditions);
  for k = 1:numel (conditions) * valid
    item = conditions{k};
    valid = valid && isnumeric (item) && isreal (item) && ! isempty (item) && isvector (item) ...
            && all (item == fix (item)) && all (abs (item) <= 2147483648);
    if (valid), used = [used; double(item(:))]; endif
  endfor
  if (! valid)
    error ('ob_simulink:InvalidParameter', 'ob_simulink: CaseConditions must be a cell array of 32-bit integers or integer vectors');
  elseif (numel (unique (used)) != numel (used))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: CaseConditions repeats a case value');
  elseif (isempty (conditions) && ! is_true (params.ShowDefaultCase))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Switch Case needs a case condition or the default port');
  endif
  value = ob_action_conditions (1, cellfun (@double, conditions(:)', 'uniformoutput', false), is_true (params.ShowDefaultCase));
endfunction

function items = split_expressions (text)
  % Else-if expressions are separated by commas outside parentheses.
  items = {};
  if (isempty (strtrim (text))), return; endif
  depth = cumsum ((text == '(') - (text == ')'));
  cuts = [0, find(text == ',' & depth == 0), numel(text) + 1];
  for k = 1:numel (cuts) - 1, items{k} = text(cuts(k)+1:cuts(k+1)-1); endfor
endfunction

function model = assign_action_rates (model, strict)
  % An action subsystem runs as one unit at the clock of the If or Switch
  % Case block that activates it, so its sample time is that clock. An
  % activation can depend on the output of another action subsystem. Repeat
  % until every clock is known.
  if (strict), check_call_loops (model); endif
  count = count_actions (model);
  for pass = 1:count + (count > 0)
    try
      graph = clock_graph (model, [], @common_clock);
    catch err
      % An incomplete diagram gets its normal diagnostic later.
      if (strict && strncmp (err.identifier, 'ob_simulink:', 12)), rethrow (err); endif
      return;
    end_try_catch
    [model, changed] = update_action_rates (model, graph, strict);
    if (! changed), break; endif
  endfor
  if (strict && count > 0), check_action_bodies (model, ''); endif
endfunction

function count = count_actions (model)
  count = 0;
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    count += is_action_block (model.blocks(id)) + count_actions (model.blocks(id).value);
  endfor
endfunction

function [model, changed] = update_action_rates (model, graph, strict, prefix = [])
  changed = false;
  edges = ob_edges (model);
  for id = find (strcmp ({model.blocks.type}, 'Constant'))
    if (! is_call_kind (model.blocks(id), {'FunctionCallGenerator'}) ...
        || evaluate (model.blocks(id).simulink.Params.SampleTime, 'FunctionCallGenerator', 'SampleTime')(1) > 0)
      continue;
    endif
    rate = inherited_call_rate (model, graph, prefix, id, strict);
    if (isnan (rate(1))), continue; endif
    [model, inner] = set_call_rate (model, id, rate);
    changed |= inner;
  endfor
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    block = model.blocks(id);
    meta = block_meta (block);
    if (isempty (meta) || strcmp (meta_kind (meta), 'SubSystem'))
      if (isfield (meta, 'InputClock'))
        [model, inner] = set_input_rate (model, graph, [prefix id]);
        changed |= inner;
      elseif (is_idle_block (block))
        [model, inner] = set_idle_rate (model, graph, [prefix id]);
        changed |= inner;
      elseif (strict && is_action_block (block) && ! is_atomic_block (block) && ! is_called_block (block))
        check_activation (model, edges, id);
      endif
      [model.blocks(id).value, inner] = update_action_rates (block.value, graph, strict, [prefix id]);
      changed |= inner;
      continue;
    elseif (strcmp (meta_kind (meta), 'FunctionCallSplit')), continue;
    elseif (! any (strcmp (meta_kind (meta), {'If', 'SwitchCase'})))
      continue;
    endif
    if (strict), check_action_outputs (model, edges, id); endif
    rate = activation_clock (graph, [prefix id], block);
    for target = unique (edges(edges(:,1) == id, 3))'
      if (! is_action_block (model.blocks(target)) || is_called_block (model.blocks(target))), continue; endif
      if (isequal (model.blocks(target).simulink.ActionRate, rate)), continue; endif
      changed = true;
      model.blocks(target).simulink.ActionRate = rate;
      if (! isfield (model, 'sample_times') || isempty (model.sample_times))
        model.sample_times = zeros (numel (model.blocks), 2);
      endif
      model.sample_times(target,:) = 0;
      if (isfinite (rate(1)) && rate(1) > 0), model.sample_times(target,:) = rate; endif
    endfor
  endfor
endfunction

function [model, changed] = set_idle_rate (model, graph, path)
  % An idle action subsystem still takes the clock of its data: Simulink
  % shows zero before the first hit and the initial output after it. An
  % idle function-call subsystem has no clock.
  id = path(end);
  block = model.blocks(id);
  rate = [0 0];
  if (! is_called_block (block))
    rates = zeros (sum (strcmp ({block.value.blocks.type}, 'Inport')), 2);
    for k = 1:rows (rates), rates(k,:) = graph_input_rate (graph, path, k); endfor
    rate = merge_input_clocks (rates);
    if (! isfinite (rate(1))), rate = [0 0]; endif
  endif
  changed = ! isequal (block.simulink.ActionRate, rate);
  if (! changed), return; endif
  model.blocks(id).simulink.ActionRate = rate;
  if (! isfield (model, 'sample_times') || isempty (model.sample_times)), model.sample_times = zeros (numel (model.blocks), 2); endif
  model.sample_times(id,:) = rate;
endfunction

function [model, changed] = set_input_rate (model, graph, path)
  % An iterator subsystem runs at every hit of any of its inputs.
  id = path(end);
  rates = zeros (sum (strcmp ({model.blocks(id).value.blocks.type}, 'Inport')), 2);
  for k = 1:rows (rates), rates(k,:) = graph_input_rate (graph, path, k); endfor
  rate = merge_input_clocks (rates);
  changed = ! isequal (model.blocks(id).simulink.ActionRate, rate);
  if (! changed), return; endif
  model.blocks(id).simulink.ActionRate = rate;
  model.sample_times(id,:) = 0;
  if (isfinite (rate(1))), model.sample_times(id,:) = rate; endif
endfunction

function rate = activation_clock (graph, path, block)
  % The clock of an If or Switch Case block: its own, or its inputs'.
  meta = block_meta (block);
  timing = evaluate (meta.Params.SampleTime, meta_kind (meta), 'SampleTime');
  [period, offset] = discrete_rate (timing);
  rate = [period offset];
  if (timing(1) != -1), return; endif
  ports = find (strcmp ({block.value.blocks.type}, 'Inport'));
  rates = zeros (numel (ports), 2);
  for k = 1:numel (ports), rates(k,:) = input_clock (graph, [path ports(k)]); endfor
  rate = merge_input_clocks (rates);
endfunction

function rate = merge_input_clocks (rates)
  % Constants add no constraint. Only constant inputs give [Inf 0].
  rates = rates(! isinf (rates(:,1)),:);
  if (isempty (rates)), rate = [Inf 0]; else rate = common_clock (rates); endif
endfunction

function rate = input_clock (graph, path)
  % The clock of one input port. Stateless blocks that the signal graph
  % leaves unresolved, such as comparisons, run at their inputs' clock;
  % an unresolved source is continuous.
  rate = [0 0];
  id = find (cellfun (@(p) isequal (p, path), graph.locations), 1);
  if (! isempty (id))
    pending = id; seen = false (1, numel (graph.locations)); rates = zeros (0, 2);
    while (! isempty (pending))
      k = pending(end); pending(end) = [];
      if (seen(k)), continue; endif
      seen(k) = true;
      sources = graph.sources{k};
      if (! isnan (graph.rates(k,1))), rates(end+1,:) = graph.rates(k,:);
      elseif (isempty (sources)), rates(end+1,:) = [0 0];
      else pending = [pending sources(:)']; endif
    endwhile
    if (! isempty (rates)), rate = merge_input_clocks (rates); endif
    return;
  endif
  for id = find (! cellfun (@isempty, graph.children))
    child = graph.children{id};
    prefix = graph.locations{id}(1:end-1);
    n = numel (prefix);
    if (isfield (child, 'graph') && numel (path) > n && isequal (path(1:n), prefix))
      rate = input_clock (child.graph, path(n+1:end));
      return;
    endif
  endfor
endfunction

function check_activation (model, edges, id)
  [~, ~, control] = ob_block_ports (model.blocks(id));
  source = edges(edges(:,3) == id & edges(:,4) == control, 1);
  if (isempty (source)), return; endif
  meta = block_meta (model.blocks(source(1)));
  if (isempty (meta) || ! any (strcmp (meta_kind (meta), {'If', 'SwitchCase'})))
    error ('ob_simulink:ActionConnection', ...
           'Connect the action port of %s directly to an If or Switch Case output', model.blocks(id).name);
  endif
endfunction

function check_action_outputs (model, edges, id)
  wires = edges(edges(:,1) == id,:);
  for k = 1:rows (wires)
    target = model.blocks(wires(k,3));
    meta = block_meta (target);
    if (! isempty (meta) && strcmp (meta_kind (meta), 'Terminator')), continue; endif
    valid = is_action_block (target) && ! is_called_block (target) && sum (wires(:,2) == wires(k,2)) == 1;
    if (valid)
      [~, ~, control] = ob_block_ports (target);
      valid = wires(k,4) == control;
    endif
    if (! valid)
      error ('ob_simulink:ActionConnection', ...
             'Output %d of %s must drive the action port of exactly one action subsystem', wires(k,2), model.blocks(id).name);
    endif
  endfor
endfunction

function check_action_bodies (model, path)
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    block = model.blocks(id);
    meta = block_meta (block);
    if (! isempty (meta) && ! strcmp (meta_kind (meta), 'SubSystem')), continue; endif
    label = [path block.name];
    if (is_action_block (block) && ! is_idle_block (block) && isfinite (block.simulink.ActionRate(1)))
      check_body_clock (block.value, block.simulink.ActionRate, label);
    endif
    check_action_bodies (block.value, [label '/']);
  endfor
endfunction

function check_body_clock (model, rate, label)
  % Every block of an action body runs at the activating block's clock, and
  % every block of a periodic atomic subsystem at that subsystem's clock.
  explicit = ob_sample_times (model);
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    name = [label '/' block.name];
    actual = [];
    if (explicit(id,1) > 0), actual = explicit(id,:);
    elseif (any (strcmp (block.type, {'Time', 'Integrator', 'Limited Integrator', 'Transport Delay'})) ...
            || (strcmp (block.type, 'Step') && continuous_step_source (block)))
      actual = [0 0];
    endif
    if (! isempty (actual) && any (abs (actual - rate) > 1e-9 * max (1, rate(1))))
      error ('ob_simulink:ActionSampleTime', ...
             'Sample time [%g %g] of %s does not match the sample time [%g %g] at which its subsystem runs', ...
             actual, name, rate);
    endif
    if (strcmp (block.type, 'Subsystem')), check_body_clock (block.value, rate, name); endif
  endfor
endfunction

function body = merge_interface (count)
  % Ports of a Merge block while clocks and widths are resolved. Adding
  % the inputs gives the output their common clock and shape. The last
  % block has no input, so a Merge that is never resolved cannot run.
  body = ob_builder_block ();
  for k = 1:count
    body = ob_builder_block (body, 'Inport', k, sprintf ('u%d', k), .1, 1 - k / (count + 1));
  endfor
  total = 1;
  for k = 2:count
    [body, total] = ob_builder_block (body, 'Sum', [], 'Common', .5, .5, [total k]);
  endfor
  body = ob_builder_block (body, 'Outport', 1, 'y', .9, .5, total);
  body = ob_builder_block (body, 'Scope', [], 'Merge needs action, enabled or triggered subsystems', .5, .1);
endfunction

function body = merge_body (count, rate, late = false)
  % Inputs are COUNT branch outputs and then their COUNT activations.
  % ACTIVE holds the number of the branch that ran last. The branches hold
  % their own outputs, so routing that branch also holds the merged signal.
  active = ob_builder_block ();
  for k = 1:count
    active = ob_builder_block (active, 'Inport', k, sprintf ('u%d', k), .1, 1 - k / (count + 1));
  endfor
  [active, chosen] = ob_builder_block (active, 'Constant', count, 'Last', .4, .1);
  for k = count - 1:-1:1
    [active, number] = ob_builder_block (active, 'Constant', k, 'Branch', .4, .5);
    [active, chosen] = ob_builder_block (active, 'Switch', .5, 'Select', .6, .5, [number k chosen]);
  endfor
  active = ob_builder_block (active, 'Outport', 1, 'y', .9, .5, chosen);
  active.execution = struct ('mode', 'enabled', 'states', 'held', 'outputs', 'held', ...
                             'initial_outputs', {{1}}, 'control', 'sampled');
  body = ob_builder_block ();
  for k = 1:2 * count
    body = ob_builder_block (body, 'Inport', k, sprintf ('u%d', k), .1, 1 - k / (2 * count + 1));
  endfor
  [body, any_active] = ob_builder_block (body, 'Subsystem', ob_logical_operator ('OR', count), 'Any', .3, .3, count + (1:count));
  [body, core] = ob_builder_block (body, 'Subsystem', active, 'Active', .5, .3, [count + (1:count), any_active]);
  chosen = 1;
  for k = 2:count
    [body, chosen] = ob_builder_block (body, 'Switch', k - .5, 'Route', .7, .5, [k core chosen]);
  endfor
  if (late)
    % Simulink publishes zero before the first hit, then InitialOutput.
    first = ob_builder_block ();
    first = ob_builder_block (first, 'Constant', 1, 'One', .3, .5);
    first = ob_builder_block (first, 'Outport', 1, 'y', .9, .5, 1);
    first.execution = struct ('mode', 'enabled', 'states', 'held', 'outputs', 'held', ...
                              'initial_outputs', {{0}}, 'control', 'sampled');
    [body, on] = ob_builder_block (body, 'Constant', 1, 'On', .6, .1);
    [body, started] = ob_builder_block (body, 'Subsystem', first, 'Started', .7, .2, on);
    [body, zero] = ob_builder_block (body, 'Gain', 0, 'Zero', .75, .7, chosen);
    [body, chosen] = ob_builder_block (body, 'Switch', .5, 'Start', .8, .5, [chosen started zero]);
  endif
  body = ob_builder_block (body, 'Outport', 1, 'y', .9, .5, chosen);
  if (isfinite (rate(1)) && rate(1) > 0)
    body.sample_times = zeros (numel (body.blocks), 2);
    body.sample_times(core,:) = rate;
    if (late), body.sample_times(started,:) = rate; endif
  endif
endfunction

function body = located_merge_body (count)
  % The merge_body for located switching instants. A branch can stop between
  % samples, so the active branch is routed, or else the most recent one.
  record = struct ('mode', 'enabled', 'initial_control', 0, 'control', 'continuous');
  branches = repmat (struct ('execution', record, 'controls', 1, 'rate', [0 0]), 1, count);
  [body, chosen] = recent_branch (branches);
  for k = 1:count
    [body, chosen] = ob_builder_block (body, 'Switch', .5, 'Route', .8, .5, [k count+k chosen]);
  endfor
  body = ob_builder_block (body, 'Outport', 1, 'y', .9, .5, chosen);
  body.sample_times(end+1:numel (body.blocks),:) = 0;
endfunction

function model = sample_resets (model, resolver, prefix = [])
  % A sampled Reset signal is evaluated at its own hits and at those of the
  % body, where negative, zero, positive in successive hits is one edge. The
  % runtime also evaluates it at the other steps of the solver, so give it a
  % signal that alternates between 1 and -1 at each edge. Bodies of
  % conditional subsystems are left alone, since the edge history must
  % survive a reset of the enclosing body.
  edges = ob_edges (model);
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    block = model.blocks(id);
    if (is_masked (block)), continue; endif
    mode = ob_execution_mode (block.value);
    if (strcmp (mode, 'virtual'))
      model.blocks(id).value = sample_resets (block.value, resolver, [prefix id]);
      continue;
    endif
    if (! ob_is_resettable_mode (mode)), continue; endif
    wire = find (edges(:,3) == id & edges(:,4) == ob_block_ports (block));
    if (! isscalar (wire)), continue; endif
    rate = resolver ([prefix edges(wire,1)], edges(wire,2));
    if (! isfinite (rate(1)) || rate(1) <= 0), continue; endif
    rate = common_clock ([rate; body_clocks(block.value, [prefix id], resolver)]);
    if (! isfinite (rate(1)) || rate(1) <= 0), continue; endif
    last = numel (model.blocks) + 1;
    gate = leaf ('Subsystem', reset_edge_body (mode(7:end), rate), [block.name ' reset edge'], block.x, block.y);
    gate.simulink = struct ('BlockType', 'ResetEdge', 'Kind', 'ResetEdge', 'ResetMode', mode, 'Params', struct ());
    model.blocks = ob_store_meta_block (model.blocks, last, gate);
    model.blocks(id).value.execution.mode = 'reset_either';
    edges(end+1,:) = [edges(wire,1:2) last 1];
    edges(wire,1:2) = [last 1];
    model.edges = edges;
    if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), model.sample_times(last,:) = 0; endif
  endfor
endfunction

function model = hold_enabled_outputs (model, resolver, step, prefix = [])
  % An output of an enabled or resettable subsystem changes, or is reset,
  % only at the hits of the block that drives it. The engine applies this
  % rule to outputs of blocks with a clock; a hold gives the outputs of
  % other blocks the same clock. STEP is the solver step of a model without
  % continuous states, or NaN. Units such as action subsystems already run
  % at one clock.
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    block = model.blocks(id);
    mode = ob_execution_mode (block.value);
    controlled = strcmp (mode, 'enabled') || ob_is_resettable_mode (mode);
    if (is_masked (block) || is_action_block (block) || ! (controlled || strcmp (mode, 'virtual')))
      continue;
    endif
    body = hold_enabled_outputs (block.value, resolver, step, [prefix id]);
    if (controlled)
      gate = control_rate (model, id, prefix, resolver);
      [body, held] = hold_sampled_outputs (body, [prefix id], resolver, gate, step);
      % Keep testing the control input at its own hits too, and at the start
      % when these are late.
      if (held && isfinite (gate(1)) && gate(1) > 0 && ob_sample_times (model)(id,1) == 0)
        if (! isfield (model, 'sample_times') || isempty (model.sample_times)), model.sample_times = zeros (numel (model.blocks), 2); endif
        if (gate(2) > 0), gate = common_clock ([gate; gate(1) 0]); endif
        model.sample_times(id,:) = gate;
        body.control_clock = gate;    % see restore_ports
        % A Memory block in the body needs every step.
        memories = library_blocks (body, '', 'Memory');
        if (! isempty (memories) && isfield (memories{1}{2}, 'MajorStep')), model.sample_times(id,:) = [memories{1}{2}.MajorStep 0]; endif
      endif
    endif
    model.blocks(id).value = body;
  endfor
endfunction

function step = fixed_step (model, params)
  % The step of a fixed-step solver, or NaN.
  step = NaN;
  if (isempty (params)), return; endif
  [config, options] = run_settings (params, model);
  if (fixed_solver (options.solver)), step = config(3); endif
endfunction

function gate = control_rate (model, id, prefix, resolver)
  % The clock of the control input, or [0 0] if it is continuous or unknown.
  gate = [0 0];
  edges = ob_edges (model);
  wire = edges(edges(:,3) == id & edges(:,4) == ob_block_ports (model.blocks(id)),1:2);
  if (rows (wire) == 1), gate = resolver ([prefix wire(1)], wire(2)); endif
  if (isnan (gate(1))), gate = [0 0]; endif
endfunction

function [body, held] = hold_sampled_outputs (body, prefix, resolver, gate, step)
  held = false;
  ids = find (strcmp ({body.blocks.type}, 'Outport'));
  clocks = zeros (numel (ids), 2);
  for k = 1:numel (ids), clocks(k,:) = resolver ([prefix ids(k)], 1); endfor
  continuous = ! (clocks(:,1) > 0);
  if (any (continuous) && (any (clocks(! continuous,1) < Inf) || ob_has_inner_clocks (body)))
    % Clocks in a partly continuous body make the runtimes integrate it, and
    % a disabled output then shows the end of the last step. Without
    % continuous states Simulink has no such stage.
    if (isfinite (step)), clocks(continuous,:) = repmat ([step 0], sum (continuous), 1);
    % Clocks in the body would also limit when a continuous control input
    % can switch the continuous outputs.
    elseif (gate(1) == 0), return; endif
  endif
  constant = isinf (clocks(:,1));
  if (any (constant) && strcmp (ob_execution_mode (body), 'enabled'))
    % Outputs without a clock follow the fastest one in the body.
    rate = fastest_rate (gate, prefix, body, resolver);
    clocks(constant,:) = repmat (rate, sum (constant), 1);
  endif
  initial = ob_execution_options (conditional_outputs (body), false).initial_outputs;
  for k = find (isfinite (clocks(:,1)) & clocks(:,1) > 0)'
    wire = ob_edges (body)(ob_edges (body)(:,3) == ids(k),1:2);
    if (rows (wire) != 1 || has_clocked_source (body, wire)), continue; endif
    % The body runs at least at every hit of its control input.
    if (! continuous(k) && gate(2) == 0 && isequal (clocks(k,:), gate)), continue; endif
    body = hold_output (body, wire(1), wire(2), clocks(k,:), ids(k), initial{body.blocks(ids(k)).value});
    held = true;
  endfor
endfunction

function yes = has_clocked_source (model, wire)
  % Does a state with its own clock drive output WIRE(2) of block WIRE(1)?
  block = model.blocks(wire(1));
  yes = ob_sample_times (model)(wire(1),1) > 0 && any (strcmp (block.type, {'Unit Delay', 'Discrete Integrator', 'Rate Transition'}));
  if (yes || ! strcmp (block.type, 'Subsystem') || ! strcmp (ob_execution_mode (block.value), 'virtual')), return; endif
  port = find (strcmp ({block.value.blocks.type}, 'Outport'));
  port = port([block.value.blocks(port).value] == wire(2));
  edges = ob_edges (block.value);
  inner = edges(edges(:,3) == port,1:2);
  yes = rows (inner) == 1 && has_clocked_source (block.value, inner);
endfunction

function rate = fastest_rate (gate, prefix, body, resolver)
  % The clock of a part of a conditional body that only constants feed: the
  % fastest one of the control input and the blocks in the body, and among
  % equal periods the one that starts first. [0 0] stands for every step.
  rates = gate;
  own = body_rates (body, prefix, resolver);
  rates = [rates; own];
  rates = rates(isfinite (rates(:,1)),:);
  if (isempty (rates)), rate = [Inf 0]; return; endif
  rates = sortrows (rates);
  rate = rates(1,:);
endfunction

function rates = body_rates (model, prefix, resolver)
  % The known clocks of blocks that do not themselves take the clock of
  % their surroundings.
  rates = zeros (0, 2);
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    if (any (strcmp (block.type, {'Constant', 'Outport', 'Goto', 'From', 'Scope'}))), continue; endif
    if (isfield (block, 'simulink') && isfield (block.simulink, 'ConstantInputRate')), continue; endif
    if (strcmp (block.type, 'Subsystem') && ! is_masked (block) && isempty (block_meta (block)))
      rates = [rates; body_rates(block.value, [prefix id], resolver)];
      continue;
    endif
    rate = resolver ([prefix id], 1);
    if (isfinite (rate(1))), rates(end+1,:) = rate; endif
  endfor
endfunction

function model = free_constant_states (model)
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    if (isfield (block, 'simulink') && isfield (block.simulink, 'ConstantInputRate'))
      model.blocks(id).simulink.ConstantInputRate = [Inf 0];
    elseif (strcmp (block.type, 'Subsystem') && ! is_masked (block))
      model.blocks(id).value = free_constant_states (block.value);
    endif
  endfor
endfunction

function [model, changed] = seed_enabled_states (model, resolver, free, prefix = [], gate = [])
  % A state with a constant input in an enabled or resettable subsystem runs
  % at the fastest clock of the subsystem and its control input, and one in
  % an atomic subsystem at the fastest clock of the subsystem.
  changed = false;
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    if (! isempty (gate) && isfield (block, 'simulink') && isfield (block.simulink, 'ConstantInputRate'))
      rate = gate;
      major = block.simulink.ConstantInputRate(1) == 0;    % see seed_inherited_clocks
      if (rate(1) == 0 && ! major), rate = [block.simulink.ContinuousInputStep 0]; endif
      changed = changed || ! isequal (block.simulink.ConstantInputRate, rate);
      model.blocks(id).simulink.ConstantInputRate = rate;
    elseif (isfield (block, 'simulink') && isfield (block.simulink, 'ConstantRate'))
      if (! isempty (gate) && gate(1) > 0), model.blocks(id).simulink.ConstantRate = gate; endif
    elseif (strcmp (block.type, 'Subsystem') && ! is_masked (block))
      inner = gate;
      mode = ob_execution_mode (block.value);
      if (! has_constant_state (block.value)), continue; endif
      if (is_action_block (block))
        % It runs as one unit at a known clock.
        inner = block.simulink.ActionRate;
        if (! (isfinite (inner(1)) && inner(1) > 0)), continue; endif
      elseif (strcmp (mode, 'enabled') || ob_is_resettable_mode (mode))
        inner = fastest_rate (control_rate (model, id, prefix, resolver), [prefix id], block.value, free);
        if (isinf (inner(1))), inner = gate; endif
      elseif (! strcmp (mode, 'virtual')), continue;
      elseif (is_atomic_unit (block))
        inner = fastest_rate (zeros (0, 2), [prefix id], block.value, free);
        if (isinf (inner(1))), inner = gate; endif
      endif
      [model.blocks(id).value, found] = seed_enabled_states (block.value, resolver, free, [prefix id], inner);
      changed = changed || found;
    endif
  endfor
endfunction

function yes = is_atomic_unit (block)
  % Is the subsystem an atomic or For Each subsystem?
  meta = block_meta (block);
  yes = for_each_block (block.value) > 0 || (! isempty (meta) && isfield (meta.Params, 'TreatAsAtomicUnit') ...
                                              && is_true (meta.Params.TreatAsAtomicUnit));
endfunction

function clocks = body_clocks (model, prefix, resolver)
  % The clocks at which the blocks of a body run: [0 0] for a continuous or
  % unknown one, no row for constants and ports.
  clocks = zeros (0, 2);
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    if (any (strcmp (block.type, {'Inport', 'Outport', 'Constant', 'Goto', 'From', 'Scope'}))), continue; endif
    if (strcmp (block.type, 'Subsystem') && ! is_masked (block) && strcmp (ob_execution_mode (block.value), 'virtual'))
      clocks = [clocks; body_clocks(block.value, [prefix id], resolver)];
      continue;
    endif
    rate = resolver ([prefix id], 1);
    if (isnan (rate(1))), rate = [0 0]; endif
    if (isfinite (rate(1))), clocks(end+1,:) = rate; endif
  endfor
  if (any (clocks(:,1) == 0)), clocks = [0 0]; endif
endfunction

function model = single_resets (model)
  % The edge resets of an Integrator with a fixed-step solver, as in
  % sample_pid_reset.
  if (isfield (model.blocks, 'simulink'))
    for id = find (strcmp ({model.blocks.type}, 'Limited Integrator'))
      block = model.blocks(id);
      if (isempty (block_meta (block)) || ! any (strcmp (block.value.reset, {'rising', 'falling', 'either'}))), continue; endif
      edges = ob_edges (model);
      wire = find (edges(:,3) == id & edges(:,4) == 2);
      if (! isscalar (wire)), continue; endif
      last = numel (model.blocks) + 1;
      gate = leaf ('Subsystem', reset_edge_body (block.value.reset, [0 0]), [block.name ' reset edge'], block.x, block.y);
      gate.simulink = struct ('BlockType', 'ResetEdge', 'Kind', 'ResetEdge', 'ResetMode', block.value.reset, 'Params', struct ());
      model.blocks = ob_store_meta_block (model.blocks, last, gate);
      model.blocks(id).value.reset = 'either';
      model.edges = [edges; edges(wire,1:2) last 1];
      model.edges(wire,1:2) = [last 1];
      if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), model.sample_times(last,:) = 0; endif
    endfor
  endif
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    if (! is_masked (model.blocks(id))), model.blocks(id).value = single_resets (model.blocks(id).value); endif
  endfor
endfunction

function body = reset_edge_body (mode, rate)
  % The edge rules of ob_conditional_eval for a sampled control.
  % Every state runs at RATE.
  body = ob_builder_block ();
  [body, u] = ob_builder_block (body, 'Inport', 1, 'u', .1, .5);
  [body, chosen] = ob_reset_hits (body, u, mode, rate, 'edge');
  [body, state] = ob_builder_block (body, 'Unit Delay', 1, 'Side', .9, .3);
  [body, other] = ob_builder_block (body, 'Gain', -1, 'Other side', .9, .4, state);
  [body, side] = ob_builder_block (body, 'Switch', .5, 'Reset', .92, .5, [other chosen state]);
  body.edges(end+1,:) = [side 1 state 1];
  [body, held] = ob_builder_block (body, 'Rate Transition', 1, 'Hold', .95, .5, side);
  body = ob_builder_block (body, 'Outport', 1, 'y', .99, .5, held);
  body.sample_times(end+1:numel (body.blocks),:) = 0;
  body.sample_times([state held],:) = [rate; rate];
endfunction

function [body, chosen] = recent_branch (branches, independent = false)
  % Route the branch that ran last. Inputs are the branch outputs and then
  % the controls of each branch. LAST K executes together with branch K and
  % records the time; the branches hold their own outputs. INDEPENDENT
  % branches can run in the same step, which is an error (merge_conflicts).
  count = numel (branches);
  controls = [branches.controls];
  total = count + sum (controls);
  body = ob_builder_block ();
  for k = 1:total
    body = ob_builder_block (body, 'Inport', k, sprintf ('u%d', k), .1, 1 - k / (total + 1));
  endfor
  [body, clock] = ob_builder_block (body, 'Time', 0, 'Time', .1, 0);
  body.sample_times = zeros (total + 1, 2);
  last = zeros (1, count);
  for k = 1:count
    record = ob_builder_block ();
    record = ob_builder_block (record, 'Inport', 1, 'u', .1, .5);
    record = ob_builder_block (record, 'Outport', 1, 'y', .9, .5, 1);
    record.execution = branches(k).execution;
    record.execution.states = 'held';
    record.execution.outputs = 'held';
    record.execution.initial_outputs = {-1e300};
    wires = count + sum (controls(1:k-1)) + (1:controls(k));
    [body, last(k)] = ob_builder_block (body, 'Subsystem', record, sprintf ('Last %d', k), .3, 1 - k / (count + 1), [clock wires]);
    body.sample_times(last(k),:) = branches(k).rate;
  endfor
  chosen = 1;
  newest = last(1);
  for k = 2:count
    [body, negative] = ob_builder_block (body, 'Gain', -1, 'Newest', .4, .3, newest);
    [body, lead] = ob_builder_block (body, 'Sum', [], 'Lead', .5, .3, [last(k) negative]);
    [body, chosen] = ob_builder_block (body, 'Switch', 0, 'Recent', .6, .5, [k lead chosen]);
    [body, newest] = ob_builder_block (body, 'Switch', 0, 'Time of recent', .6, .3, [last(k) lead newest]);
  endfor
  if (! independent), return; endif
  [body, one] = ob_builder_block (body, 'Constant', 1, 'One', .5, .1);
  [body, zero] = ob_builder_block (body, 'Constant', 0, 'Zero', .5, .05);
  [body, now] = ob_builder_block (body, 'Gain', -1, 'Now', .4, .1, clock);
  running = zeros (1, count);
  for k = 1:count
    [body, age] = ob_builder_block (body, 'Sum', [], 'Age', .5, .2, [last(k) now]);
    [body, running(k)] = ob_builder_block (body, 'Switch', 0, 'Running', .6, .2, [one age zero]);
    if (branches(k).rate(1) == 0 && strcmp (branches(k).execution.mode, 'enabled'))
      % Both sides of a switching instant have the same time. The branch
      % that is still enabled after it is the one that runs.
      record = ob_builder_block ();
      record = ob_builder_block (record, 'Constant', 1, 'One', .3, .5);
      record = ob_builder_block (record, 'Outport', 1, 'y', .9, .5, 1);
      record.execution = branches(k).execution;
      record.execution.states = 'held';
      record.execution.outputs = 'reset';
      record.execution.initial_outputs = {0};
      wires = count + sum (controls(1:k-1)) + (1:controls(k));
      [body, enabled] = ob_builder_block (body, 'Subsystem', record, sprintf ('Enabled %d', k), .3, .1, wires);
      [body, running(k)] = ob_builder_block (body, 'Switch', .5, 'Running now', .7, .2, [running(k) enabled zero]);
      [body, chosen] = ob_builder_block (body, 'Switch', .5, 'Route', .8, .5, [k enabled chosen]);
    endif
  endfor
  [body, excess] = ob_builder_block (body, 'Constant', -1.5, 'Limit', .6, .1);
  for k = 1:count, [body, excess] = ob_builder_block (body, 'Sum', [], 'Excess', .8, .2, [excess running(k)]); endfor
  record = ob_builder_block ();
  record = ob_builder_block (record, 'Inport', 1, 'u', .1, .5);
  record = ob_builder_block (record, 'Outport', 1, 'y', .9, .5, 1);
  record.execution = struct ('mode', 'enabled', 'states', 'held', 'outputs', 'held', ...
                             'initial_outputs', {{-1e300}}, 'control', 'sampled');
  [body, conflict] = ob_builder_block (body, 'Subsystem', record, 'Conflict', .9, .2, [clock excess]);
  body = ob_builder_block (body, 'Scope', [], 'Conflict time', .95, .2, conflict);
  rates = vertcat (branches.rate);
  if (sum (rates(:,1) == 0) < 2)
    % Two branches meet at a hit of a sampled one.
    body.sample_times(end+1:numel (body.blocks),:) = 0;
    body.sample_times(conflict,:) = common_clock (rates(rates(:,1) > 0,:));
  endif
endfunction

function count = merged_branches (body)
  % The data inputs of a Merge body that also has its control inputs
  % (resolve_merges), or 0 for the plain interface.
  names = {body.blocks.name};
  count = sum (strncmp (names, 'Last ', 5));
  if (count == 0 && any (strcmp (names, 'Active')))
    count = sum (strcmp ({body.blocks.type}, 'Inport')) / 2;
  endif
endfunction

function model = resolve_merges (model, strict, resolver = [], step = NaN, prefix = [])
  % Merge copies whichever subsystem ran last. RESOLVER gives the clocks of
  % the branches; the body of a unit has none, since every block in it runs
  % whenever the unit does.
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    meta = block_meta (model.blocks(id));
    if (isempty (meta) || strcmp (meta_kind (meta), 'SubSystem'))
      inner = resolver;
      if (is_action_block (model.blocks(id))), inner = []; endif
      model.blocks(id).value = resolve_merges (model.blocks(id).value, strict, inner, step, [prefix id]);
    elseif (strcmp (meta_kind (meta), 'Merge'))
      try
        model = resolve_merge (model, id, resolver, step, prefix);
      catch err
        if (strict), rethrow (err); endif
      end_try_catch
    endif
  endfor
endfunction

function model = resolve_merge (model, id, resolver, step, prefix)
  block = model.blocks(id);
  count = sum (strcmp ({block.value.blocks.type}, 'Inport'));
  edges = ob_edges (model);
  rates = zeros (numel (model.blocks), 2);
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), rates = model.sample_times; endif
  wires = zeros (0, 4);
  sources = zeros (count, 2);
  selected = idle = enabled = false (1, count);
  output_rates = gates = NaN (count, 2);
  for k = 1:count
    into = find (edges(:,3) == id & edges(:,4) == k);
    if (isempty (into))
      error ('ob_simulink:ActionConnection', 'Input %d of Merge block %s is not connected', k, block.name);
    endif
    source = edges(into(1),1);
    sources(k,:) = edges(into(1),1:2);
    core = model.blocks(source);
    mode = 'virtual';
    if (strcmp (core.type, 'Subsystem') && ! is_masked (core) && ! is_atomic_block (core) && ! is_called_block (core)), mode = ob_execution_mode (core.value); endif
    if (strcmp (mode, 'virtual') || ob_is_resettable_mode (mode))
      error ('ob_simulink:ActionConnection', ...
             'Input %d of Merge block %s must come directly from an action, enabled or triggered subsystem', k, block.name);
    elseif (sum (edges(:,1) == source & edges(:,2) == sources(k,2)) > 1)
      error ('ob_simulink:ActionConnection', 'The signal into input %d of Merge block %s cannot branch', k, block.name);
    endif
    policy = conditional_outputs (core.value).execution.outputs;
    if (iscell (policy)), policy = policy{sources(k,2)}; endif
    if (strcmp (policy, 'reset'))
      error ('ob_simulink:ActionConnection', ...
             'Input %d of Merge block %s comes from an output that resets when disabled; use held', k, block.name);
    endif
    selected(k) = is_action_block (core);
    idle(k) = is_idle_block (core);
    first = sum (strcmp ({core.value.blocks.type}, 'Inport')) + 1;
    ports = first:ob_block_ports (core);
    for port = ports
      into = find (edges(:,3) == source & edges(:,4) == port);
      if (isempty (into))
        error ('ob_simulink:ActionConnection', 'The control port of %s, merged by %s, is not connected', core.name, block.name);
      endif
      wires(end+1,:) = [edges(into(1),1:2) id count+rows(wires)+1];
    endfor
    options = ob_execution_options (core.value, false);
    record = struct ('mode', options.mode, 'initial_control', options.initial_control, 'control', options.control);
    rate = rates(source,:);
    if (! isempty (resolver) && rate(1) == 0)
      % With sampled controls a branch updates its output at the hits of
      % that output. A continuous control is located between the hits.
      clocks = resolver ([prefix source], sources(k,2));
      controls = zeros (0, 2);
      for wire = wires(end-numel (ports)+1:end,1:2)', controls(end+1,:) = resolver ([prefix wire(1)], wire(2)); endfor
      enabled(k) = strcmp (mode, 'enabled');
      gates(k,:) = controls(end,:);
      if (enabled(k)), output_rates(k,:) = merged_output_rate (core.value, sources(k,2), clocks, [prefix source], resolver);
      else
        clocks = [clocks; controls];
        if (! selected(k)), output_rates(k,:) = gates(k,:); endif
      endif
      if (all (isfinite (clocks(:,1)) & clocks(:,1) > 0)), rate = clocks(1,:); endif
    elseif (! isempty (resolver) && ! selected(k)), output_rates(k,:) = rate;
    endif
    branches(k) = struct ('execution', record, 'controls', numel (ports), 'rate', rate);
  endfor
  % An idle branch never runs, so it may be any action subsystem.
  if (any (selected) && ! all (selected)), mixed = true;
  else
    used = wires(1:0,1:2);
    if (any (selected)), used = wires(! idle,1:2); endif
    mixed = numel (unique (used(:,1))) > 1 || numel (unique (used(:,2))) != rows (used);
  endif
  if (mixed)
    error ('ob_simulink:ActionConnection', ...
           'The inputs of Merge block %s must be different branches of one If or Switch Case block, or enabled and triggered subsystems', ...
           block.name);
  elseif (rows (unique (sources(:,1))) != count)
    error ('ob_simulink:ActionConnection', 'The inputs of Merge block %s must come from different subsystems', block.name);
  endif
  common = merged_rate (output_rates, gates, step, block.name);
  text = strtrim (block.simulink.Params.InitialOutput);
  initial = 0;
  if (! strcmp (text, '[]')), initial = evaluate (text, 'Merge', 'InitialOutput'); endif
  if (! isnumeric (initial) || ! isreal (initial) || isempty (initial) || any (! isfinite (initial(:))))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Merge InitialOutput must be finite and real');
  endif
  % Simulink ignores the InitialOutput of a merged Outport.
  for k = 1:count
    body = conditional_outputs (model.blocks(sources(k,1)).value);
    body.execution.initial_outputs{sources(k,2)} = initial;
    if (enabled(k) && isinf (output_rates(k,1)) && isfinite (common(1)) && common(1) > 0)
      % A branch that only constants feed runs with the others.
      port = find (strcmp ({body.blocks.type}, 'Outport'));
      port = port([body.blocks(port).value] == sources(k,2));
      wire = ob_edges (body)(ob_edges (body)(:,3) == port,1:2);
      if (rows (wire) == 1)
        body = hold_output (body, wire(1), wire(2), common, port, initial);
        branches(k).rate = common;
      endif
    endif
    model.blocks(sources(k,1)).value = body;
  endfor
  if (all (selected))
    source = sources(find (! idle, 1),1);
    if (isempty (source)), source = sources(1,1); endif
    rate = model.blocks(source).simulink.ActionRate;
    model.blocks(id).value = merge_body (count, rate, rate(2) > 0 && any (initial(:) != 0));
  else
    [body, chosen] = recent_branch (branches, true);
    model.blocks(id).value = ob_builder_block (body, 'Outport', 1, 'y', .9, .5, chosen);
    model.blocks(id).value.sample_times(end+1:numel (model.blocks(id).value.blocks),:) = 0;
  endif
  model.edges = [edges; wires];
endfunction

function rate = merged_output_rate (body, port, rate, prefix, resolver)
  % NaN from the resolver means no known clock; a Constant has none at all.
  id = find (strcmp ({body.blocks.type}, 'Outport'));
  id = id([body.blocks(id).value] == port);
  inner = resolver ([prefix id], 1);
  if (isinf (inner(1))), rate = inner; endif
endfunction

function common = merged_rate (rates, gates, step, name)
  % The branches of a Merge block must have one sample time. Branches that
  % only constants feed follow the others, or the control of the first one.
  common = [NaN NaN];
  known = rates(isfinite (rates(:,1)),:);
  if (isfinite (step)), known(known(:,1) == 0,1) = step; endif
  known = unique (known, 'rows');
  if (rows (known) > 1)
    error ('ob_simulink:InconsistentSampleTimes', ...
           'The inputs of Merge block %s have different sample times: [%g %g] and [%g %g]', name, known(1,:), known(2,:));
  elseif (! isempty (known)), common = known;
  elseif (all (isinf (rates(:,1)))), common = gates(1,:);
  endif
endfunction

function model = align_sample_times (model, start)
  % Simulink counts every sample time from zero; the native clocks of the
  % executable copy count from the start of the run. Give each clock the
  % offset at which it first reaches START, and hold the output of every
  % block at zero until its own first hit. Declared rates have already been
  % resolved, so comparisons between them never see the shifted offsets.
  if (! ob_r2026b ()), return; endif
  [moved, late] = clock_changes (model, start);
  if (late), model = hold_late_outputs (model, start); endif
  if (moved), model = shift_clocks (model, start); endif
  if (late)
    model = ob_expand_initial_outputs (model, [], true);
    check_fir_dimensions (model);
  endif
endfunction

function offset = clock_phase (rate, start)
  % Time from START to the first hit of each [period offset] row, or 0 when
  % a hit falls on START. Keep the declared offset when it is unchanged.
  periods = rate(:,1);
  cycles = (start - rate(:,2)) ./ periods;
  tolerance = min (1/16, 8 * eps (max (1, abs (cycles))));
  near = abs (cycles - round (cycles)) <= tolerance;
  offset = rate(:,2) + (floor (cycles) + 1) .* periods - start;
  offset(near) = 0;
  offset(offset >= periods) = 0;
  if (start == 0), offset = rate(:,2); endif
endfunction

function [moved, late] = clock_changes (model, start)
  moved = late = false;
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times))
    rates = model.sample_times(model.sample_times(:,1) > 0,:);
    offsets = clock_phase (rates, start);
    moved = any (offsets != rates(:,2));
    late = any (offsets > 0);
  endif
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    [inner_moved, inner_late] = clock_changes (model.blocks(id).value, start);
    moved = moved || inner_moved;
    late = late || inner_late;
  endfor
endfunction

function model = shift_clocks (model, start)
  if (isfield (model, 'signal_spec') && isfield (model.signal_spec, 'rate') && model.signal_spec.rate(1) > 0)
    model.signal_spec.rate(2) = clock_phase (model.signal_spec.rate, start);
  endif
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times))
    sampled = model.sample_times(:,1) > 0;
    model.sample_times(sampled,2) = clock_phase (model.sample_times(sampled,:), start);
  endif
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    if (isfield (block, 'simulink') && isstruct (block.simulink))
      % These records are compared with the clocks of the executable copy.
      for name = {'ActionRate', 'CallRate', 'TransferRate', 'WorkspaceRate'}
        if (isfield (block.simulink, name{1}))
          rate = block.simulink.(name{1});
          if (isfinite (rate(1)) && rate(1) > 0)
            model.blocks(id).simulink.(name{1})(2) = clock_phase (rate, start);
          endif
        endif
      endfor
    endif
    if (strcmp (block.type, 'Subsystem')), model.blocks(id).value = shift_clocks (block.value, start); endif
  endfor
endfunction

function model = hold_late_outputs (model, start, inputs = [])
  % Sample each output that would be nonzero before its first hit. INPUTS
  % holds the clocks of the data ports of a conditional body.
  graph = clock_graph (model, inputs, @common_clock);
  [flat, ~, paths] = ob_compile_model (model, true);
  rates = fill_clocks (flat, graph, paths, model);
  % The bodies of conditional subsystems keep their own clocks. An action
  % or periodic atomic body runs as one unit at the clock of its outputs.
  for id = find (strcmp ({flat.blocks.type}, 'Conditional Subsystem'))
    body = flat.blocks(id).value;
    mode = ob_execution_mode (body);
    if (! isempty (action_rate_at (model, paths{id})) || ! (strcmp (mode, 'enabled') || ob_is_resettable_mode (mode))), continue; endif
    [~, late] = clock_changes (body, start);
    if (late)
      data = graph.sources{id}(1:end-1);
      owner = paths{id}(1:end-1);
      parent = ob_model_at (model, owner(1:end-1));
      parent.blocks(owner(end)).value = hold_late_outputs (body, start, rates(data,:));
      model = ob_set_model_at (model, owner(1:end-1), parent);
    endif
  endfor
  if (! strcmp (ob_execution_mode (model), 'virtual')), model = split_initial_outputs (model, start, rates, paths); endif
  [outputs, owners] = library_outputs (model, graph.map);
  quiet = silent_outputs (flat, graph.sources, outputs);
  for k = 1:numel (outputs)
    path = owners{k}{1}; port = owners{k}{2};
    parent = ob_model_at (model, path(1:end-1));
    rate = rates(outputs(k),:);
    meta = block_meta (parent.blocks(path(end)));
    % The output of a transfer has its declared rate.
    if (isfield (meta, 'TransferRate') && meta.TransferRate(1) > 0), rate = meta.TransferRate; endif
    late = isfinite (rate(1)) && rate(1) > 0 && clock_phase (rate, start) > 0;
    if (late && ! isempty (meta) && strcmp (meta_kind (meta), 'Selector') && isfield (parent.blocks(path(end)).value, 'signal_spec'))
      % It reads its index from the first hit on.
      parent.blocks(path(end)).value.signal_spec.first = start + clock_phase (rate, start) - 1e-9 * rate(1);
      model = ob_set_model_at (model, path(1:end-1), parent);
    endif
    if (! late || quiet(outputs(k))), continue; endif
    parent = hold_output (parent, path(end), port, rate);
    model = ob_set_model_at (model, path(1:end-1), parent);
  endfor
endfunction

function model = split_initial_outputs (model, start, rates, paths)
  % An output with InitialOutput [] shows the constant that drives it (see
  % conditional_outputs). The runtime starts the block before the Outport at
  % that value, so give a constant with a late first hit a hold of its own
  % there. The other readers of the constant see zero until the hit.
  for id = find (strcmp ({model.blocks.type}, 'Outport'))
    meta = block_meta (model.blocks(id));
    if (isempty (meta) || ! isfield (meta.Params, 'InitialOutput') || ! strcmp (strtrim (meta.Params.InitialOutput), '[]')), continue; endif
    if (isempty (initial_source ({model}, [], id, 1)) || ! isempty (initial_source ({model}, [], id, 1, start))), continue; endif
    rate = rates(cellfun (@(path) isequal (path, id), paths),:);
    if (rows (rate) != 1 || ! isfinite (rate(1)) || rate(1) <= 0), continue; endif
    wire = ob_edges (model);
    wire = wire(wire(:,3) == id,:);
    model = hold_output (model, wire(1), wire(2), rate, id);
  endfor
endfunction

function rates = fill_clocks (flat, graph, paths, model)
  % A stateless block runs at the common clock of its inputs. The clock
  % graph leaves Function blocks and some sources open.
  rates = graph.rates;
  open = isnan (rates(:,1))';
  states = false (size (open));
  for id = find (strcmp ({flat.blocks.type}, 'Unit Delay') & flat.sample_times(:,1)' == 0 & open)
    % A Memory block runs at every major step.
    meta = block_meta (ob_model_at (model, paths{id}(1:end-1)).blocks(paths{id}(end)));
    states(id) = ! isempty (meta) && strcmp (meta_kind (meta), 'Memory') ...
                 && ! (isfield (meta, 'InheritState') && meta.InheritState);
  endfor
  source = cellfun (@isempty, graph.sources(:))';
  rates(open & (states | source),:) = 0;
  open &= ! (states | source);
  for pass = 1:2
    % Repeat without the unknown inputs once only loops are left.
    do
      changed = false;
      for id = find (open)
        into = rates(graph.sources{id},:);
        if (pass == 1 && any (isnan (into(:,1)))), continue; endif
        into = into(isfinite (into(:,1)),:);
        if (pass == 2 && isempty (into)), continue; endif
        if (isempty (into)), rates(id,:) = [Inf 0]; else rates(id,:) = common_clock (into); endif
        open(id) = false; changed = true;
      endfor
    until (! changed)
  endfor
endfunction

function yes = inside_library (model, path)
  yes = false;
  for id = path(1:end-1)
    if (is_masked (model.blocks(id))), yes = true; return; endif
    model = model.blocks(id).value;
  endfor
endfunction

function [nodes, owners] = library_outputs (model, map)
  % The node that drives each output of a library block, or of a subsystem
  % that runs as a unit, and the [path, port] of that output.
  nodes = []; owners = {};
  for item = map
    if (isempty (item.outputs) || any (item.path == 0) || inside_library (model, item.path)), continue; endif
    diagram = ob_model_at (model, item.path(1:end-1));
    block = diagram.blocks(item.path(end));
    if (any (strcmp (block.type, {'Inport', 'Outport', 'Goto', 'From', 'Scope', 'Constant'}))), continue; endif
    if (strcmp (block.type, 'Subsystem') && ! is_masked (block) && strcmp (ob_execution_mode (block.value), 'virtual')), continue; endif
    meta = block_meta (block);
    if (! isempty (meta) && any (strcmp (meta_kind (meta), {'If', 'SwitchCase', 'FunctionCallGenerator', 'ResetEdge'}))), continue; endif
    for port = 1:numel (item.outputs)
      nodes(end+1) = item.outputs(port);
      owners{end+1} = {item.path, port};
    endfor
  endfor
endfunction

function quiet = silent_outputs (flat, sources, held)
  % Nodes that stay zero until their first hit. Assume that every node does
  % and remove the others; a library output (HELD) that is removed will be
  % sampled, so the blocks after it still read zero.
  n = numel (flat.blocks);
  quiet = true (1, n);
  sampled = false (1, n); sampled(held) = true;
  zero = @(value) isnumeric (value) && ! any (value(:));
  do
    previous = quiet;
    for id = 1:n
      block = flat.blocks(id);
      into = sources{id};
      fed = quiet(into) | sampled(into);
      switch (block.type)
        case {'Unit Delay', 'Discrete Integrator', 'Rate Transition'}
          quiet(id) = flat.sample_times(id,1) > 0 && zero (block.value);
        case 'Constant', quiet(id) = zero (block.value);
        case {'Gain', 'Sum', 'Product', 'Inport', 'Outport', 'Scope'}, quiet(id) = ! isempty (into) && all (fed);
        case 'Conditional Output'
          body = flat.blocks(into(1)).value;
          quiet(id) = zero (ob_execution_options (body, false).initial_outputs{block.value});
        case 'Switch', quiet(id) = numel (into) == 3 && all (fed([1 3]));
        otherwise, quiet(id) = false;
      endswitch
    endfor
  until (isequal (quiet, previous))
endfunction

function model = hold_output (model, id, port, rate, target = [], initial = 0)
  % Hold one output, or only its wire to TARGET. The hold needs the metadata
  % of a Zero-Order Hold to take its width from the signal
  % (ob_expand_initial_outputs).
  model.edges = ob_edges (model);
  wires = model.edges(:,1) == id & model.edges(:,2) == port;
  if (! isempty (target)), wires &= model.edges(:,3) == target; endif
  if (! any (wires)), return; endif
  if (! isfield (model, 'sample_times') || isempty (model.sample_times)), model.sample_times = zeros (numel (model.blocks), 2); endif
  last = numel (model.blocks) + 1;
  gate = leaf ('Rate Transition', initial, [model.blocks(id).name ' first hit'], model.blocks(id).x, model.blocks(id).y);
  gate.simulink = struct ('BlockType', 'ZeroOrderHold', 'Kind', 'ZeroOrderHold', 'SignalHelper', true, ...
                          'Params', struct ('SampleTime', sprintf ('[%.17g %.17g]', rate)));
  model.blocks = ob_store_meta_block (model.blocks, last, gate);
  model.edges(wires,1) = last;
  model.edges(wires,2) = 1;
  model.edges(end+1,:) = [id port last 1];
  model.sample_times(last,:) = rate;
endfunction

function model = remove_signal_helpers (model)
  % Undo hold_output, sample_resets, the blocks that give vectors their
  % shape (ob_expand_initial_outputs) and those that make a vector of a bus
  % (ob_resolve_buses) in a loaded diagram.
  if (! isfield (model.blocks, 'simulink')), return; endif
  helper = cellfun (@(meta) isstruct (meta) && (isfield (meta, 'SignalHelper') || isfield (meta, 'ResetMode')), {model.blocks.simulink});
  if (! any (helper)), return; endif
  edges = ob_edges (model);
  for id = find (helper)
    from = find (edges(:,3) == id & edges(:,4) == 1, 1);
    into = edges(:,1) == id;
    if (isfield (model.blocks(id).simulink, 'ResetMode'))
      target = edges(find (into, 1),3);
      if (strcmp (model.blocks(target).type, 'Limited Integrator'))
        model.blocks(target).value.reset = model.blocks(id).simulink.ResetMode;
      else
        model.blocks(target).value.execution.mode = model.blocks(id).simulink.ResetMode;
      endif
    endif
    edges(into,1:2) = repmat (edges(from,1:2), sum (into), 1);
    edges(from,:) = [];
    model.blocks(id).simulink = hidden_meta ();
  endfor
  model.edges = edges;
  model = remove_hidden (model);
endfunction

function [model, options] = prepare_solver (model, options, crossings, controls = true)
  if (! ob_r2026b ()), return; endif
  if (! fixed_solver (options.solver)), model = direct_steps (model); endif
  if (ob_has_continuous (model)), model = evaluate_between_steps (model); endif
  if (locates_events (model, options, crossings))
    % A variable-step solver locates the instant at which a continuously
    % evaluated If or Switch Case changes its choice, as in Simulink.
    [model, located] = locate_diagram (model, strcmpi (crossings, 'EnableAll'));
    options.zero_crossings = options.zero_crossings || located;
  endif
  % Splitting copies the timing of the controls, so it comes last.
  if (controls)
    [model, options] = locate_controls (model, options, crossings);
    model = open_feedback (model, options);
  endif
endfunction

function model = open_feedback (model, options)
  if (ob_r2026b ()), model = split_feedback (inherit_unit_clocks (model), fixed_solver (options.solver)); endif
endfunction

function model = inherit_unit_clocks (model)
  % Every block of an action or periodic atomic body runs at the clock of
  % that subsystem (check_body_clock). A second, equal clock inside it would
  % also evaluate the body between its hits, with the inputs of that time.
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    if (is_masked (model.blocks(id))), continue; endif
    model.blocks(id).value = inherit_unit_clocks (model.blocks(id).value);
    if (is_action_block (model.blocks(id)) && model.blocks(id).simulink.ActionRate(1) > 0 ...
        && isequal (ob_sample_times (model)(id,:), model.blocks(id).simulink.ActionRate))
      model.blocks(id).value = drop_clock (model.blocks(id).value, model.blocks(id).simulink.ActionRate);
    endif
  endfor
endfunction

function body = drop_clock (body, rate)
  states = ismember ({body.blocks.type}, {'Unit Delay', 'Discrete Integrator', 'Rate Transition'});
  if (isfield (body, 'sample_times') && ! isempty (body.sample_times))
    same = states(:) & all (body.sample_times == rate, 2);
    body.sample_times(same,:) = 0;
  endif
  for id = find (strcmp ({body.blocks.type}, 'Subsystem'))
    if (strcmp (ob_execution_mode (body.blocks(id).value), 'virtual'))
      body.blocks(id).value = drop_clock (body.blocks(id).value, rate);
    endif
  endfor
endfunction

function model = split_feedback (model, fixed)
  % Port widths cannot follow a loop through a unit. Infer them again on the
  % split copy, and rebuild that copy if they change any original block.
  split = ob_split_feedback (model, fixed);
  if (isequaln (split, model)), return; endif
  for pass = 1:10
    sized = join_feedback (ob_expand_initial_outputs (split, [], true));
    if (isequaln (sized, model)), break; endif
    model = sized;
    split = ob_split_feedback (model, fixed);
  endfor
  model = split;
endfunction

function model = join_feedback (model)
  model = ob_join_feedback (model);
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    model.blocks(id).value = join_feedback (model.blocks(id).value);
  endfor
endfunction

function yes = locates_events (model, options, crossings)
  yes = ob_r2026b () && ! fixed_solver (options.solver) && ! strcmpi (crossings, 'DisableAll');
  if (! yes || strcmpi (crossings, 'EnableAll')), return; endif
  % By default, a model with a block that event location rejects keeps
  % testing its controls at the accepted times. EnableAll reports the block.
  try
    ob_require_runtime_support (model, struct ('zero_crossings', true));
  catch
    yes = false;
  end_try_catch
endfunction

function solver_step_warning (model, label = '')
  % Simulink advances the states of a loop at each step that its
  % variable-step solver chooses; here they advance at the output times.
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    block = model.blocks(id);
    if (is_masked (block)), continue; endif
    name = [label block.name];
    % Blocks inside a generated body, such as a For Each, have no metadata.
    if (isfield (block, 'simulink') && isfield (block.simulink, 'InputClock') && ! (isfinite (block.simulink.ActionRate(1)) && block.simulink.ActionRate(1) > 0) ...
        && (any (strcmp ({block.value.blocks.type}, 'Unit Delay')) || stops (model, id)))
      warning ('ob_simulink:SolverStepStates', ...
               ['sim: %s has no sampled input, so in Simulink its states and output advance at every step of the variable-step solver; ' ...
                'here they advance at the output times. Use a fixed-step solver or a sampled input'], name);
    endif
    solver_step_warning (block.value, [name '/']);
  endfor
endfunction

function yes = stops (model, id)
  % Can the initial condition of loop ID change during the run?
  edges = ob_edges (model);
  [~, ~, control] = ob_block_ports (model.blocks(id));
  source = edges(edges(:,3) == id & edges(:,4) == control,1);
  yes = strcmp (model.blocks(source).type, 'Function') ...
        && ! strcmp (model.blocks(edges(edges(:,3) == source,1)).type, 'Constant');
endfunction

function unlocated_warning (model, options, crossings)
  % Say when a block that event location rejects makes the results coarser.
  if (! ob_r2026b () || fixed_solver (options.solver) || strcmpi (crossings, 'DisableAll') ...
      || locates_events (model, options, crossings))
    return;
  endif
  [~, choices] = locate_diagram (model, false);
  [~, controls] = locate_subsystems (model, false);
  if (choices || controls)
    warning ('ob_simulink:UnlocatedControls', ...
             ['sim: a Transport Delay or Limited Integrator prevents locating the instants at which subsystems switch; ' ...
              'they switch at output times. Closer OutputTimes reduce the error']);
  endif
endfunction

function [model, options, located] = locate_controls (model, options, crossings)
  % Locate the instants at which continuous signals enable, trigger or
  % reset a subsystem, also between the requested output times.
  located = false;
  if (! locates_events (model, options, crossings)), return; endif
  [model, located] = locate_subsystems (model, strcmpi (crossings, 'EnableAll'));
  options.zero_crossings = options.zero_crossings || located;
endfunction

function [model, located] = locate_subsystems (model, all_blocks)
  located = false;
  chosen = false (1, numel (model.blocks));
  rates = zeros (numel (model.blocks), 2);
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), rates = model.sample_times; endif
  subsystems = find (strcmp ({model.blocks.type}, 'Subsystem'));
  for id = subsystems
    block = model.blocks(id);
    % A sampled control changes only at its own hits.
    if (is_masked (block) || rates(id,1) != 0), continue; endif
    child = block.value;
    mode = ob_execution_mode (child);
    if (is_action_block (block))
      if (block.simulink.ActionRate(1) != 0), continue; endif
    elseif (! strcmp (mode, 'virtual') && (all_blocks || local_crossings (child)) ...
            && strcmp (ob_execution_options (child, false).control, 'sampled'))
      child = continuous_control (child, mode);
      child.simulink_located = true;
      chosen(id) = located = true;
    endif
    if (strcmp (mode, 'virtual') || strcmp (mode, 'enabled') || ob_is_resettable_mode (mode))
      [child, inner] = locate_subsystems (child, all_blocks);
      located = located || inner;
    endif
    model.blocks(id).value = child;
  endfor
  % The records of a Merge run together with the branches they follow.
  edges = ob_edges (model);
  for id = subsystems
    meta = block_meta (model.blocks(id));
    if (isempty (meta) || ! strcmp (meta_kind (meta), 'Merge')), continue; endif
    names = {model.blocks(id).value.blocks.name};
    for k = 1:sum (strncmp (names, 'Last ', 5))
      if (! chosen(edges(find (edges(:,3) == id & edges(:,4) == k, 1),1))), continue; endif
      for last = find (ismember (names, {sprintf('Last %d', k), sprintf('Enabled %d', k)}))
        if (ob_sample_times (model.blocks(id).value)(last,1) > 0), continue; endif
        record = model.blocks(id).value.blocks(last).value;
        model.blocks(id).value.blocks(last).value = continuous_control (record, ob_execution_mode (record));
      endfor
    endfor
  endfor
endfunction

function child = continuous_control (child, mode)
  child.execution.control = 'continuous';
  if (any (strcmp (mode, {'rising','falling','either'}))), child.simulink_trigger = true; endif
endfunction

function yes = local_crossings (child)
  % An enabled and triggered body runs at its trigger edges, so only the
  % Trigger port's ZeroCross setting decides whether they are located.
  yes = ! isfield (child, 'simulink_unlocated');
  if (! yes && ob_is_combined_mode (ob_execution_mode (child)))
    yes = ! any (strcmp (child.simulink_unlocated, 'TriggerPort'));
  endif
endfunction

function model = evaluate_between_steps (model)
  % Simulink evaluates an active enabled or resettable body at every solver
  % stage, so that an Integrator after it sees a continuous signal. The
  % native runtimes do this for bodies with a continuous state; an unused
  % zero state extends it to stateless ones. A Merge remembers its active
  % branch between steps and must not be evaluated there.
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    if (is_masked (model.blocks(id))), continue; endif
    body = model.blocks(id).value;
    mode = ob_execution_mode (body);
    if (isfield (model, 'sample_times') && rows (model.sample_times) >= id && model.sample_times(id,1) > 0), continue; endif
    if (strcmp (mode, 'virtual'))
      body = evaluate_between_steps (body);
    elseif (strcmp (mode, 'enabled') || strncmp (mode, 'reset_', 6))
      body = evaluate_between_steps (body);
      if (! ob_has_continuous (body))
        body = append_stage_state (body);
      endif
    endif
    model.blocks(id).value = body;
  endfor
endfunction

function body = append_stage_state (body)
  last = numel (body.blocks) + 2;
  types = {'Constant', 'Integrator'};
  names = {'Solver stages input', 'Solver stages'};
  for k = 1:2
    body.blocks(last-2+k).type = types{k};
    body.blocks(last-2+k).value = 0;
    body.blocks(last-2+k).name = names{k};
    body.blocks(last-2+k).x = k / 3;
    body.blocks(last-2+k).y = 0;
    body.blocks(last-2+k).simulink = hidden_meta ();
  endfor
  body.edges = [ob_edges(body); last-1, 1, last, 1];
  if (isfield (body, 'sample_times') && ! isempty (body.sample_times)), body.sample_times(last,2) = 0; endif
endfunction

function [model, located] = locate_diagram (model, all_blocks)
  located = false;
  edges = ob_edges (model);
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    meta = block_meta (model.blocks(id));
    if (! isempty (meta) && strcmp (meta_kind (meta), 'Merge'))
      if (! any (strcmp ({model.blocks(id).value.blocks.name}, 'Active')) || ! located_source (model, edges, id, all_blocks)), continue; endif
      model.blocks(id).value = located_merge_body (sum (edges(:,3) == id) / 2);
      located = true;
    elseif (! isempty (meta) && ! strcmp (meta_kind (meta), 'SubSystem'))
      if (! any (strcmp (meta_kind (meta), {'If', 'SwitchCase'})) ...
          || ! (all_blocks || is_true (meta.Params.ZeroCross)))
        continue;
      endif
      for target = unique (edges(edges(:,1) == id, 3))'
        if (! is_action_block (model.blocks(target)) || model.blocks(target).simulink.ActionRate(1) != 0), continue; endif
        model.blocks(target).value.execution.control = 'continuous';
        located = true;
      endfor
    else
      % A triggered or clocked body changes its choices only when it runs.
      mode = ob_execution_mode (model.blocks(id).value);
      if (! (any (strcmp (mode, {'virtual', 'enabled'})) || ob_is_resettable_mode (mode)) ...
          || (isfield (model, 'sample_times') && rows (model.sample_times) >= id && model.sample_times(id,1) > 0))
        continue;
      endif
      [model.blocks(id).value, inner] = locate_diagram (model.blocks(id).value, all_blocks);
      located = located || inner;
    endif
  endfor
endfunction

function yes = located_source (model, edges, id, all_blocks)
  % A Merge switches at the same located instants as its branches.
  yes = false;
  count = sum (edges(:,3) == id) / 2;
  for k = 1:count
    branch = model.blocks(edges(find (edges(:,3) == id & edges(:,4) == k, 1),1));
    if (is_idle_block (branch)), continue; endif
    selector = model.blocks(edges(find (edges(:,3) == id & edges(:,4) == count + k, 1),1));
    yes = is_action_block (branch) && branch.simulink.ActionRate(1) == 0 ...
          && (all_blocks || is_true (selector.simulink.Params.ZeroCross));
    return;
  endfor
endfunction

function rate = action_rate_at (model, location)
  % The assigned clock of an action subsystem core, or [] for other cores.
  rate = [];
  path = location(1:end-1);
  block = ob_model_at (model, path(1:end-1)).blocks(path(end));
  if (is_action_block (block) && ! isnan (block.simulink.ActionRate(1))), rate = block.simulink.ActionRate; endif
endfunction

function model = seed_inherited_clocks (model, step, fastest, major_clock)
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    if (isfield (block, 'simulink') && isfield (block.simulink, 'ConstantRate'))
      if (! major_clock), model.blocks(id).simulink.ConstantRate = fastest; endif
    elseif (isfield (block, 'simulink') && isfield (block.simulink, 'ContinuousInputStep'))
      model.blocks(id).simulink.ContinuousInputStep = step;
      if (isfield (block.simulink, 'ConstantInputRate')), model.blocks(id).simulink.ConstantInputRate = fastest; endif
      if (major_clock && any (strcmp (meta_kind (block.simulink), {'Sin', 'Step'})))
        % They run at every step of the solver, like a continuous source.
        model.blocks(id).simulink.ConstantInputRate = [0 0];
      endif
    elseif (strcmp (block.type, 'Subsystem'))
      meta = block_meta (block);
      if (isempty (meta) || strcmp (meta_kind (meta), 'SubSystem'))
        model.blocks(id).value = seed_inherited_clocks (block.value, step, fastest, major_clock);
      endif
    endif
  endfor
endfunction

function yes = has_major_clock (model)
  [~, fastest] = discrete_times (model);
  yes = isempty (fastest) || fastest(1) == 0;
endfunction

function model = move_clocks (model, rate)
  % Give RATE to every clock in a library body with one sample time.
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times))
    clocked = model.sample_times(:,1) > 0;
    model.sample_times(clocked,:) = repmat (rate, nnz (clocked), 1);
  endif
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    model.blocks(id).value = move_clocks (model.blocks(id).value, rate);
  endfor
endfunction

function rate = state_clock (model)
  % The clock of a library body with one sample time, or [] without one.
  rate = [];
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times))
    rate = model.sample_times(find (model.sample_times(:,1) > 0, 1),:);
  endif
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    if (! isempty (rate)), return; endif
    rate = state_clock (model.blocks(id).value);
  endfor
endfunction

function clocks = library_clocks (graph, model, target)
  % Compiled sample times of a block of clock_parameter: its clock, that of
  % a continuous input it also reads, and that of the constants in its mask.
  block = ob_model_at (model, target(1:end-1)).blocks(target(end));
  clocks = state_clock (block.value);
  clocked = ! isempty (clocks);
  if (! clocked)
    clocks = block_clocks (graph, target);
    clocks = clocks(isfinite (clocks(:,1)),:);
  endif
  kind = meta_kind (block_meta (block));
  edges = ob_edges (ob_model_at (model, target(1:end-1)));
  inputs = zeros (0, 2);
  for edge = edges(edges(:,3) == target(end),:)'
    inputs(end+1,:) = graph_output_rate (graph, [target(1:end-1) edge(1)], edge(2));
  endfor
  reading = {'DetectChange', 'DetectIncrease', 'DetectDecrease', 'DetectRisePositive', 'DetectRiseNonnegative', ...
             'DetectFallNegative', 'DetectFallNonpositive', 'UnitDelayEnabled', 'UnitDelayResettable', 'MinMaxRunningResettable'};
  if (clocked && any (strcmp (kind, reading)) && any (inputs(:,1) == 0)), clocks = [0 0; clocks]; endif
  clocks = [clocks; constant_parts(kind, inputs, any (clocks(:,1) == -1))];
endfunction

function clocks = constant_parts (kind, inputs, called = false)
  % The compiled sample times of the constants in the mask of a block.
  % CALLED: the block runs on events.
  clocks = zeros (0, 2);
  crossing = any (strcmp (kind, {'DetectRisePositive', 'DetectRiseNonnegative', 'DetectFallNegative', 'DetectFallNonpositive'}));
  if (any (strcmp (kind, {'UnitDelayResettable', 'MinMaxRunningResettable', 'CounterFreeRunning', 'CounterLimited', ...
                          'RepeatingSequenceStair'})) || (crossing && any (isinf (inputs(:,1)))))
    clocks = [Inf 0];
  endif
  if (crossing && ! called), clocks(end+1,:) = [Inf Inf]; endif
endfunction

function [model, settled] = settle_clocks (model, resolver, strict, major_clock = false, prefix = [])
  % Build the blocks of clock_parameter that inherit their sample time at
  % the clock that RESOLVER finds. Without a resolver the blocks belong to a
  % body that runs as a whole on events, so their states have no clock.
  % MAJOR_CLOCK: the fastest clock is the variable step of the solver. The
  % sources below then run at every step that Simulink's solver takes.
  settled = false;
  sources = {'UniformRandomNumber', 'RandomNumber', 'DigitalClock', 'DiscretePulseGenerator'};
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    block = model.blocks(id);
    if (waits_for_clock (block))
      meta = block_meta (block);
      kind = meta_kind (meta);
      continuous = strcmp (kind, 'Constant') && evaluate (meta.Params.SampleTime, kind, 'SampleTime')(1) == 0;
      if (strict && major_clock && (continuous || any (strcmp (kind, sources))))
        error ('ob_simulink:UnresolvedClock', ...
               '%s would run at every step of the variable-step solver; set its SampleTime', block.name);
      endif
      if (isempty (resolver))
        if (continuous)
          if (! strict), continue; endif
          error ('ob_simulink:ActionSampleTime', ...
                 'SampleTime 0 of %s is not allowed in a subsystem that runs on events; use -1 or inf', block.name);
        endif
        [~, body] = clocked_body (meta, 1);
        if (strcmp (kind, 'DiscreteDerivative'))
          if (! strict), continue; endif
          error ('ob_simulink:UnsupportedFeature', ...
                 '%s needs the time since its last execution; set SampleTime or move it out of the triggered subsystem', block.name);
        endif
        body = clear_clocks (body);
      else
        rate = resolver ([prefix id], 1);
        if (strcmp (kind, 'Sin') && rate(1) == 0)
          [~, model.blocks(id).value] = realize (meta, block.name, true);
          settled = true;
          continue;
        endif
        if (! isfinite (rate(1)) || rate(1) <= 0)
          if (! strict), continue; endif
          error ('ob_simulink:UnresolvedClock', 'Cannot find the sample time that %s inherits; set its sample time', block.name);
        endif
        if (strcmp (kind, 'MinMaxRunningResettable')), check_common_clock (model, id, rate, resolver, prefix); endif
        [~, body] = clocked_body (meta, rate);
      endif
      model.blocks(id).value = body;
      settled = true;
    elseif (! is_masked (block))
      inner = resolver;
      mode = ob_execution_mode (block.value);
      if (! (any (strcmp (mode, {'virtual', 'enabled'})) || ob_is_resettable_mode (mode))), inner = []; endif
      [model.blocks(id).value, found] = settle_clocks (block.value, inner, strict, major_clock, [prefix id]);
      settled = settled || found;
    endif
  endfor
endfunction

function block = clock_limiter (block, rate)
  % A Rate Limiter moves at the samples of its input, or with a continuous
  % input at every step of the solver. A constant input counts as sampled
  % at the clock that seed_inherited_clocks found.
  meta = block.simulink;
  if (isinf (rate(1)) && rate(1) > 0 && isfield (meta, 'ConstantRate')), rate = meta.ConstantRate; endif
  if (! isfinite (rate(1)) || rate(1) <= 0), rate = [0 0]; endif
  meta.Params.OctaveSampleTime = sprintf ('[%.17g %.17g]', rate);
  [~, block.value] = realize (meta, block.name);
endfunction

function model = mark_memories (model, step)
  % Tell the clock graph the step at which Memory blocks run.
  for id = 1:numel (model.blocks)
    meta = block_meta (model.blocks(id));
    if (isempty (meta) || strcmp (meta_kind (meta), 'SubSystem'))
      if (strcmp (model.blocks(id).type, 'Subsystem')), model.blocks(id).value = mark_memories (model.blocks(id).value, step); endif
    elseif (strcmp (meta_kind (meta), 'Memory'))
      model.blocks(id).simulink.MajorStep = step;
    endif
  endfor
endfunction

function yes = has_major_steps (model)
  yes = false;
  for block = model.blocks
    meta = block_meta (block);
    if ((! isempty (meta) && any (strcmp (meta_kind (meta), {'MajorStep', 'Backlash', 'SecondOrderIntegratorLimited'}))) ...
        || (strcmp (block.type, 'Subsystem') && has_major_steps (block.value)))
      yes = true;
      return;
    endif
  endfor
endfunction

function model = settle_major_steps (model, step, start, minor, strict, owner)
  % Blocks of the kind MajorStep hold their input while the solver is
  % between two steps. MINOR says whether the solver has such stages; only a
  % fixed STEP gives the hold a clock.
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    meta = block_meta (block);
    kind = '';
    if (! isempty (meta)), kind = meta_kind (meta); endif
    if (strcmp (kind, 'MajorStep') && minor)
      if (isnan (step))
        if (! strict), continue; endif
        error ('ob_simulink:UnsupportedFeature', ['%s uses the steps of the solver. In a model with continuous states it ' ...
               'needs a fixed-step solver'], owner);
      endif
      offset = mod (start, step);
      if (step - offset < 1e-9 * step), offset = 0; endif
      model.blocks(id).type = 'Rate Transition';
      model.blocks(id).value = 0;
      if (! isfield (model, 'sample_times') || isempty (model.sample_times)), model.sample_times = zeros (numel (model.blocks), 2); endif
      model.sample_times(id,:) = [step offset];
    elseif (strcmp (block.type, 'Subsystem'))
      if (strcmp (kind, 'Backlash'))
        E = @(field) evaluate (meta.Params.(field), kind, field);
        clocked = isfield (block.value, 'sample_times') && any (block.value.sample_times(:));
        if (! minor || isnan (step) || clocked), continue; endif
        block.value = ob_library_block ('SteppedBacklash', meta.Params, E);
      elseif (strcmp (kind, 'SecondOrderIntegratorLimited') && ! isnan (step))
        E = @(field) evaluate (meta.Params.(field), kind, field);
        block.value = ob_library_block ('SteppedSecondOrder', meta.Params, E);
      elseif (strcmp (kind, 'Derivative') && minor && isnan (step))
        coefficient = evaluate (meta.Params.CoefficientInTFapproximation, kind, 'CoefficientInTFapproximation');
        if (isfinite (coefficient))
          initial = 0;
          if (isfield (meta.Params, 'InitialCondition')), initial = evaluate (meta.Params.InitialCondition, kind, 'InitialCondition'); endif
          model.blocks(id).value = ob_derivative (coefficient, initial);
          continue;
        endif
      endif
      model.blocks(id).value = settle_major_steps (block.value, step, start, minor, strict, block.name);
    endif
  endfor
endfunction

function check_common_clock (model, id, rate, resolver, prefix)
  % The comparison of the input and the state in this block does not combine
  % clocks: one input must already have the fastest RATE.
  edges = ob_edges (model);
  found = false; clocked = false;
  for edge = edges(edges(:,3) == id,:)'
    source = resolver ([prefix edge(1)], edge(2));
    if (source(1) == 0), return; endif
    clocked = clocked || isfinite (source(1));
    found = found || max (abs (source - rate)) <= 8 * eps (rate(1));
  endfor
  if (clocked && ! found)
    error ('ob_simulink:InconsistentSampleTimes', ...
           'The inputs of %s have different sample times and neither is a multiple of the other', model.blocks(id).name);
  endif
endfunction

function yes = waits_for_clock (block)
  % Is the block still the placeholder of realize_clocked?
  yes = isstruct (block.value) && isfield (block.value, 'waits_for_clock');
endfunction

function model = inherit_state_rates (model, resolver, strict, prefix = [])
  % Resolve all inherited states against a single immutable graph, before
  % transfers are lowered. Event-driven subsystems advance on triggers.
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    if (strcmp (block.type, 'Step') && isfield (block, 'simulink') ...
        && isfield (block.simulink, 'ContinuousStep') && ! block.simulink.ContinuousStep)
      rate = resolver ([prefix id], 1);
      if (isfinite (rate(1)) && rate(1) > 0 && rate(2) > 0)
        % Before the first offset hit the source publishes zero, even
        % when the Step's configured initial value is nonzero.
        body = ob_builder_block ();
        body = ob_builder_block (body, 'Step', block.value, 'Change', .2, .5);
        body = ob_builder_block (body, 'Outport', 1, 'Output', .9, .5, 1);
        model.blocks(id).type = 'Subsystem';
        model.blocks(id).value = ob_hold_builder_output (body, 2, 0, rate);
      elseif (isfinite (rate(1)) && rate(1) > 0 && block.value(1) > 0)
        % A Step changes only once. Align that edge on the executable
        % copy so sparse outputs and exported code see the same hold.
        [~, hit] = ob_clock_rebase (rate, true, 0, block.value(1));
        model.blocks(id).value(1) = hit;
      endif
    elseif (isfield (block, 'simulink') && isfield (block.simulink, 'InheritInput'))
      rate = resolver ([prefix id], 1);
      if (strcmp (meta_kind (block.simulink), 'RateLimiter'))
        model.blocks(id) = clock_limiter (block, rate);
      elseif (isfinite (rate(1)) && rate(1) > 0)
        % The same block with the clock of its input as an explicit one.
        meta = block.simulink;
        meta.Params.SampleTime = sprintf ('[%.17g %.17g]', rate);
        [~, model.blocks(id).value] = realize (meta, block.name);
      endif
    elseif (isfield (block, 'simulink') && isfield (block.simulink, 'InheritState') ...
        && block.simulink.InheritState)
      if (! isempty (clock_parameter (block_meta (block)))), continue; endif    % see settle_clocks
      rate = resolver ([prefix id], 1);
      if (strcmp (block.type, 'Rate Transition'))
        % A Zero-Order Hold. Constant data need no clock.
        if (isfinite (rate(1)) && rate(1) > 0)
          if (! isfield (model, 'sample_times') || isempty (model.sample_times)), model.sample_times = zeros (numel (model.blocks), 2); endif
          model.sample_times(id,:) = rate;
        elseif (strict && ! isinf (rate(1)))
          error ('ob_simulink:UnresolvedClock', 'Cannot find the sample time that %s inherits; set its SampleTime', block.name);
        endif
        continue;
      endif
      if (strcmp (meta_kind (block.simulink), 'DiscreteIntegrator'))
        method = block.simulink.Params.IntegratorMethod;
        reset = ! strcmp (block.simulink.Params.ExternalReset, 'none');
        external = strcmp (block.simulink.Params.InitialConditionSource, 'external');
        if (external || reset || is_true (block.simulink.Params.LimitOutput) || ! strcmp (method, 'Integration: Forward Euler'))
          if (isfinite (rate(1)) && rate(1) > 0)
            initial = block.value;
            if (reset || external)
              state = find (strcmp ({initial.blocks.type}, 'Unit Delay'));
              initial = initial.blocks(state).value;
            endif
            model.blocks(id).type = 'Subsystem';
            params = block.simulink.Params;
            % No time has elapsed at the first call, which therefore
            % publishes the initial condition for every method.
            if (isfield (block.simulink, 'Called') && strncmp (method, 'Integration:', 12))
              params.InitialConditionSetting = 'Output';
            endif
            model.blocks(id).value = integrator_body (initial, rate, params);
          elseif (strict || ((reset || external) && sum (ob_edges (model)(:,3) == id) == 1+reset+external))
            % An incomplete diagram may still be wired. Never persist the
            % timing-only body as an executable integrator.
            error ('ob_simulink:UnresolvedClock', '%s requires a known discrete input clock or an explicit sample period', method);
          endif
          continue;
        endif
      endif
      if (! isfinite (rate(1)) || rate(1) <= 0), continue; endif
      if (isfield (block.value, 'fir_spec'))
        % The data input owns the clock. Each hit reads the latest weights,
        % which may change more slowly or continuously but not faster. At
        % equal periods Simulink also orders the clocks by offset.
        if (strict && strcmpi (block.value.fir_spec.source, 'Input port'))
          weights = resolver ([prefix id 2], 1);
          slack = 1e-9 * rate(1);
          faster = weights(1) < rate(1) - slack ...
                   || (weights(1) <= rate(1) + slack && weights(2) < rate(2) - slack);
          if (isfinite (weights(1)) && weights(1) > 0 && faster)
            error ('ob_simulink:InconsistentSampleTimes', ...
                   'Discrete FIR Filter %s has weights sampled at [%g %g], ahead of its data input at [%g %g]', ...
                   block.name, weights, rate);
          endif
        endif
        spec = block.value.fir_spec;
        spec.period = rate(1); spec.offset = rate(2);
        value = ob_discrete_fir ([1 0], spec.period, 0, spec.offset, spec.source);
        value.fir_spec = spec;
        model.blocks(id).value = value;
        continue;
      endif
      if (strcmp (block.type, 'Subsystem'))
        params = block.simulink.Params;
        if ((isfield (params, 'DelayLengthSource') && strcmp (params.DelayLengthSource, 'Input port')) ...
            || (isfield (params, 'InitialConditionSource') && strcmp (params.InitialConditionSource, 'Input port')))
          % The selector is combinational. Clock the history and output hold.
          child = block.value;
          clocked = find (ismember ({child.blocks.type}, {'Unit Delay','Rate Transition'}));
          child.sample_times = zeros (numel (child.blocks), 2);
          child.sample_times(clocked,:) = repmat (rate, numel (clocked), 1);
          model.blocks(id).value = child;
          continue;
        endif
        % The unclocked chain contains only In1, N states and Out1.
        states = block.value.blocks(2:end-1);
        model.blocks(id).value = sampled_chain (numel (states), {states.value}, rate, rate(2) > 0);
        for mark = {'single_channel', 'channel_history'}
          if (isfield (block.value, mark{1})), model.blocks(id).value.(mark{1}) = true; endif
        endfor
      elseif (rate(2) > 0)
        model.blocks(id).type = 'Subsystem';
        model.blocks(id).value = sampled_chain (1, block.value, rate, true, block.type);
      else
        if (! isfield (model, 'sample_times') || isempty (model.sample_times))
          model.sample_times = zeros (numel (model.blocks), 2);
        endif
        model.sample_times(id,:) = rate;
      endif
    elseif (strcmp (block.type, 'Subsystem'))
      meta = block_meta (block);
      if (! isempty (meta) && ! strcmp (meta_kind (meta), 'SubSystem')), continue; endif
      mode = ob_execution_mode (block.value);
      if (any (strcmp (mode, {'virtual','enabled'})) || ob_is_resettable_mode (mode))
        model.blocks(id).value = inherit_state_rates (block.value, resolver, strict, [prefix id]);
      else
        % Evaluate the trigger at every sample of its source, even when
        % no output is requested there. Only an edge runs the body.
        % For offset clocks the first hit initializes the edge history.
        if (ob_is_combined_mode (mode) || any (strcmp (mode, {'rising','falling','either'})))
          rate = resolver ([prefix id], 1);
          if (isfinite (rate(1)) && rate(1) > 0 ...
              && strcmp (ob_execution_options (block.value, false).control, 'sampled'))
            if (! isfield (model, 'sample_times')), model.sample_times = ob_sample_times (model); endif
            model.sample_times(id,:) = rate;
          endif
        endif
        if (! strict), continue; endif
        for item = library_blocks (block.value, '', 'DiscreteIntegrator')
          info = item{1}{2};
          if (isfield (info,'InheritState') && info.InheritState ...
              && (strcmp (info.Params.InitialConditionSource, 'external') ...
                  || ! strcmp (info.Params.ExternalReset, 'none') || is_true (info.Params.LimitOutput) ...
                  || ! strcmp (info.Params.IntegratorMethod, 'Integration: Forward Euler')))
            error ('ob_simulink:UnsupportedFeature', 'Event-driven integrators require an explicit period for %s', info.Params.IntegratorMethod);
          endif
        endfor
      endif
    endif
  endfor
endfunction

function model = resolve_hierarchy_rates (model, strict, resolver = [], prefix = [], arithmetic = [])
  % All producers must have their current parameters before an inner
  % transfer can depend on a source outside its own diagram.
  if (isempty (resolver))
    resolver = virtual_clock_resolver (model);
    if (ob_r2026b ()), arithmetic = virtual_clock_resolver (model, @common_clock, strict); endif
  endif
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    meta = block_meta (model.blocks(id));
    if (! isempty (meta) && ! strcmp (meta_kind (meta), 'SubSystem')), continue; endif
    child = model.blocks(id).value;
    mode = ob_execution_mode (child);
    if (any (strcmp (mode, {'virtual','enabled'})) || ob_is_resettable_mode (mode))
      child = resolve_hierarchy_rates (child, strict, resolver, [prefix id], arithmetic);
    else
      % Triggered bodies execute on events, not on the producer clock.
      child = resolve_hierarchy_rates (child, strict);
    endif
    model.blocks(id).value = child;
  endfor
  % Inherited discrete PID states and their output hold must follow the
  % selected port's arithmetic clock, just like CompiledSampleTime.
  pid_resolver = resolver;
  if (! isempty (arithmetic)), pid_resolver = arithmetic; endif
  model = inherit_pid_rates (model, pid_resolver, prefix, strict);
  model = infer_transfer_rates (model, strict, resolver, prefix, arithmetic);
endfunction

function [rates, map, flat, paths, clock_parent, boundary, requests] = virtual_clocks (model, input_rates, merge_rates, wanted = [])
  % WANTED holds the clock that the blocks behind each output of a
  % conditional body ask for, or NaN.
  [flat, map, paths] = ob_compile_model (model, true);
  clock_parent = zeros (1, numel (paths));
  boundary = NaN (numel (paths), 2);
  inherited_steps = false (1, numel (paths));
  % Execution strips library metadata. Recover the clock declarations
  % for workspace sources and the supported stateless library operations.
  for k = 1:numel (paths)
    p = paths{k};
    if (any (p == 0)), continue; endif
    parent = ob_model_at (model, p(1:end-1));
    block = parent.blocks(p(end));
    if (isfield (block, 'simulink')), flat.blocks(k).simulink = block.simulink; endif
    if (! isempty (merge_rates) && strcmp (block.type, 'Unit Delay') && flat.sample_times(k,1) == 0 && isfield (block, 'simulink') ...
        && isfield (block.simulink, 'Kind') && follows_steps (block.simulink))
      % It runs at every step of the solver.
      boundary(k,:) = [0 0];
      if (isfield (block.simulink, 'MajorStep')), boundary(k,1) = block.simulink.MajorStep; endif
    elseif (! isempty (merge_rates) && strcmp (block.type, 'Unit Delay') && flat.sample_times(k,1) == 0 && numel (p) > 1)
      % A Derivative is continuous, whatever its input is.
      meta = block_meta (ob_model_at (model, p(1:end-2)).blocks(p(end-1)));
      if (! isempty (meta) && strcmp (meta_kind (meta), 'Derivative')), boundary(k,:) = [0 0]; endif
    endif
    if (! isempty (merge_rates) && any (strcmp (block.type, {'Function','Step'})))
      % The library's own functions follow their inputs, and a Step inside
      % a library source such as Ramp is continuous.
      meta = block_meta (block);
      inner = isempty (meta) && numel (p) > 1;
      depth = numel (p);
      while (isempty (meta) && depth > 1)
        depth -= 1;
        meta = block_meta (ob_model_at (model, p(1:depth-1)).blocks(p(depth)));
      endwhile
      if (! isempty (meta) && ! strcmp (meta_kind (meta), 'SubSystem'))
        if (strcmp (block.type, 'Function')), flat.blocks(k).simulink.Stateless = true;
        elseif (inner && flat.sample_times(k,1) == 0), boundary(k,:) = [0 0]; endif
      endif
    endif
    if (! isempty (merge_rates) && strcmp (block.type, 'Step') && numel (p) > 1 ...
        && waits_for_clock (struct ('value', {parent})))
      % An inherited Sine Wave before settle_clocks.
      meta = block_meta (ob_model_at (model, p(1:end-2)).blocks(p(end-1)));
      flat.blocks(k).simulink = struct ('ConstantInputRate', meta.ConstantInputRate);
      inherited_steps(k) = true;
      boundary(k,:) = [Inf 0];
    elseif (! isempty (merge_rates) && strcmp (block.type, 'Step') ...
        && isfield (block, 'simulink') && isfield (block.simulink, 'ContinuousStep'))
      % First propagate the other inputs without a clock constraint
      % from a back-inherited source. A continuous Step fixes its clock.
      inherited_steps(k) = ! block.simulink.ContinuousStep;
      if (inherited_steps(k)), boundary(k,:) = [Inf 0];
      else boundary(k,:) = [0 0]; endif
    endif
    if (numel (p) > 1 && ! isempty (merge_rates) && any (strcmp (block.type, {'Unit Delay','Rate Transition','Outport'})))
      % These builders contain only leaf blocks. The state takes the clock
      % of the input port, and the output takes the clock of the state.
      container = ob_model_at (model, p(1:end-2));
      meta = block_meta (container.blocks(p(end-1)));
      if (isfield (meta, 'InheritInput'))
        port = find (strcmp ({parent.blocks.type}, 'Inport'), 1);
        state = find (strcmp ({parent.blocks.type}, 'Unit Delay'), 1);
        if (isempty (state)), state = port; endif
        if (strcmp (block.type, 'Unit Delay'))
          clock_parent(k) = k - p(end) + port;
          flat.blocks(k).simulink.InheritState = true;
          if (isfield (meta, 'ContinuousInputStep'))
            flat.blocks(k).simulink.ContinuousInputStep = meta.ContinuousInputStep;
            flat.blocks(k).simulink.ConstantInputRate = meta.ConstantInputRate;
          endif
        elseif (! isempty (state))
          clock_parent(k) = k - p(end) + state;
        endif
        continue;
      endif
    endif
    if (numel (p) > 1 && strcmp (block.type, 'Unit Delay') && ! isempty (merge_rates))
      container = ob_model_at (model, p(1:end-2));
      meta = block_meta (container.blocks(p(end-1)));
      if (! isempty (meta) && isfield (meta, 'InheritState') && meta.InheritState)
        % Propagate through every stage before resolving the outer port.
        flat.blocks(k).simulink.InheritState = true;
        if (isfield (meta, 'ContinuousInputStep'))
          flat.blocks(k).simulink.ContinuousInputStep = meta.ContinuousInputStep;
          flat.blocks(k).simulink.ConstantInputRate = meta.ConstantInputRate;
        endif
      endif
    endif
    if (strcmp (flat.blocks(k).type, 'External Input') && ! isempty (input_rates))
      boundary(k,:) = input_rates(block.value,:);
    endif
    if (numel (p) > 1 && flat.sample_times(k,1) == 0 ...
        && any (strcmp (block.type, {'Discrete Integrator','Rate Transition','Outport'})))
      container = ob_model_at (model, p(1:end-2));
      meta = block_meta (container.blocks(p(end-1)));
      if (strcmp (block.type, 'Outport'))
        % An inherited FIR publishes at its data clock. Its weights must
        % not contribute to the clock seen by downstream blocks.
        if (! isempty (merge_rates) && ! isempty (meta) && strcmp (meta_kind (meta), 'DiscreteFir') ...
            && isfield (meta, 'InheritState') && meta.InheritState)
          state = find (strcmp ({parent.blocks.type}, 'Unit Delay'), 1);
          if (! isempty (state)), clock_parent(k) = k - p(end) + state; endif
        endif
      elseif (! isempty (meta) && strcmp (meta_kind (meta), 'Delay') ...
          && isfield (meta, 'InheritState') && meta.InheritState)
        % The output hold follows the history clock, including initialization.
        state = find (strcmp ({parent.blocks.type}, 'Unit Delay'), 1);
        if (! isempty (state)), clock_parent(k) = k - p(end) + state; endif
      elseif (is_discrete_pid (meta))
        % The single-input PID builder contains only leaf blocks. The
        % input owns the clock even when a filter feeds back internally.
        port = find (strcmp ({parent.blocks.type}, 'Inport'));
        if (isscalar (port)), clock_parent(k) = k - p(end) + port; endif
      endif
    endif
  endfor
  [flat, seeds, seeded] = float_constant_states (flat, merge_rates);
  rates = ob_signal_clocks (flat, flat.edges, true, clock_parent, boundary, merge_rates);
  % A state whose input is constant takes the clock of the blocks it feeds.
  floating = seeded & isinf (rates(:,1))';
  if (any (inherited_steps) || any (floating) || nargout > 6)
    edges = sortrows (flat.edges, [3 4]);
    [sources, consumers] = ob_c_adjacency (numel (paths), edges(:,[1 3]));
    if (any (inherited_steps) && any (floating))
      % A Step without a clock takes one from the states that it feeds, so
      % they cannot wait for the Step.
      fed = inherited_steps;
      pending = find (fed);
      while (! isempty (pending))
        next = consumers{pending(end)}'; pending(end) = [];
        next = next(! fed(next) & isinf (rates(next,1))');
        fed(next) = true;
        pending = [pending next];
      endwhile
      fed &= floating;
      if (any (fed))
        boundary(fed,:) = seeds(fed,:);
        floating &= ! fed;
        rates = ob_signal_clocks (flat, flat.edges, true, clock_parent, boundary, merge_rates);
      endif
    endif
    demands = port_demands (flat, paths, wanted);
    % A triggered body samples its data at the trigger clock. The last
    % input is the trigger, including when an enable precedes it.
    for id = find (strcmp ({flat.blocks.type}, 'Conditional Subsystem'))
      body = flat.blocks(id).value;
      mode = ob_execution_mode (body);
      src = sources{id};
      if (isempty (src)), continue; endif
      if (ob_is_combined_mode (mode) || any (strcmp (mode, {'rising','falling','either'})))
        rates(id,:) = rates(src(end),:);
      elseif (strcmp (mode, 'enabled') || ob_is_resettable_mode (mode))
        % Only data ports carry requests back across this boundary.
        % A separate trigger inside the body may clock each one.
        data = src(1:end-1);
        if (! any (isinf (rates(data,1)))), continue; endif
        action = action_rate_at (model, paths{id});
        if (! isempty (action))
          % Every data port of an action body is read at one known clock.
          if (isfinite (action(1)))
            for sender = reshape (data, 1, []), demands{sender}(end+1,:) = action; endfor
          endif
          continue;
        endif
        [~,~,~,~,~,~,child] = virtual_clocks (body, rates(data,:), merge_rates);
        for port = find (isfinite (child(:,1)))'
          sender = data(port);
          demands{sender}(end+1,:) = child(port,:);
        endfor
      endif
    endfor
    if (nargout > 6)
      requests = NaN (rows (input_rates), 2);
      for k = find (strcmp ({flat.blocks.type}, 'External Input'))
        port = flat.blocks(k).value;
        if (isinf (input_rates(port,1)))
          requests(port,:) = downstream_clock (flat, consumers, k, NaN, rates, demands);
        endif
      endfor
    endif
    for k = find (inherited_steps)
      rate = downstream_clock (flat, consumers, k, NaN, rates, demands);
      if (isnan (rate(1))), rate = flat.blocks(k).simulink.ConstantInputRate; endif
      boundary(k,:) = rate;
    endfor
    follows = isinf (rates(:,1))' & (seeded | clock_parent > 0);
    for k = find (floating)
      rate = downstream_clock (flat, consumers, k, NaN, rates, demands, follows);
      if (isnan (rate(1))), rate = seeds(k,:);
      elseif (rate(1) == 0), rate = [flat.blocks(k).simulink.ContinuousInputStep 0]; endif
      boundary(k,:) = rate;
    endfor
    if (any (inherited_steps) || any (floating))
      rates = ob_signal_clocks (flat, flat.edges, true, clock_parent, boundary, merge_rates);
    endif
  endif
endfunction

function resolve = virtual_clock_resolver (model, merge_rates = [], strict = false)
  % Only compile the hierarchy when a local clock cannot be resolved.
  % Use the same virtual port mapping as simulation, preserving independent
  % clocks on separate outputs and the original declared transfer rates.
  graph = []; attempted = false;
  resolve = @output_rate;
  function rate = output_rate (path, output_port)
    rate = [NaN NaN];
    if (! attempted)
      attempted = true;
      try
        graph = clock_graph (model, [], merge_rates);
      catch err
        if (strict && strcmp (err.identifier, 'ob_simulink:InconsistentSampleTimes'))
          rethrow (err);
        endif
        % Incomplete diagrams can still be edited. The strict caller
        % reports its normal unresolved-rate diagnostic.
        return;
      end_try_catch
    endif
    if (! isempty (graph)), rate = graph_output_rate (graph, path, output_port); endif
  endfunction
endfunction

function rate = graph_output_rate (graph, path, port)
  % Virtual paths are already in the signal map. Enabled and resettable
  % bodies have local maps seeded from their parent's incoming wires.
  rate = [NaN NaN];
  for item = graph.map
    if (isequal (item.path, path) && port <= numel (item.outputs))
      rate = graph.rates(item.outputs(port),:);
      return;
    endif
  endfor
  for id = find (! cellfun (@isempty, graph.children))
    child = graph.children{id};
    prefix = graph.locations{id}(1:end-1);
    n = numel (prefix);
    if (isfield (child, 'graph') && numel (path) > n && isequal (path(1:n), prefix))
      rate = graph_output_rate (child.graph, path(n+1:end), port);
      return;
    endif
  endfor
endfunction

function yes = is_discrete_pid (meta)
  yes = ! isempty (meta) && strcmp (meta_kind (meta), 'PIDController') ...
        && strcmpi (meta.Params.TimeDomain, 'Discrete-time');
endfunction

function model = inherit_pid_rates (model, resolver, prefix, strict)
  edges = []; clocks = [];
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    meta = block_meta (model.blocks(id));
    if (isfield (model.blocks(id).value, 'needs_period'))
      rate = resolver ([prefix id], 1);
      if (isfinite (rate(1)) && rate(1) > 0)
        check_pid_clocks (model, id, rate, resolver, prefix);
        % The same block with the clock of its inputs as an explicit one.
        meta.Params.SampleTime = sprintf ('[%.17g %.17g]', rate);
        [~, model.blocks(id).value] = realize (meta, model.blocks(id).name);
      elseif (strict || sum (ob_edges (model)(:,3) == id) == sum (strcmp ({model.blocks(id).value.blocks.type}, 'Inport')))
        error ('ob_simulink:UnresolvedClock', ...
               'The settings of %s require a known discrete input clock or an explicit SampleTime', ...
               model.blocks(id).name);
      endif
      continue;
    endif
    if (! is_discrete_pid (meta)), continue; endif
    child = model.blocks(id).value;
    if (any (child.sample_times(:,1) > 0)), continue; endif
    if (isempty (clocks))
      edges = ob_edges (model);
      clocks = ob_signal_clocks (model, edges);
    endif
    source = edges(edges(:,3) == id, 1);
    if (! isscalar (source)), continue; endif
    rate = clocks(source, :);
    if (isnan (rate(1)))
      port = edges(edges(:,3) == id, 2);
      rate = resolver ([prefix source], port);
    endif
    if (isfinite (rate(1)) && rate(1) > 0)
      sampled = ismember ({child.blocks.type}, {'Discrete Integrator', 'Rate Transition'});
      child.sample_times(sampled, :) = repmat (rate, nnz (sampled), 1);
      model.blocks(id).value = child;
    endif
  endfor
endfunction

function check_pid_clocks (model, id, rate, resolver, prefix)
  % With a reset or tracking signal that is faster than the input, Simulink
  % refuses most controllers with a derivative, or runs it more slowly than
  % the integrator. All parts have one rate only if the reset signal sets the
  % clock of a forward Euler filter, or if there is no derivative.
  p = block_meta (model.blocks(id)).Params;
  edges = ob_edges (model);
  edges = sortrows (edges(edges(:,3) == id,:), 4);
  clocks = zeros (rows (edges), 2);
  for k = 1:rows (edges), clocks(k,:) = resolver ([prefix edges(k,1)], edges(k,2)); endfor
  data = edges(:,4) <= 1 + isfield (p, 'b');
  known = isfinite (clocks(:,1));
  if (! any (data & known) || isequal (common_clock (clocks(data & known,:)), rate)), return; endif
  setters = all (clocks == rate, 2);
  if (any (p.Controller == 'D'))
    reset = ! data & edges(:,4) == 2 + isfield (p, 'b');
    setters &= reset & ! strcmp (p.ExternalReset, 'none') & is_true (p.UseFilter) & strcmp (p.FilterMethod, 'Forward Euler');
  endif
  if (! any (setters))
    error ('ob_simulink:InvalidParameter', ...
           'The reset or tracking signal of %s does not have the sample time of its input; specify SampleTime', model.blocks(id).name);
  endif
endfunction

function model = infer_transfer_rates (model, strict, resolver, prefix, arithmetic)
  % STRICT (sim, get_model) rejects an automatic input rate that cannot be
  % inferred.  Otherwise (save_system, open_system, port renumbering on a
  % model still being wired) such a block stays the native hold.
  targets = find (strcmp ({model.blocks.type}, 'Rate Transition'));
  if (isempty (targets)), return; endif
  edges = ob_edges (model);
  clocks = [];
  % Snapshot before replacing any blocks. Chained transfers consume the
  % producer's declared output clock, independent of block creation order.
  rates = zeros (numel (model.blocks), 2);
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), rates = model.sample_times; endif
  for id = targets
    meta = block_meta (model.blocks(id));
    if (isempty (meta) || ! strcmp (meta_kind (meta), 'RateTransition')), continue; endif
    setting = meta.Params.OctaveInputSampleTime;
    if (! ischar (setting) || ! strcmpi (strtrim (setting), 'auto')), continue; endif
    source = edges(edges(:, 3) == id, 1);
    if (isempty (source)), continue; endif
    if (isempty (clocks))
      % Use the same local arithmetic clock as inherited states and
      % CompiledSampleTime. Cross-diagram clocks still use the resolver.
      merge_rates = [];
      if (ob_r2026b ()), merge_rates = @common_clock; endif
      clocks = ob_signal_clocks (model, edges, true, [], [], merge_rates);
    endif
    input = clocks(source, :);
    if (isnan (input(1)))
      port = edges(edges(:,3) == id, 2);
      % Arithmetic and sampled PID outputs can depend on several parent
      % clocks. Use the same graph that assigns the PID's internal rates.
      producer = block_meta (model.blocks(source));
      if (! isempty (arithmetic) && ! isempty (producer) ...
          && (is_discrete_pid (producer) || any (strcmp (meta_kind (producer), {'Sum','Product','Gain'}))))
        input = arithmetic ([prefix source], port);
      else
        input = resolver ([prefix source], port);
      endif
    endif
    integrity = strcmp (meta.Params.Integrity, 'on');
    deterministic = strcmp (meta.Params.Deterministic, 'on');
    if (! isfinite (input(1)))
      if (! strict), continue; endif
      error ('ob_simulink:InvalidParameter', ...
             'ob_simulink: cannot infer the input rate of %s from %s; set OctaveInputSampleTime explicitly', ...
             model.blocks(id).name, model.blocks(source).name);
    endif
    try
      transfer = ob_rate_transition (input, rates(id, :), model.blocks(id).value, deterministic, integrity);
    catch err
      if (strict), rethrow (err); endif
      continue;
    end_try_catch
    model.blocks(id).type = 'Subsystem';
    model.blocks(id).value = transfer;
    model.sample_times(id, :) = [0 0];
  endfor
endfunction

function ids = from_workspace_ids (model)
  % Direct children added from simulink/Sources/From Workspace.
  ids = [];
  for k = 1:numel (model.blocks)
    meta = block_meta (model.blocks(k));
    if (! isempty (meta) && strcmp (meta_kind (meta), 'FromWorkspace')), ids(end+1) = k; endif
  endfor
endfunction

function model = external_inputs (model, params, config, name)
  % Root Inport data for sim: with LoadExternalInput 'on', ExternalInput
  % feeds the In1 ports ([t u1 u2 ...], one column per port, or a struct
  % with time and signals(k).values); each From Workspace block reads its
  % VariableName. Both default to 'linear' ob_input_signal tables. Simulink
  % extrapolates linearly outside the data, so a knot is added at the start
  % time (and at the stop time unless From Workspace holds its final value).
  sources = from_workspace_ids (model);
  ports = sum (strcmp ({model.blocks.type}, 'Inport')) - numel (sources);
  inputs = {};
  if (isfield (model, 'inputs') && iscell (model.inputs)), inputs = model.inputs(:)'; endif
  inputs(end+1:ports+numel (sources)) = {[]};
  if (strcmpi (params.LoadExternalInput, 'on'))
    label = sprintf ('ExternalInput ''%s''', params.ExternalInput);
    data = workspace_data (params.ExternalInput, label);
    [t, parts, shapes] = workspace_columns (data, label, ports, false);
    for k = 1:ports
      inputs{k} = extrapolated_signal (t, parts{k}, shapes{k}, config, true, label);
    endfor
  endif
  [model, signals] = bind_workspace_sources (model, config, name, false, false);
  inputs(ports + (1:numel (signals))) = signals;
  if (has_for_each (model)), inputs = scalar_inports (model, inputs); endif
  if (! isempty (inputs)), model.inputs = inputs; endif
  if (ob_r2026b () && (has_width_routes (model) || has_held_widths (model)))
    model = ob_expand_initial_outputs (model, [], true);
    check_fir_dimensions (model);
  endif
endfunction

function yes = has_width_routes (model)
  yes = for_each_block (model) > 0;
  if (yes), return; endif
  % A vector parameter can meet a signal of another width or orientation.
  sized = ismember ({model.blocks.type}, {'Constant', 'Gain', 'Unit Delay', 'Discrete Integrator', 'Integrator', 'Rate Transition'});
  if (any (! cellfun (@isscalar, {model.blocks(sized).value})) ...
      || (isfield (model, 'inputs') && iscell (model.inputs) && any (cellfun (@is_wide_input, model.inputs))))
    yes = true;
    return;
  endif
  for id = find (strcmp ({model.blocks.type}, 'Limited Integrator'))
    value = model.blocks(id).value;
    if (isstruct (value) && ! isscalar (value.initial))
      yes = true;
      return;
    endif
  endfor
  for id = find (strcmp ({model.blocks.type}, 'Rate Transition'))
    meta = block_meta (model.blocks(id));
    if (! isempty (meta) && strcmp (meta_kind (meta), 'ZeroOrderHold'))
      yes = true;
      return;
    endif
  endfor
  if (isfield (model, 'execution') && isfield (model.execution, 'initial_outputs') ...
      && iscell (model.execution.initial_outputs) && ! all (cellfun (@isscalar, model.execution.initial_outputs)))
    yes = true;
    return;
  endif
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    block = model.blocks(id);
    if (any (isfield (block.value, {'single_channel', 'channel_history', 'signal_spec', 'input_rule'})) || isfield (block.value, 'fir_spec') || isfield (block.value, 'scalar_inputs') || isfield (block.value, 'external_initial_storage') || isfield (block.value, 'delay_history') ...
        || (isfield (block, 'simulink') && isfield (block.simulink, 'RouteSpec')) ...
        || has_width_routes (block.value))
      yes = true;
      return;
    endif
  endfor
endfunction

function [model, signals, deferred] = bind_workspace_sources (model, config, name, enabled, triggered, resettable = false, resolve_rate = [], prefix = [])
  % The runtime owns input tables at the root. Append private data ports
  % in the executable copy, preserving public port numbers and block IDs.
  sources = from_workspace_ids (model);
  if (isempty (resolve_rate) && ! triggered)
    resolve_rate = workspace_clock_resolver (model, config(3));
  endif
  public = sum (strcmp ({model.blocks.type}, 'Inport')) ...
           - sum (strcmp ({model.blocks(sources).type}, 'Inport'));
  signals = {};
  deferred = {};
  for local = sources
    block = model.blocks(local);
    meta = block_meta (block);
    rate = meta.WorkspaceRate;
    if (triggered && rate(1) != -1)
      error ('ob_simulink:InvalidParameter', ...
             'sim: From Workspace %s/%s inside a triggered subsystem must inherit SampleTime (-1)', name, block.name);
    endif
    if (! triggered && rate(1) == -1)
      rate = resolve_rate ([prefix local]);
    endif
    [signal, untimed] = workspace_signal (block, config, name, rate);
    if ((enabled || triggered) && untimed)
      % Untimed sequences advance only on active hits or trigger events.
      if (triggered), rate = [0 0]; endif
      model.blocks(local).type = 'Subsystem';
      model.blocks(local).value = conditional_sequence (signal, rate);
      model.blocks(local).simulink = [];
      continue;
    endif
    signals{end+1} = signal;
    deferred{end+1} = [];
    model.blocks(local).type = 'Inport';
    model.blocks(local).value = public + numel (signals);
    if (resettable && rate(1) > 0)
      % A reset clears local delay state, but From Workspace keeps its
      % position and held value. Sample outside the reset boundary.
      deferred{end} = rate;
    elseif (rate(1) > 0)
      model = workspace_sampler (model, local, signal, rate);
    endif
  endfor
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    parent = model.blocks(id);
    meta = block_meta (parent);
    if (! isempty (meta) && ! strcmp (meta_kind (meta), 'SubSystem')), continue; endif
    count = sum (strcmp ({parent.value.blocks.type}, 'Inport'));
    mode = ob_execution_mode (parent.value);
    gate = enabled || strcmp (mode, 'enabled');
    event = triggered || ob_is_combined_mode (mode) || any (strcmp (mode, {'rising', 'falling', 'either'}));
    if (strcmp (mode, 'virtual'))
      [child, tables, clocks] = bind_workspace_sources (parent.value, config, [name '/' parent.name], ...
                                                       gate, event, resettable, resolve_rate, [prefix id]);
    else
      [child, tables, clocks] = bind_workspace_sources (parent.value, config, [name '/' parent.name], ...
                                                       gate, event, ob_is_resettable_mode (mode));
    endif
    model.blocks(id).value = child;
    if (isempty (tables)), continue; endif
    % Enable, trigger and reset follow the data ports in the native graph.
    model.edges = ob_edges (model);
    controls = model.edges(:, 3) == id & model.edges(:, 4) > count;
    model.edges(controls, 4) += numel (tables);
    for k = 1:numel (tables)
      signals{end+1} = tables{k};
      deferred{end+1} = clocks{k};
      index = numel (model.blocks) + 1;
      [x, y] = default_position (index - 1);
      label = sprintf ('%s workspace %d', parent.name, k);
      source = leaf ('Inport', public + numel (signals), label, x, y);
      model.blocks = ob_store_meta_block (model.blocks, index, source);
      model.edges(end+1, :) = [index 1 id count+k];
      if (isfield (model, 'sample_times')), model.sample_times(index, :) = [0 0]; endif
      if (! resettable && ! isempty (clocks{k}))
        model = workspace_sampler (model, index, tables{k}, clocks{k});
        deferred{end} = [];
      endif
    endfor
  endfor
endfunction

function model = workspace_sampler (model, source, signal, rate)
  % Sample on the native clock, including hits between requested outputs.
  % Only the executable copy gets the hold, preserving saved block IDs.
  id = numel (model.blocks) + 1;
  [x, y] = default_position (id - 1);
  sampler = leaf ('Rate Transition', zeros (signal.shape), [model.blocks(source).name ' sample'], x, y);
  model.blocks = ob_store_meta_block (model.blocks, id, sampler);
  model.edges = ob_edges (model);
  model.edges(model.edges(:, 1) == source, 1) = id;
  model.edges(end+1, :) = [source 1 id 1];
  model.sample_times(id, :) = rate;
endfunction

function resolve_rate = workspace_clock_resolver (diagram, step)
  % Share one lazily compiled graph among all inherited sources in a
  % virtual hierarchy. Conditional bodies have separate execution clocks.
  flat = []; paths = {}; consumers = {};
  resolve_rate = @resolve_source;
  function rate = resolve_source (path)
    if (isempty (flat))
      [flat, ~, paths] = ob_compile_model (diagram, true);
      % Index the reversed edges once so the incoming adjacency lists
      % give each source's consumers, including across virtual ports.
      consumers = ob_c_adjacency (numel (flat.blocks), flat.edges(:, [3 1]));
    endif
    source = find (cellfun (@(p) isequal (p, path), paths), 1);
    if (isempty (source))
      error ('ob_simulink:InvalidParameter', 'sim: cannot locate workspace source %s', mat2str (path));
    endif
    rate = downstream_clock (flat, consumers, source, step);
  endfunction
endfunction

function [flat, seeds, seeded] = float_constant_states (flat, merge_rates)
  % SEEDS holds the clock of each inherited state for a constant input that
  % feeds no clocked block. Leave it out of the first pass.
  n = numel (flat.blocks);
  seeds = zeros (n, 2);
  seeded = false (1, n);
  if (isempty (merge_rates) || ! isfield (flat.blocks, 'simulink')), return; endif
  for k = 1:n
    meta = flat.blocks(k).simulink;
    if (isstruct (meta) && isscalar (meta) && isfield (meta, 'InheritState') && meta.InheritState ...
        && isfield (meta, 'ConstantInputRate') && meta.ContinuousInputStep > 0)
      seeded(k) = true;
      seeds(k,:) = meta.ConstantInputRate;
      flat.blocks(k).simulink.ConstantInputRate = [Inf 0];
    endif
  endfor
endfunction

function rate = downstream_clock (model, consumers, source, step, inferred = [], demands = {}, follows = [])
  % Back-propagate a consumer clock through stateless operations.
  % A sink alone imposes no clock. Stop at state and rate boundaries, but
  % not at the states marked by FOLLOWS, which wait for the same clock.
  rates = model.sample_times;
  pending = source;
  seen = false (1, numel (model.blocks));
  candidates = zeros (0, 2);
  while (! isempty (pending))
    id = pending(end); pending(end) = [];
    if (seen(id)), continue; endif
    seen(id) = true;
    kind = model.blocks(id).type;
    if (is_rate_transition (model.blocks(id))), continue; endif    % either side can have any clock
    if (rates(id, 1) > 0)
      candidates(end+1, :) = rates(id, :);
    elseif (! isempty (inferred) && isfinite (inferred(id,1)) ...
            && (! isempty (follows) || any (strcmp (kind, {'Sum','Product','Unit Delay','Discrete Integrator','Conditional Subsystem'}))))
      % A sibling input can already determine an inherited state's rate.
      candidates(end+1, :) = inferred(id,:);
    elseif (any (strcmp (kind, {'Integrator', 'Limited Integrator', 'Transport Delay'})))
      candidates(end+1, :) = [0 0];
    elseif ((! isempty (follows) && follows(id)) ...
            || ! any (strcmp (kind, {'Conditional Subsystem', 'Unit Delay', 'Discrete Integrator', 'Rate Transition'})))
      if (! isempty (demands)), candidates = [candidates; demands{id}]; endif
      pending = [pending consumers{id}'];
    endif
  endwhile
  if (isempty (candidates))
    rate = [step 0];
  else
    rate = common_clock (candidates);
  endif
endfunction

function yes = is_rate_transition (block)
  yes = isfield (block, 'simulink') && isfield (block.simulink, 'Kind') && strcmp (block.simulink.Kind, 'RateTransition');
endfunction

function rate = common_clock (candidates)
  if (any (candidates(:, 1) == 0))
    rate = [0 0];
  elseif (all (all (candidates == candidates(1, :))))
    rate = candidates(1, :);
  else
    % Simulink preserves an identical offset when it fits inside the
    % common period. Different offsets require an origin-aligned clock.
    periods = candidates(:, 1)';
    offsets = candidates(:, 2)';
    period = common_step (periods);
    if (all (offsets == offsets(1)) && offsets(1) < period)
      rate = [period offsets(1)];
    else
      rate = [common_step([periods offsets(offsets > 0)]) 0];
    endif
  endif
endfunction

function model = conditional_sequence (signal, rate)
  % A shift register updates only on active clock hits. The last stage
  % recirculates the first sample, holds its own value or shifts in zeros.
  model = ob_builder_block ();
  n = rows (signal.values);
  for k = 1:n
    value = reshape (signal.values(k, :), signal.shape);
    model = ob_builder_block (model, 'Unit Delay', value, sprintf ('Row %d', k), 0.25, 0.5);
  endfor
  tail = n;
  if (isfield (signal, 'repeat_step'))
    tail = 1;
  elseif (isfield (signal, 'zero_after'))
    [model, tail] = ob_builder_block (model, 'Constant', zeros (signal.shape), 'Zero', 0.1, 0.5);
  endif
  model.edges = [[2:n tail]' ones(n, 1) (1:n)' ones(n, 1)];
  [model, hold_id] = ob_builder_block (model, 'Rate Transition', zeros (signal.shape), 'Sample', 0.6, 0.5, 1);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.9, 0.5, hold_id);
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times([1:n hold_id], :) = repmat (rate, n+1, 1);
endfunction

function [signal, untimed] = workspace_signal (block, config, name, rate)
  meta = block_meta (block); p = meta.Params;
  label = sprintf ('From Workspace %s/%s', name, block.name);
  data = workspace_data (p.VariableName, label);
  untimed = isstruct (data) && isscalar (data) && isfield (data, 'time') && isempty (data.time);
  cyclic = strcmpi (p.OutputAfterFinalValue, 'Cyclic repetition');
  if (cyclic && ! untimed)
    error ('ob_simulink:InvalidParameter', 'sim: %s Cyclic repetition requires a structure without time', label);
  endif
  if (untimed && rate(1) == 0)
    error ('ob_simulink:InvalidParameter', 'sim: %s needs a discrete SampleTime for a structure without time', label);
  endif
  if (untimed && strcmpi (p.Interpolate, 'on'))
    error ('ob_simulink:InvalidParameter', 'sim: %s needs Interpolate off for a structure without time', label);
  endif
  [t, parts, shapes] = workspace_columns (data, label, 1, true);
  after = strcmpi (p.OutputAfterFinalValue, 'Extrapolation');
  linear = strcmpi (p.Interpolate, 'on');
  if (untimed)
    % Advance one data row per source hit. The sampler below supplies
    % the initial zero until the first offset hit.
    % Triggered sequences use row indices, never wall-clock timestamps.
    if (rate(1) == -1), step = 1; first = 0;
    elseif (ob_r2026b ()), step = rate(1); first = config(1) + clock_phase (rate, config(1));
    else step = rate(1); first = config(1) + rate(2); endif
    t = first + (0:rows(parts{1})-1)' * step;
    signal = extrapolated_signal (t, parts{1}, shapes{1}, [first config(2)], false, label, false);
    if (cyclic && numel (t) > 1), signal.repeat_step = step; endif
  else
    signal = extrapolated_signal (t, parts{1}, shapes{1}, config, after, label, linear);
  endif
  if (strcmpi (p.OutputAfterFinalValue, 'Setting to zero')), signal.zero_after = true; endif
endfunction

function data = workspace_data (text, label)
  try
    data = evalin ('base', text);
  catch err
    error ('ob_simulink:InvalidParameter', 'sim: %s cannot be evaluated in the base workspace: %s', ...
           label, err.message);
  end_try_catch
endfunction

function [t, parts, shapes] = workspace_columns (data, label, ports, single)
  % Time and the per-port value matrices (one row per time) of a [t u]
  % matrix or a structure with time. SINGLE: one port takes every column.
  shapes = cell (1, ports);
  % Accept the same timeseries representation returned in Dataset.Values.
  if (isstruct (data) && isscalar (data) && all (isfield (data, {'Time','Data'})))
    signal = struct ('values', data.Data);
    if (isfield (data,'IsTimeFirst') && isequal (data.IsTimeFirst, false))
      signal.dimensions = [rows(data.Data), columns(data.Data)];
    endif
    data = struct ('time', data.Time, 'signals', signal);
  endif
  if (isnumeric (data))
    if (! isreal (data) || ndims (data) != 2 || columns (data) < 2 || rows (data) < 1)
      error ('ob_simulink:InvalidParameter', ['sim: %s must be a real [t u] matrix: time in ' ...
             'the first column, then the data'], label);
    endif
    t = data(:, 1); values = double (data(:, 2:end));
    if (single), parts = {values};
    else
      if (columns (values) != ports)
        error ('ob_simulink:InvalidParameter', 'sim: %s has %d data column(s) for %d root In1 port(s)', ...
               label, columns (values), ports);
      endif
      parts = num2cell (values, 1);
    endif
  elseif (isstruct (data) && isscalar (data) && all (isfield (data, {'time', 'signals'})))
    t = data.time;
    if (isempty (t) && ! single)
      error ('ob_simulink:UnsupportedFeature', 'sim: %s is a structure without time; give its time vector', label);
    endif
    count = numel (data.signals);
    if (! isstruct (data.signals) || ! isfield (data.signals, 'values') || count != ports)
      error ('ob_simulink:InvalidParameter', 'sim: %s needs %d signals(k).values entr%s', label, ports, ...
             ifelse_text (ports == 1, 'y', 'ies'));
    endif
    parts = cell (1, count);
    for k = 1:count
      values = data.signals(k).values;
      dims = [];
      if (isfield (data.signals, 'dimensions')), dims = data.signals(k).dimensions; endif
      if (! isempty (dims) && (! isnumeric (dims) || ! isreal (dims) || ! isvector (dims) ...
          || numel (dims) > 2 || any (! isfinite (dims) | dims < 1 | dims != fix (dims))))
        error ('ob_simulink:InvalidParameter', 'sim: %s signals(%d).dimensions must be a width or [rows columns]', label, k);
      endif
      if (! isnumeric (values) || ! isreal (values) || issparse (values))
        error ('ob_simulink:InvalidParameter', 'sim: %s signals(%d).values must be full real numeric data', label, k);
      endif
      if (isempty (t))
        % Validate dimensions using row indices until the source clock
        % supplies the timestamps. Matrices store the sample axis last.
        samples = rows (values);
        if (numel (dims) == 2), samples = size (values, 3); endif
        if (samples == 0), error ('ob_simulink:InvalidParameter', 'sim: %s has no samples', label); endif
        t = (0:samples-1)';
      endif
      if (numel (dims) == 2)
        % Matrix samples have time last, including a singleton time axis.
        shapes{k} = double (dims(:).');
        if (ndims (values) > 3 || ! isequal ([rows(values), columns(values), size(values, 3)], ...
                                             [shapes{k}, numel(t)]))
          error ('ob_simulink:InvalidParameter', 'sim: %s signals(%d).values must match [rows columns times]', label, k);
        endif
        values = reshape (values, [], numel (t)).';
      elseif (ndims (values) != 2 || rows (values) != numel (t) ...
              || (! isempty (dims) && columns (values) != dims))
        error ('ob_simulink:InvalidParameter', 'sim: %s signals(%d).values needs one row per time and the declared width', label, k);
      endif
      parts{k} = double (values);
    endfor
  else
    error ('ob_simulink:UnsupportedFeature', ['sim: %s must be a [t u] matrix or a structure with ' ...
           'time and signals, or a timeseries structure with Time and Data. ' ...
           'For a Dataset, pass the Values of an individual element'], label);
  endif
endfunction

function text = ifelse_text (condition, yes, no)
  if (condition), text = yes; else text = no; endif
endfunction

function signal = extrapolated_signal (t, values, shape, config, after, label, linear = true)
  if (isempty (shape)), shape = [columns(values) 1]; endif
  try
    signal = ob_input_signal (t, values, shape, 'linear');
  catch err
    error ('ob_simulink:InvalidParameter', 'sim: %s: %s', label, strrep (err.message, 'ob_input_signal: ', ''));
  end_try_catch
  t = signal.t; values = signal.values;
  if (! linear)
    signal.method = 'zoh';
    if (config(1) < t(1))
      signal.t = [config(1); t];
      signal.values = [zeros(1, columns(values)); values];
    endif
    return;
  endif
  if (numel (t) < 2), return; endif
  % At a repeated endpoint the adjacent interval has no slope. Hold
  % the outer value on that side of the jump.
  if (config(1) < t(1) && t(2) > t(1))
    slope = (values(2, :) - values(1, :)) / (t(2) - t(1));
    values = [values(1, :) + (config(1) - t(1)) * slope; values]; t = [config(1); t];
  endif
  if (after && config(2) > t(end) && t(end) > t(end-1))
    slope = (values(end, :) - values(end-1, :)) / (t(end) - t(end-1));
    values = [values; values(end, :) + (config(2) - t(end)) * slope]; t = [t; config(2)];
  endif
  signal.t = t; signal.values = values;
endfunction

function model = conditional_outputs (model, strict = true)
  % Outport OutputWhenDisabled and InitialOutput (add_block metadata) set a
  % conditional diagram's execution.outputs (one policy, or one per port)
  % and execution.initial_outputs.  InitialOutput is evaluated here, at
  % sim/save time, as Simulink evaluates it at compile time (set_param
  % accepts an undefined variable).  '[]', Simulink's default, means 0.
  % Outports without these parameters keep the execution's values.
  if (! isfield (model, 'execution') || strcmp (ob_execution_mode (model), 'virtual')), return; endif
  ids = find (strcmp ({model.blocks.type}, 'Outport'));
  count = numel (ids);
  execution = model.execution;
  policies = repmat ({'held'}, 1, count);
  if (isfield (execution, 'outputs'))
    if (ischar (execution.outputs)), policies(:) = {execution.outputs};
    elseif (iscell (execution.outputs) && numel (execution.outputs) == count)
      policies = reshape (execution.outputs, 1, []);
    endif
  endif
  initial = repmat ({0}, 1, count);
  if (isfield (execution, 'initial_outputs') && iscell (execution.initial_outputs) ...
      && numel (execution.initial_outputs) == count)
    initial = reshape (execution.initial_outputs, 1, []);
  endif
  touched = false;
  for id = ids
    meta = block_meta (model.blocks(id));
    port = model.blocks(id).value;
    if (isempty (meta) || ! isnumeric (port) || ! isscalar (port) || port < 1 || port > count), continue; endif
    if (isfield (meta.Params, 'OutputWhenDisabled'))
      policies{port} = meta.Params.OutputWhenDisabled; touched = true;
    endif
    if (isfield (meta.Params, 'InitialOutput'))
      text = meta.Params.InitialOutput;
      if (ischar (text) && strcmp (strtrim (text), '[]'))
        initial{port} = 0;
        if (ob_r2026b ())
          source = initial_source ({model}, [], id, 1);
          if (! isempty (source)), initial{port} = source; endif
        endif
      else
        % Not STRICT (saving): an expression that cannot be evaluated yet
        % keeps the execution's current value.
        try
          initial{port} = evaluate (text, 'Outport', 'InitialOutput');
        catch err
          if (strict), rethrow (err); endif
        end_try_catch
      endif
      touched = true;
    endif
  endfor
  if (! touched), return; endif
  mode = ob_execution_mode (model);
  if (! strcmp (mode, 'enabled') && ! ob_is_combined_mode (mode))
    % A Triggered (or Resettable) Subsystem keeps its outputs held whatever
    % OutputWhenDisabled says (recorded: triggered_reset_port).
    policies(:) = {'held'};
  endif
  if (all (strcmp (policies, policies{1}))), execution.outputs = policies{1};
  else execution.outputs = policies; endif
  execution.initial_outputs = initial;
  model.execution = execution;
endfunction

function meta = outport_view (diagram, id, meta)
  % An Outport without OutputWhenDisabled/InitialOutput metadata (native
  % blocks, or models saved before these parameters) shows the values its
  % conditional diagram's execution holds.
  block = diagram.blocks(id);
  if (! strcmp (block.type, 'Outport') || isfield (meta.Params, 'OutputWhenDisabled')), return; endif
  policy = 'held'; text = '[]';
  port = block.value;
  if (isfield (diagram, 'execution') && isstruct (diagram.execution))
    execution = diagram.execution;
    if (isfield (execution, 'outputs'))
      if (ischar (execution.outputs)), policy = execution.outputs;
      elseif (iscell (execution.outputs) && port <= numel (execution.outputs)), policy = execution.outputs{port}; endif
    endif
    if (isfield (execution, 'initial_outputs') && iscell (execution.initial_outputs) ...
        && port <= numel (execution.initial_outputs))
      value = execution.initial_outputs{port};
      if (! isequal (value, 0)), text = mat2str (value, 17); endif
    endif
  endif
  meta.Params.OutputWhenDisabled = policy;
  meta.Params.InitialOutput = text;
endfunction

function child = set_mode (child, mode, ports)
  if (strcmp (mode, 'virtual'))
    if (isfield (child, 'execution')), child = rmfield (child, 'execution'); endif
  else
    count = sum (strcmp ({child.blocks.type}, 'Outport'));
    execution = struct ('mode', mode);
    if (isfield (child, 'execution')), execution = child.execution; execution.mode = mode; endif
    if (! isfield (execution, 'initial_outputs')), execution.initial_outputs = repmat ({0}, 1, count); endif
    % The Trigger block's InitialTriggerSignalState owns initial_control.
    trigger = ports(strcmp ({ports.BlockType}, 'TriggerPort'));
    if (! isempty (trigger))
      execution.initial_control = initial_control (trigger.Params.InitialTriggerSignalState);
    elseif (isempty (trigger) && isfield (execution, 'initial_control') && ischar (execution.initial_control))
      execution = rmfield (execution, 'initial_control');
    endif
    % The Enable block's StatesWhenEnabling owns states; without an Enable
    % block the subsystem keeps held states, the only triggered policy.
    enable = ports(strcmp ({ports.BlockType}, 'EnablePort'));
    if (! isempty (enable) && isfield (enable.Params, 'StatesWhenEnabling'))
      execution.states = enable.Params.StatesWhenEnabling;
    elseif (any (strcmp ({ports.BlockType}, 'ActionPort')))
      % Without an Enable block the outputs policy is per Outport.
      execution.states = ports(strcmp ({ports.BlockType}, 'ActionPort')).Params.InitializeStates;
      enable = ports;
    elseif (isempty (enable) && isfield (execution, 'states'))
      execution.states = 'held';
    endif
    if (isempty (enable) && ! ob_is_combined_mode (mode) && isfield (execution, 'outputs'))
      execution.outputs = 'held';
    endif
    child.execution = execution;
  endif
  ob_execution_mode (child);
endfunction

function text = compatibility_state ()
  % Simulink's default InitialTriggerSignalState.
  text = 'compatibility (no trigger on first evaluation)';
endfunction

function value = initial_control (state)
  % InitialTriggerSignalState as Octave Blocks' initial_control.
  switch (state)
    case 'zero', value = 0;
    case 'positive', value = 1;
    case 'negative', value = -1;
    otherwise, value = 'compatibility';
  endswitch
endfunction

function text = trigger_state (value, block_type, label)
  % A set_param value for InitialTriggerSignalState, case-insensitive like
  % Simulink, which also accepts plain 'compatibility' (R2026b probes).
  states = {compatibility_state(), 'zero', 'positive', 'negative'};
  match = find (strcmpi (states, value), 1);
  if (isempty (match) && strcmpi (value, 'compatibility')), match = 1; endif
  if (isempty (match))
    error ('ob_simulink:InvalidParameter', 'set_param: Invalid setting in %s block ''%s'' for parameter ''InitialTriggerSignalState'': ''%s'' is not one of %s', ...
           block_type, label, value, strjoin (states, ', '));
  endif
  text = states{match};
endfunction

function model = restore_ports (model)
  % Saved models keep each conditional subsystem's execution but not its
  % Enable/Trigger/Reset blocks; rebuild them, with Simulink's default
  % names, so get_param/set_param reach them after load_system.
  carried = isfield (model.blocks, 'simulink') && any (cellfun (@(meta) isfield (meta, 'CarrierOf'), {model.blocks.simulink}));
  model = restore_buses (restore_atomic_units (remove_signal_helpers (ob_join_feedback (model))), carried);
  for id = 1:numel (model.blocks)
    if (isstruct (model.blocks(id).value) && isfield (model.blocks(id).value, 'repeated'))
      % Only the executable copy has one body per iteration.
      model.blocks(id).value = model.blocks(id).value.repeated.template;
    elseif (isstruct (model.blocks(id).value) && isfield (model.blocks(id).value, 'for_each_body'))
      % The widths did not give a number of iterations.
      model.blocks(id).value = model.blocks(id).value.for_each_body;
    endif
    if (isstruct (model.blocks(id).value) && isfield (model.blocks(id).value, 'control_clock'))
      % So does only that copy store the clock of a control input.
      model.blocks(id).value = rmfield (model.blocks(id).value, 'control_clock');
      model.sample_times(id,:) = 0;
    endif
    if (strcmp (model.blocks(id).type, 'Subsystem') && is_masked (model.blocks(id)) ...
        && strcmp (meta_kind (model.blocks(id).simulink), 'Merge'))
      % Activation wires exist only in the executable copy.
      count = merged_branches (model.blocks(id).value);
      if (count > 0)
        edges = ob_edges (model);
        edges(edges(:,3) == id & edges(:,4) > count,:) = [];
        model.edges = edges;
        model.blocks(id).value = merge_interface (count);
      endif
      continue;
    endif
    if (! strcmp (model.blocks(id).type, 'Subsystem') || is_masked (model.blocks(id))), continue; endif
    child = restore_ports (model.blocks(id).value);
    if (is_called_block (model.blocks(id)))
      call = model.blocks(id).simulink.FunctionCall;
      child.simulink_ports = struct ('name', call.Name, 'BlockType', 'TriggerPort', 'Params', call.Params);
      model.blocks(id).value = set_mode (child, 'rising', child.simulink_ports);
      model.blocks(id).simulink = rmfield (model.blocks(id).simulink, {'FunctionCall', 'ActionRate'});
      if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), model.sample_times(id,:) = 0; endif
      continue;
    endif
    mode = ob_execution_mode (child);
    if (! isfield (child, 'simulink_ports') && ! strcmp (mode, 'virtual'))
      ports = struct ('name', {}, 'BlockType', {}, 'Params', {});
      if (is_action_block (model.blocks(id)))
        states = ob_execution_options (child, false).states;
        ports(end+1) = struct ('name', 'Action Port', 'BlockType', 'ActionPort', 'Params', ...
                               struct ('InitializeStates', states, 'PropagateVarSize', 'Only when execution is resumed'));
      elseif (strncmp (mode, 'enabled', 7))
        states = ob_execution_options (child, false).states;
        ports(end+1) = struct ('name', 'Enable', 'BlockType', 'EnablePort', 'Params', ...
                               struct ('StatesWhenEnabling', states));
      endif
      edge = regexprep (mode, '^enabled_?', '');
      if (strncmp (mode, 'reset_', 6))
        ports(end+1) = struct ('name', 'Reset', 'BlockType', 'ResetPort', ...
                               'Params', struct ('ResetTriggerType', mode(7:end)));
      elseif (! isempty (edge))
        value = ob_execution_options (child, false).initial_control;
        if (ischar (value)), state = compatibility_state ();
        elseif (value > 0), state = 'positive';
        elseif (value < 0), state = 'negative';
        else state = 'zero'; endif
        ports(end+1) = struct ('name', 'Trigger', 'BlockType', 'TriggerPort', 'Params', ...
                               struct ('TriggerType', edge, 'InitialTriggerSignalState', state));
      endif
      off = {};
      if (isfield (child, 'simulink_unlocated')), off = child.simulink_unlocated; child = rmfield (child, 'simulink_unlocated'); endif
      for k = find (ismember ({ports.BlockType}, {'EnablePort','TriggerPort','ResetPort'}))
        ports(k).Params.ZeroCross = {'on','off'}{1 + any(strcmp (off, ports(k).BlockType))};
      endfor
      child.simulink_ports = ports;
    endif
    if (isfield (child, 'simulink_located'))
      % A saved model carries the control timing of its last run.
      child.execution.control = 'sampled';
      child = rmfield (child, intersect (fieldnames (child), {'simulink_located','simulink_trigger'}));
    endif
    if (is_action_block (model.blocks(id)))
      % The clock of the last run does not belong to the diagram.
      model.blocks(id).simulink = rmfield (model.blocks(id).simulink, 'ActionRate');
      if (isfield (child.execution, 'control')), child.execution = rmfield (child.execution, 'control'); endif
      if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), model.sample_times(id,:) = 0; endif
    endif
    model.blocks(id).value = child;
  endfor
endfunction

function model = add_control_port (model, levels, name, meta, options)
  child = ob_model_at (model, levels);
  ports = struct ('name', {}, 'BlockType', {}, 'Params', {});
  if (isfield (child, 'simulink_ports')), ports = child.simulink_ports; endif
  if (any (strcmp ({ports.BlockType}, meta.BlockType)))
    error ('ob_simulink:Usage', 'add_block: the subsystem already has a %s block', meta.BlockType);
  endif
  for k = 1:2:numel (options)
    meta = set_block_param (meta, options{k}, options{k+1}, name);
  endfor
  had_trigger = any (strcmp ({ports.BlockType}, 'TriggerPort'));
  ports(end+1) = struct ('name', name, 'BlockType', meta.BlockType, 'Params', meta.Params);
  child.simulink_ports = ports;
  child = set_mode (child, control_mode (ports), ports);
  model = ob_set_model_at (model, levels, child);
  if (strcmp (meta.BlockType, 'EnablePort') && had_trigger)
    % Enable takes the first control port; an existing trigger wire moves up.
    data_ports = sum (strcmp ({child.blocks.type}, 'Inport'));
    model = shift_control_wires (model, levels, data_ports + 1);
  endif
endfunction

function model = shift_control_wires (model, levels, first)
  parent = ob_model_at (model, levels(1:end-1));
  edges = ob_edges (parent);
  moved = edges(:,3) == levels(end) & edges(:,4) >= first;
  edges(moved,4) += 1;
  parent.edges = edges;
  model = ob_set_model_at (model, levels(1:end-1), parent);
endfunction

function mode = control_mode (ports)
  types = {ports.BlockType};
  if (any (strcmp (types, 'ActionPort')))
    if (numel (ports) > 1)
      error ('ob_simulink:UnsupportedFeature', 'ob_simulink: an Action Port cannot be combined with other control ports');
    endif
    mode = 'enabled';
    return;
  endif
  enable = any (strcmp (types, 'EnablePort'));
  trigger = find (strcmp (types, 'TriggerPort'));
  reset = find (strcmp (types, 'ResetPort'));
  if (! isempty (reset) && (enable || ! isempty (trigger)))
    error ('ob_simulink:UnsupportedFeature', 'ob_simulink: a Reset port cannot be combined with Enable or Trigger ports');
  endif
  if (! isempty (reset))
    mode = ['reset_' edge_type(ports(reset).Params.ResetTriggerType)];
  elseif (! isempty (trigger))
    % The diagram needs an input for a function-call trigger. The runtime
    % never sees this placeholder (see called_execution).
    if (strcmpi (ports(trigger).Params.TriggerType, 'function-call')), mode = 'rising';
    else mode = edge_type (ports(trigger).Params.TriggerType); endif
    if (enable), mode = ['enabled_' mode]; endif
  elseif (enable)
    mode = 'enabled';
  else
    mode = 'virtual';
  endif
endfunction

function type = edge_type (text)
  type = lower (text);
  if (! any (strcmp (type, {'rising', 'falling', 'either'})))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: trigger type ''%s'' is not supported (rising, falling, either)', text);
  endif
endfunction

function systems = delete_block (systems, path)
  if (iscell (path))
    for k = 1:numel (path), systems = delete_block (systems, path{k}); endfor
    return;
  endif
  [index, levels, id] = resolve_port_or_block (systems, path);
  model = systems(index).model;
  diagram = ob_model_at (model, levels);
  if (ischar (id))
    % Control port blocks change the parent's execution mode.
    ports = diagram.simulink_ports;
    removed = ports(strcmp ({ports.name}, id));
    data_ports = sum (strcmp ({diagram.blocks.type}, 'Inport'));
    port = data_ports + 1;
    if (strcmp (removed.BlockType, 'TriggerPort') && any (strcmp ({ports.BlockType}, 'EnablePort')))
      port = data_ports + 2;
    endif
    ports(strcmp ({ports.name}, id)) = [];
    diagram.simulink_ports = ports;
    diagram = set_mode (diagram, control_mode (ports), ports);
    model = ob_set_model_at (model, levels, diagram);
    systems(index).model = ob_drop_parent_ports (model, levels, 'input', port, port);
    return;
  endif
  block = diagram.blocks(id);
  edges = ob_edges (diagram);
  edges(edges(:, 1) == id | edges(:, 3) == id, :) = [];
  edges(edges(:, 1) > id, 1) -= 1; edges(edges(:, 3) > id, 3) -= 1;
  diagram.blocks(id) = [];
  diagram.edges = edges;
  if (isfield (diagram, 'sample_times')), diagram.sample_times(id, :) = []; endif
  if (any (strcmp (block.type, {'Inport', 'Outport'})))
    number = block.value;
    diagram = match_partitions (ob_remove_port (diagram, block), block.type, number);
    model = ob_set_model_at (model, levels, diagram);
    if (! isempty (levels))
      kind = 'input'; if (strcmp (block.type, 'Outport')), kind = 'output'; endif
      model = ob_drop_parent_ports (model, levels, kind, number, number);
      parent = ob_model_at (model, levels(1:end-1));
      if (strcmp (kind, 'output') && isfield (parent.blocks, 'signal_names') && numel (parent.blocks(levels(end)).signal_names) >= number)
        parent.blocks(levels(end)).signal_names(number) = [];
        model = ob_set_model_at (model, levels(1:end-1), parent);
      endif
    endif
  else
    model = ob_set_model_at (model, levels, diagram);
  endif
  systems(index).model = model;
endfunction

function [index, levels, id] = resolve_port_or_block (systems, path)
  % Like resolve, but a trailing name may be an Enable/Trigger/Reset block
  % (returned as its name in ID).
  parts = split_path (path);
  try
    [index, levels, id] = resolve (systems, path);
    if (isempty (id)), error ('ob_simulink:Usage', 'ob_simulink: ''%s'' is a system, not a block', path); endif
  catch err
    [index, levels] = resolve_diagram (systems, strjoin (parts(1:end-1), '/'));
    diagram = ob_model_at (systems(index).model, levels);
    if (isfield (diagram, 'simulink_ports') && any (strcmp ({diagram.simulink_ports.name}, parts{end})))
      id = parts{end};
    else
      rethrow (err);
    endif
  end_try_catch
endfunction

%% ---------------------------------------------------------------- lines

function systems = edit_line (systems, adding, varargin)
  if (numel (varargin) < 3 || ! ischar (varargin{1}) || ! ischar (varargin{2}) || ! ischar (varargin{3}))
    error ('ob_simulink:Usage', 'add_line: use add_line(system, ''Source/port'', ''Destination/port'')');
  endif
  [index, levels] = resolve_diagram (systems, varargin{1});
  model = systems(index).model;
  diagram = ob_model_at (model, levels);
  [source, source_port] = endpoint (diagram, varargin{2}, 'output');
  [target, target_port] = endpoint (diagram, varargin{3}, 'input');
  if (adding)
    % Clock inference needs a complete graph. Wiring can start at a sink.
    diagram = ob_connect (realize_model (diagram, true, true, false), source, target, source_port, target_port);
    edges = diagram.edges;
    diagram = ob_model_at (model, levels); diagram.edges = edges;
  else
    edges = ob_edges (diagram);
    match = edges(:, 1) == source & edges(:, 2) == source_port & edges(:, 3) == target & edges(:, 4) == target_port;
    if (! any (match)), error ('ob_simulink:NotFound', 'delete_line: no line from %s to %s', varargin{2}, varargin{3}); endif
    edges(match, :) = []; diagram.edges = edges;
  endif
  systems(index).model = ob_set_model_at (model, levels, diagram);
endfunction

function [id, port] = endpoint (diagram, text, direction)
  slash = find (text == '/', 1, 'last');
  if (isempty (slash)), error ('ob_simulink:Usage', 'add_line: endpoints are written ''Block/port'''); endif
  name = text(1:slash-1); port_text = text(slash+1:end);
  id = find (strcmp (display_names (diagram), name), 1);
  if (isempty (id)), error ('ob_simulink:NotFound', 'add_line: block ''%s'' does not exist', name); endif
  port = str2double (port_text);
  if (isnan (port))
    if (! strcmp (direction, 'input') || ! strcmp (diagram.blocks(id).type, 'Subsystem'))
      error ('ob_simulink:NotFound', 'add_line: port ''%s'' is not valid for %s', port_text, name);
    endif
    child = diagram.blocks(id).value;
    data_ports = sum (strcmp ({child.blocks.type}, 'Inport'));
    mode = ob_execution_mode (child);
    switch (lower (port_text))
      case 'ifaction'
        if (! is_action (child)), error ('ob_simulink:NotFound', 'add_line: %s has no action port', name); endif
        port = data_ports + 1;
      case 'enable'
        if (is_action (child) || ! (strcmp (mode, 'enabled') || ob_is_combined_mode (mode)))
          error ('ob_simulink:NotFound', 'add_line: %s has no Enable port', name);
        endif
        port = data_ports + 1;
      case 'trigger'
        if (ob_is_combined_mode (mode)), port = data_ports + 2;
        elseif (any (strcmp (mode, {'rising', 'falling', 'either'}))), port = data_ports + 1;
        else error ('ob_simulink:NotFound', 'add_line: %s has no Trigger port', name); endif
      case 'reset'
        if (! ob_is_resettable_mode (mode)), error ('ob_simulink:NotFound', 'add_line: %s has no Reset port', name); endif
        port = data_ports + 1;
      otherwise
        error ('ob_simulink:NotFound', 'add_line: port ''%s'' is not valid for %s', port_text, name);
    endswitch
  endif
endfunction

function names = display_names (diagram)
  names = {diagram.blocks.name};
  if (! isfield (diagram.blocks, 'simulink')), return; endif
  % Metadata upgrades never add or change DisplayName, so read it directly.
  metas = {diagram.blocks.simulink};
  for id = 1:numel (metas)
    if (isfield (metas{id}, 'DisplayName') && ! isempty (metas{id})), names{id} = metas{id}.DisplayName; endif
  endfor
endfunction

%% ---------------------------------------------------------------- params

function meta = set_block_param (meta, name, value, label = '')
  field = param_field (meta, name);
  if (isempty (field))
    error ('ob_simulink:UnknownParameter', 'set_param: %s block does not have a parameter named ''%s'' (supported: %s)', meta.BlockType, ...
           name, strjoin (fieldnames (meta.Params)', ', '));
  endif
  if (iscell (meta.Params.(field)))
    meta.Params.(field) = partition_values (value, meta.Params.(field), field, label);
    return;
  endif
  if (strcmp (meta.BlockType, 'Selector') && isfield (meta.Params, 'IndexOptions') && ismember (field, selector_pairs ()))
    meta.Params.(field) = value;
    if (! iscell (value)), meta.Params.(field) = as_text (value); endif
    meta.Params = sync_selector (meta.Params, field);
    return;
  endif
  meta.Params.(field) = as_text (value);
  if (strcmp (meta.BlockType, 'BusSelector') && strcmp (field, 'OutputSignals'))
    meta.Params.(field) = strjoin (bus_items (meta.Params.(field), label), ',');
  endif
  if (strcmp (meta.BlockType, 'TriggerPort') && strcmp (field, 'InitialTriggerSignalState'))
    meta.Params.(field) = trigger_state (meta.Params.(field), meta.BlockType, label);
  elseif ((strcmp (meta.BlockType, 'Outport') && strcmp (field, 'OutputWhenDisabled')) ...
          || (any (strcmp (meta.BlockType, {'EnablePort', 'TriggerPort'})) && strcmp (field, 'StatesWhenEnabling')) ...
          || (strcmp (meta.BlockType, 'ActionPort') && strcmp (field, 'InitializeStates')))
    % held/reset, case-insensitive like Simulink, stored in lower case
    % (recorded in simulink-conditional-outputs-reference.json).
    match = find (strcmpi ({'held', 'reset'}, meta.Params.(field)), 1);
    if (isempty (match))
      error ('ob_simulink:InvalidParameter', 'set_param: Invalid setting in %s block ''%s'' for parameter ''%s'': ''%s'' is not held or reset', ...
             meta.BlockType, label, field, meta.Params.(field));
    endif
    meta.Params.(field) = {'held', 'reset'}{match};
  else
    meta.Params.(field) = canonical_enum (meta_kind (meta), field, meta.Params.(field));
    if (strcmp (field, 'TreatAsAtomicUnit') && ! any (strcmp (meta.Params.(field), {'on', 'off'})))
      error ('ob_simulink:InvalidParameter', 'set_param: TreatAsAtomicUnit of ''%s'' must be on or off', label);
    endif
  endif
endfunction

function value = canonical_enum (kind, field, value)
  % Enumerated parameters of the 0.3.0 blocks are case-insensitive and
  % stored with Simulink's own spelling (recorded in
  % simulink-api-reference.json, scenarios.followup.enum): MinMax 'MAX' is
  % stored as 'max', Logical Operator 'nxor' as 'NXOR'.  Other values are
  % kept as typed and rejected when the block is realized.
  on_off = {'on', 'off'};
  switch (kind)
    case 'MinMax', table = struct ('Function', {{'min', 'max'}});
    case 'Logic', table = struct ('Operator', {{'AND', 'OR', 'NAND', 'NOR', 'XOR', 'NXOR', 'NOT'}});
    case 'RelationalOperator'
      table = struct ('Operator', {{'==', '~=', '<', '<=', '>=', '>', 'isInf', 'isNaN', 'isFinite'}});
    case 'DiscretePulseGenerator'
      table = struct ('PulseType', {{'Time based', 'Sample based'}}, ...
                      'TimeSource', {{'Use simulation time', 'Use external signal'}});
    case 'MultiPortSwitch'
      table = struct ('DataPortOrder', {{'One-based contiguous', 'Zero-based contiguous', 'Specify indices'}}, ...
                      'DataPortForDefault', {{'Last data port', 'Additional data port'}}, ...
                      'DiagnosticForDefault', {{'None', 'Warning', 'Error'}});
    case 'DiscreteIntegrator'
      table = struct ('IntegratorMethod', {integrator_methods()}, 'LimitOutput', {on_off}, ...
                      'InitialConditionSource', {{'internal','external'}}, ...
                      'InitialConditionSetting', {{'Auto','Output'}}, ...
                      'ExternalReset', {{'none','rising','falling','either','level'}});
    case {'Signum', 'EnablePort', 'TriggerPort', 'ResetPort'}, table = struct ('ZeroCross', {on_off});
    case 'Memory', table = struct ('InheritSampleTime', {on_off});
    case 'If', table = struct ('ShowElse', {on_off}, 'EnsureIfElseCode', {on_off}, 'ZeroCross', {on_off});
    case 'SwitchCase', table = struct ('ShowDefaultCase', {on_off}, 'ZeroCross', {on_off});
    case 'SubSystem', table = struct ('TreatAsAtomicUnit', {on_off});
    case 'Merge', table = struct ('AllowUnequalInputPortWidths', {on_off});
    case 'FunctionCallGenerator', table = struct ('DisallowWideOutput', {on_off}, 'ShowEnablePort', {on_off});
    case 'FunctionCallSplit'
      table = struct ('IconShape', {{'distinctive', 'round'}}, 'OutputPortLayout', {{'default', 'reverse'}});
    case 'TriggerPort', table = struct ('SampleTimeType', {{'triggered', 'periodic'}});
    case 'ForIterator'
      table = struct ('ResetStates', {{'held', 'reset'}}, 'IterationSource', {{'internal', 'external'}}, ...
                      'ExternalIncrement', {on_off}, 'ShowIterationPort', {on_off}, 'IndexMode', {{'Zero-based', 'One-based'}});
    case 'WhileIterator'
      table = struct ('ResetStates', {{'held', 'reset'}}, 'WhileBlockType', {{'while', 'do-while'}}, 'ShowIterationPort', {on_off});
    case 'ActionPort'
      table = struct ('PropagateVarSize', {{'Only when execution is resumed', 'During execution'}});
    case 'Delay', table = struct ('InitialConditionSource', {{'Dialog','Input port'}});
    case 'Constant', table = struct ('VectorParams1D', {on_off});
    case 'Selector', table = struct ('IndexMode', {{'Zero-based', 'One-based'}}, 'RuntimeRangeChecks', {on_off});
    case 'VectorConcatenate', table = struct ('Mode', {{'Vector', 'Multidimensional array'}});
    case 'Reshape'
      table = struct ('OutputDimensionality', {{'1-D array', 'Column vector (2-D)', 'Row vector (2-D)', 'Customize', ...
                                                'Derive from reference input port'}});
    case 'DataTypeConversion'
      table = struct ('RndMeth', {{'Ceiling', 'Convergent', 'Floor', 'Nearest', 'Round', 'Simplest', 'Zero'}}, ...
                      'SaturateOnIntegerOverflow', {on_off}, 'LockScale', {on_off}, ...
                      'ConvertRealWorld', {{'Real World Value (RWV)', 'Stored Integer (SI)'}});
    case 'SignalConversion'
      table = struct ('ConversionOutput', {{'Signal copy', 'Virtual bus', 'Nonvirtual bus'}}, 'OverrideOpt', {on_off});
    case 'DiscreteFir', table = struct ('CoefSource', {{'Dialog parameters', 'Input port'}});
    case {'PIDController', 'PIDController2DOF'}
      table = struct ('IntegratorMethod', {pid_methods()}, 'FilterMethod', {pid_methods()}, 'UseFilter', {on_off}, ...
                      'ExternalReset', {pid_resets()}, 'TrackingMode', {on_off});
    case {'Mux', 'Demux'}, table = struct ('DisplayOption', {{'none', 'signals', 'bar'}});
    case 'BusCreator', table = struct ('DisplayOption', {{'none', 'signals', 'bar'}}, 'NonVirtualBus', {on_off}, 'InheritFromInputs', {on_off});
    case 'BusSelector', table = struct ('OutputAsBus', {on_off});
    case 'SecondOrderIntegrator'
      table = struct ('ICSourceX', {{'internal', 'external'}}, 'ICSourceDXDT', {{'internal', 'external'}}, ...
                      'LimitX', {on_off}, 'WrapX', {on_off}, 'LimitDXDT', {on_off}, ...
                      'ExternalReset', {{'none', 'rising', 'falling', 'either', 'level'}}, ...
                      'ShowOutput', {{'both', 'x', 'dxdt'}});
    otherwise, return;
  endswitch
  if (! isfield (table, field) || ! ischar (value)), return; endif
  match = find (strcmpi (table.(field), strtrim (value)), 1);
  if (! isempty (match)), value = table.(field){match}; endif
endfunction

function systems = set_param (systems, path, varargin)
  if (mod (numel (varargin), 2) || isempty (varargin))
    error ('ob_simulink:Usage', 'set_param: use set_param(object, ''Parameter'', value, ...)');
  endif
  [owner, kind, port] = port_reference (systems, path);
  if (! isempty (kind)), systems = set_port_param (systems, owner, kind, port, varargin{:}); return; endif
  parts = split_path (path);
  index = require_entry (systems, parts{1});
  if (numel (parts) == 1)
    params = systems(index).params;
    dirty = systems(index).dirty; changed = false;
    for k = 1:2:numel (varargin)
      if (strcmpi (varargin{k}, 'Dirty'))
        dirty = is_true (varargin{k+1});
        continue;
      endif
      fields = fieldnames (params);
      match = find (strcmpi (fields, varargin{k}), 1);
      if (! isempty (match))
        params.(fields{match}) = as_text (varargin{k+1});
        params = normalize_param (params, fields{match});
        changed = true;
      elseif (isfield (systems(index).user_params, varargin{k}))
        systems(index).user_params.(varargin{k}) = varargin{k+1};
        changed = true;
      else
        error ('ob_simulink:UnknownParameter', 'set_param: unsupported model parameter ''%s'' (supported: %s)', varargin{k}, strjoin (fields', ', '));
      endif
    endfor
    run_settings (params, []); % sim also accepts a single initial sample
    systems(index) = sync_active_config_from_params (systems(index), params);
    systems(index).params = params;
    systems(index).dirty = dirty || changed;
    return;
  endif
  [index, levels, id] = resolve_port_or_block (systems, path);
  model = systems(index).model;
  diagram = ob_model_at (model, levels);
  if (ischar (id))
    ports = diagram.simulink_ports;
    k = find (strcmp ({ports.name}, id));
    meta = struct ('BlockType', ports(k).BlockType, 'Params', ports(k).Params);
    for j = 1:2:numel (varargin), meta = set_block_param (meta, varargin{j}, varargin{j+1}, id); endfor
    ports(k).Params = meta.Params;
    diagram.simulink_ports = ports;
    diagram = set_mode (diagram, control_mode (ports), ports);
    systems(index).model = ob_set_model_at (model, levels, diagram);
    systems(index).dirty = true;
    return;
  endif
  block = diagram.blocks(id);
  meta = block_meta (block);
  if (! isempty (meta)), meta = subsystem_params (outport_view (diagram, id, meta)); endif
  for k = 1:2:numel (varargin)
    name = varargin{k}; value = varargin{k+1};
    if (strcmp (name, 'Name'))
      if (any (strcmp (display_names (diagram), value))), error ('ob_simulink:NameInUse', 'set_param: name ''%s'' is in use', value); endif
      if (! isempty (meta) && isfield (meta, 'DisplayName')), meta.DisplayName = value;
      else block.name = value; endif
    elseif (strcmp (name, 'Position'))
      [block.x, block.y] = position_to_xy (value);
    elseif (isempty (meta))
      error ('ob_simulink:UnsupportedFeature', 'set_param: block ''%s'' was not created by add_block; edit it with the editor', path);
    elseif (strcmp (meta_kind (meta), 'SubSystem') && strcmpi (name, 'Mode'))
      error ('ob_simulink:Usage', 'set_param: add Enable, Trigger or Reset blocks to change a subsystem''s execution');
    else
      meta = set_block_param (meta, name, value, display_names (diagram){id});
    endif
  endfor
  if (! isempty (meta)), block.simulink = meta; endif
  previous = diagram;
  diagram.blocks = ob_store_meta_block (diagram.blocks, id, block);
  if (ob_r2026b () && is_call_kind (block, {'PIDController', 'PIDController2DOF'}) && ! isempty (diagram.edges))
    diagram.edges = move_pid_wires (ob_edges (diagram), id, pid_ports (block_meta (previous.blocks(id))), pid_ports (meta));
  endif
  diagram = realize_block (diagram, id);       % errors leave the system unchanged
  if (any (strcmp (block.type, {'Inport', 'Outport'})) && ! isequal (previous.blocks(id).value, diagram.blocks(id).value))
    diagram = ob_renumber_ports (diagram, id, previous.blocks(id).value);
    ob_validate_model (realize_model (diagram, false));
  endif
  systems(index).model = ob_set_model_at (model, levels, diagram);
  systems(index).dirty = true;
endfunction

function ports = pid_ports (meta)
  % Port numbers of the reset and tracking signals, 0 for a missing port.
  p = pid_state_params (meta.Params);
  ports = [0 0];
  last = 1 + isfield (p, 'b');
  if (any (ismember ('ID', p.Controller)) && ! strcmp (p.ExternalReset, 'none')), last++; ports(1) = last; endif
  if (any (p.Controller == 'I') && is_true (p.TrackingMode)), ports(2) = last + 1; endif
endfunction

function edges = move_pid_wires (edges, id, before, after)
  % A wire stays with its signal when another port appears or goes away.
  rows = find (edges(:,3) == id & edges(:,4) > 0);
  lost = [];
  numbers = edges(rows,4);
  for k = find (before > 0)
    wires = rows(numbers == before(k));
    if (after(k) == 0), lost = [lost; wires]; else edges(wires,4) = after(k); endif
  endfor
  edges(lost,:) = [];
endfunction

function value = get_param (systems, path, name)
  if (strcmp (name, 'CompiledSampleTime'))
    value = compiled_times (systems, path);
    return;
  endif
  if (any (strcmp (name, {'CompiledPortWidths','CompiledPortDimensions'})))
    value = compiled_ports (systems, path, strcmp (name, 'CompiledPortDimensions'));
    return;
  endif
  if (iscell (path))
    value = cellfun (@(item) get_param (systems, item, name), path, 'UniformOutput', false);
    return;
  endif
  [owner, kind, port] = port_reference (systems, path);
  if (! isempty (kind)), value = get_port_param (systems, owner, kind, port, name); return; endif
  parts = split_path (path);
  index = require_entry (systems, parts{1});
  if (numel (parts) == 1)
    params = systems(index).params;
    switch (name)
      case 'Name', value = parts{1};
      case 'FileName', value = systems(index).file;
      case 'ObjectParameters', value = params;
      case 'Type', value = 'block_diagram';
      case 'BlockDiagramType', value = systems(index).bd_type;
      case 'Handle', value = get_block_handle (systems, parts{1});
      case 'Dirty', value = on_off (systems(index).dirty);
      otherwise
        fields = fieldnames (params);
        match = find (strcmpi (fields, name), 1);
        if (! isempty (match))
          value = params.(fields{match});
        elseif (isfield (systems(index).user_params, name))
          value = systems(index).user_params.(name);
        else
          error ('ob_simulink:UnknownParameter', 'get_param: unknown model parameter ''%s''', name);
        endif
    endswitch
    return;
  endif
  [index, levels, id] = resolve_port_or_block (systems, path);
  diagram = ob_model_at (systems(index).model, levels);
  parent = strjoin (parts(1:end-1), '/');
  if (ischar (id))
    port = diagram.simulink_ports(strcmp ({diagram.simulink_ports.name}, id));
    meta = struct ('BlockType', port.BlockType, 'MaskType', '', 'Kind', port.BlockType, 'Params', port.Params);
    x = 0.5; y = 0.95; display = id;
  else
    block = diagram.blocks(id);
    meta = block_meta (block);
    if (isempty (meta)), meta = native_meta (block); endif
    meta = subsystem_params (outport_view (diagram, id, meta));
    x = block.x; y = block.y; display = display_names (diagram){id};
  endif
  switch (name)
    case 'BlockType', value = meta.BlockType;
    case 'MaskType', value = meta.MaskType;
    case 'Mask', value = on_off (! isempty (meta.MaskType));
    case 'Name', value = display;
    case 'Parent', value = parent;
    case 'Type', value = 'block';
    case 'Handle', value = get_block_handle (systems, path);
    case 'Position', value = xy_to_position (x, y);
    case {'DialogParameters', 'ObjectParameters'}, value = meta.Params;
    case 'Ports'
      value = zeros (1, 10);
      if (! ischar (id)), value = port_counts (diagram, id); endif
    otherwise
      if (ob_r2026b () && ! ischar (id))
        switch (name)
          case {'PortHandles', 'LineHandles'}, value = port_handles (systems, path, strcmp (name, 'LineHandles')); return;
          case 'InputSignalNames', value = port_names (diagram, id, 'input'); return;
          case 'OutputSignalNames', value = port_names (diagram, id, 'output'); return;
        endswitch
      endif
      field = param_field (meta, name);
      if (! isempty (field))
        value = meta.Params.(field);
      elseif (! ischar (id) && isfield (block, 'user_params') && isfield (block.user_params, name))
        value = block.user_params.(name);
      else
        error ('ob_simulink:UnknownParameter', 'get_param: %s block does not have a parameter named ''%s''', meta.BlockType, name);
      endif
  endswitch
endfunction

function demands = port_demands (flat, paths, wanted)
  % The clocks WANTED at the Outports of a body, as a list for each node.
  demands = cell (1, numel (paths));
  for id = find (strcmp ({flat.blocks.type}, 'Outport'))
    port = flat.blocks(id).value;
    if (isscalar (paths{id}) && port <= rows (wanted) && isfinite (wanted(port,1))), demands{id} = wanted(port,:); endif
  endfor
endfunction

function yes = has_constant_state (model)
  % Is there a state that takes its clock from other blocks when its input
  % is constant?
  yes = false;
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    yes = (isfield (block, 'simulink') && (isfield (block.simulink, 'ConstantInputRate') || isfield (block.simulink, 'ConstantRate'))) ...
          || (strcmp (block.type, 'Subsystem') && ! is_masked (block) && has_constant_state (block.value));
    if (yes), return; endif
  endfor
endfunction

function graph = clock_graph (model, inputs = [], merge_rates = [], wanted = [])
  [rates, graph.map, flat, locations, parent, boundary] = virtual_clocks (model, inputs, merge_rates, wanted);
  edges = sortrows (flat.edges, [3 4]);
  [sources, consumers] = ob_c_adjacency (numel (locations), edges(:,[1 3]));
  graph.locations = locations;
  graph.children = cell (size (locations));
  graph.sources = sources;
  graph.transfers = strcmp ({flat.blocks.type}, 'Rate Transition');
  cores = find (strcmp ({flat.blocks.type}, 'Conditional Subsystem'));
  if (! isempty (cores))
    % Resolve upstream bodies before using their output clocks as inputs
    % to another body. Never treat an enable as a data signal.
    [order, looped] = core_order (flat, cores);
    % Feedback through a state inside a body adds no clock of its own. Start
    % the outputs in such a loop without a constraint and repeat until the
    % clocks that reach the bodies no longer change.
    if (! isempty (looped))
      boundary(looped,:) = repmat ([Inf 0], numel (looped), 1);
      rates = ob_signal_clocks (flat, flat.edges, true, parent, boundary, merge_rates);
    endif
    pass = 0;
    while (true)
      pass += 1;
      previous = boundary;
      pending = false;
      for id = order
        body = flat.blocks(id).value;
        mode = ob_execution_mode (body);
        src = sources{id};
        if (pending && (! isempty (looped) || any (isnan (rates(src,1)))))
          rates = ob_signal_clocks (flat, flat.edges, true, parent, boundary, merge_rates);
          pending = false;
        endif
        gate = rates(src(end),:);
        data = rates(src(1:end-1),:);
        action = action_rate_at (model, locations{id});
        if (! isempty (action))
          gate = action;
          data = repmat (action, rows (data), 1);
        endif
        child = struct ('gate', gate);
        proxies = consumers{id};
        if (strcmp (mode, 'enabled') || ob_is_resettable_mode (mode))
          % Reset edges affect state, not the sample times of data ports.
          outside = NaN (numel (proxies), 2);
          if (! isempty (merge_rates) && isempty (action) && has_constant_state (body))
            % Let the other inputs of the blocks behind the body decide.
            open = boundary;
            open(proxies,:) = repmat ([Inf 0], numel (proxies), 1);
            others = ob_signal_clocks (flat, flat.edges, true, parent, open, merge_rates);
            for proxy = proxies'
              outside(flat.blocks(proxy).value,:) = downstream_clock (flat, consumers, proxy, NaN, others, port_demands (flat, locations, wanted));
            endfor
          endif
          child.graph = clock_graph (body, data, merge_rates, outside);
          for proxy = proxies'
            port = flat.blocks(proxy).value;
            boundary(proxy,:) = child.graph.outputs(port,:);
            % A constant output changes only when the control is sampled.
            % Behind a constant control the body runs at the clock of its data.
            if (! isempty (merge_rates) && isinf (boundary(proxy,1)))
              boundary(proxy,:) = gate;
              if (isinf (gate(1)) && ! isempty (data)), boundary(proxy,:) = merge_rates (data); endif
            endif
          endfor
        elseif (ob_is_combined_mode (mode) || any (strcmp (mode, {'rising','falling','either'})))
          % The trigger is always the last control, including when an
          % enable input qualifies the edge at a different sample rate.
          boundary(proxies,:) = repmat (gate, numel (proxies), 1);
        else
          continue;
        endif
        graph.children{id} = child;
        boundary(id,:) = gate;
        pending = true;
      endfor
      if (pending), rates = ob_signal_clocks (flat, flat.edges, true, parent, boundary, merge_rates); endif
      if (pass == 1 && isempty (looped) && ! isempty (merge_rates))
        % A loop closed by an inherited state outside the body has an order
        % but no clock either.
        looped = circular_outputs (flat, rates);
        if (isempty (looped)), break; endif
        boundary(looped,:) = repmat ([Inf 0], numel (looped), 1);
        rates = ob_signal_clocks (flat, flat.edges, true, parent, boundary, merge_rates);
        continue;
      endif
      if (isempty (looped) || isequaln (previous(looped,:), boundary(looped,:))), break; endif
      if (pass > numel (looped) + 2)
        error ('ob_simulink:InconsistentSampleTimes', 'Cannot resolve the sample times of the feedback through %s', ...
               flat.blocks(order(1)).name);
      endif
    endwhile
  endif
  graph.rates = rates;
  graph.outputs = zeros (0,2);
  for id = find (strcmp ({flat.blocks.type}, 'Outport'))
    if (isscalar (locations{id}))
      graph.outputs(flat.blocks(id).value,:) = rates(id,:);
    endif
  endfor
endfunction

function outputs = circular_outputs (flat, rates)
  % Outputs of conditional subsystems without a clock that feed themselves
  % through other nodes without one. A subsystem has the clock of its
  % control input, which says nothing about its outputs.
  n = numel (flat.blocks);
  types = {flat.blocks.type}(:);
  open = isnan (rates(:,1));
  outputs = find (strcmp (types, 'Conditional Output') & open)';
  if (isempty (outputs)), return; endif
  open |= strcmp (types, 'Conditional Subsystem');
  links = flat.edges(open(flat.edges(:,1)) & open(flat.edges(:,3)),[1 3]);
  next = sparse (links(:,1), links(:,2), true, n, n);
  circular = false (size (outputs));
  for k = 1:numel (outputs)
    reached = false (1, n);
    front = outputs(k);
    while (! isempty (front) && ! circular(k))
      front = find (any (next(front,:), 1) & ! reached);
      reached(front) = true;
      circular(k) = reached(outputs(k));
    endwhile
  endfor
  outputs = outputs(circular);
endfunction

function [order, looped] = core_order (flat, cores)
  % Conditional subsystems in execution order. LOOPED lists the outputs of
  % those whose feedback has no execution order as whole units.
  looped = [];
  try
    order = ob_execution_order (flat, true);
  catch err
    links = ob_feedback_links (flat);
    if (! ob_r2026b () || isempty (links)), rethrow (err); endif
    proxies = strcmp ({flat.blocks.type}, 'Conditional Output');
    looped = find (proxies & ismember (1:numel (proxies), flat.edges(ismember (flat.edges(:,1), links(:,3)),3)));
    flat.edges = setdiff (flat.edges, links, 'rows');
    order = ob_execution_order (flat, true);
  end_try_catch
  order = reshape (order(ismember (order, cores)), 1, []);
endfunction

function clocks = block_clocks (graph, path)
  n = numel (path);
  ids = find (cellfun (@(p) n == 0 || (numel (p) >= n && isequal (p(1:n), path)), graph.locations));
  incoming = [graph.sources{ids(graph.transfers(ids))}];
  clocks = graph.rates([ids incoming(:)'],:);
  for id = find (! cellfun (@isempty, graph.children))
    child = graph.children{id};
    prefix = graph.locations{id}(1:end-1);
    m = numel (prefix);
    if (n > m && isequal (path(1:m), prefix))
      if (! isfield (child, 'graph')), clocks = [-1 -1];
      elseif (path(m+1) == 0), clocks = child.gate;
      else clocks = block_clocks (child.graph, path(m+1:end)); endif
      return;
    elseif ((n == 0 || (n <= m && isequal (prefix(1:n), path))) && isfield (child, 'graph'))
      clocks = [clocks; block_clocks(child.graph, [])];
    endif
  endfor
  clocks = unique (clocks, 'rows');
endfunction

function parts = single_rate (kind)
  % Library blocks that run at one rate, whatever their native bodies hold.
  % See library_clocks for the blocks of clock_parameter.
  % PARTS says what Simulink lists next to it for a continuous input: 's'
  % the solver step, 'c' and 'C' a constant part with the offset 0 or Inf,
  % 'p' the rates at which a block compares its second input with the
  % others, 'm' only the solver step.
  switch (kind)
    case {'WrapToZero', 'IntervalTest'}, parts = ' sc';
    case {'SaturationDynamic', 'IntervalTestDynamic'}, parts = ' sp';
    case 'DeadZoneDynamic', parts = ' p';
    case 'CompareToConstant', parts = ' c';
    case 'CompareToZero', parts = ' C';
    case 'Relay', parts = ' s';
    case 'Memory', parts = ' m';
    case 'ManualSwitch', parts = ' k';
    case {'Backlash', 'RateLimiter'}, parts = ' k';
    case {'Gain', 'Abs', 'Sqrt', 'Math', 'Trigonometry', 'Rounding', 'MinMax', 'Signum', 'Bias', 'UnaryMinus', 'SliderGain', ...
          'Polyval', 'DotProduct', 'ReciprocalSqrt', 'SignedSqrt', 'SumOfElements', 'ProductOfElements', 'SineWaveFunction', ...
          'Assignment', 'Saturate', 'DeadZone', 'Quantizer', 'CoulombViscousFriction', 'RelationalOperator', 'Logic', 'ArithShift', ...
          'Switch', 'MultiPortSwitch', 'IndexVector', 'Lookup_n-D', 'Lookup', 'Lookup2D', 'PreLookup', 'InterpolationPrelookup', ...
          'Derivative', 'TransportDelay', 'DataTypeConversion', 'Sin', 'Fcn'}
      parts = ' ';
    otherwise, parts = '';
  endswitch
endfunction

function clocks = library_rates (graph, block, target, step)
  % The rate of a library block, from its output, and the other rates that
  % Simulink lists for the blocks inside its own version.
  parts = single_rate (meta_kind (block_meta (block)));
  clocks = graph_output_rate (graph, target, 1);
  solver = [0 1];
  if (! isnan (step)), solver = [step 0]; endif
  if (isnan (clocks(1)) || any (parts == 'm'))
    if (any (parts == 'm')), clocks = solver; endif
    return;
  elseif (isinf (clocks(1)))
    % The value of the block never changes.
    if (any (parts == 'k')), clocks = solver; endif
    return;
  endif
  if (any (parts == 's') && clocks(1) == 0), clocks = [clocks; solver]; endif
  if (any (parts == 'p'))
    in = arrayfun (@(port) input_rate (graph, block.value, target, port), 1:3, 'UniformOutput', false);
    for pair = {[1 2], [2 3]}
      rates = vertcat (in{pair{1}});
      rates = rates(isfinite (rates(:,1)),:);
      if (! isempty (rates)), clocks(end+1,:) = common_clock (rates); endif
    endfor
  endif
  if (any (parts == 'c')), clocks(end+1,:) = [Inf 0]; endif
  if (any (parts == 'C')), clocks(end+1,:) = [Inf Inf]; endif
  clocks = unique (clocks, 'rows');
endfunction

function rate = input_rate (graph, body, target, port)
  % The clock of the signal at an input port of a library block.
  rate = [NaN NaN];
  for id = find (strcmp ({body.blocks.type}, 'Inport'))
    at = find (cellfun (@(path) isequal (path, [target id]), graph.locations), 1);
    if (body.blocks(id).value == port && ! isempty (at)), rate = graph.rates(at,:); endif
  endfor
endfunction

function value = compiled_times (systems, paths)
  single_query = ! iscell (paths);
  if (single_query), paths = {paths}; endif
  value = targets = cell (size (paths));
  indices = zeros (size (paths));
  for k = 1:numel (paths)
    [indices(k), levels, id] = resolve_port_or_block (systems, paths{k});
    if (ischar (id)), id = 0; endif
    if (isempty (id)), error ('ob_simulink:Usage', 'CompiledSampleTime requires a block'); endif
    targets{k} = [levels id];
  endfor
  for index = unique (indices(:))'
    % Inspect the declared graph before automatic transfers become
    % implementation subsystems with their own internal delay blocks.
    model = realize_entry (systems(index), true, false);
    step = NaN;
    if (ob_r2026b ())
      model = assign_action_rates (link_function_calls (clock_atomic_units (ob_resolve_buses (model)), true), true);
      resolver = virtual_clock_resolver (model, @common_clock);
      model = seed_enabled_states (model, resolver, virtual_clock_resolver (free_constant_states (model), @common_clock));
      step = fixed_step (model, systems(index).params);
      model = settle_clocks (model, virtual_clock_resolver (model, @common_clock, true), true, ...
                             isnan (step) && has_major_clock (model));
      if (! isnan (step)), model = step_iterators (model, step); endif
    endif
    merge_rates = [];
    if (ob_r2026b ()), merge_rates = @common_clock; endif
    graph = clock_graph (model, [], merge_rates);
    for k = reshape (find (indices == index), 1, [])
      target = targets{k};
      iterated = iterated_block (model, target);
      meta = [];
      if (isempty (iterated))
        diagram = ob_model_at (model, target(1:end-1));
        if (target(end) > 0), meta = block_meta (diagram.blocks(target(end))); endif
      endif
      if (! isempty (iterated))
        % The blocks of a loop run once per iteration, without a clock.
        clocks = [-1 -1];
        if (strcmp (iterated.type, 'Constant')), clocks = [Inf 0];
        elseif (waits_for_clock (iterated))
          fixed = constant_parts (meta_kind (block_meta (iterated)), zeros (0, 2));
          clocks = [clocks; fixed(isfinite (fixed(:,2)),:)];
        endif
      elseif (! isempty (meta) && any (strcmp (meta_kind (meta), {'If', 'SwitchCase'})))
        clocks = activation_clock (graph, target, diagram.blocks(target(end)));
      elseif (isfield (meta, 'CallRate') && ! isnan (meta.CallRate(1)))
        clocks = meta.CallRate;
      elseif (target(end) > 0 && is_action_block (diagram.blocks(target(end))) ...
              && ! isnan (diagram.blocks(target(end)).simulink.ActionRate(1)))
        clocks = diagram.blocks(target(end)).simulink.ActionRate;
      elseif (ob_r2026b () && ! isempty (meta) && ! isempty (clock_parameter (meta)))
        clocks = library_clocks (graph, model, target);
      elseif (ob_r2026b () && ! isempty (meta) && ! isempty (single_rate (meta_kind (meta))))
        clocks = library_rates (graph, diagram.blocks(target(end)), target, step);
      elseif (ob_r2026b () && ! isempty (meta) ...
          && (is_discrete_pid (meta) || any (strcmp (meta_kind (meta), ...
              {'Sum','Product','UnitDelay','Delay','DiscreteIntegrator','ZeroOrderHold'}))))
        % These library blocks can expand to a virtual diagram. Report
        % the output clock without including its internal Inport rate.
        clocks = graph_output_rate (graph, target, 1);
        if (isnan (clocks(1)))
          clocks = block_clocks (graph, target);
        elseif (strcmp (meta_kind (meta), 'ZeroOrderHold') && ! meta.InheritState && clocks(2) == 0)
          % A hold without an offset also runs at the clock of a faster input.
          faster = block_clocks (graph, target);
          clocks = [faster(faster(:,1) < clocks(1),:); clocks];
        endif
      else
        clocks = block_clocks (graph, target);
      endif
      if (target(end) > 0)    % the other signals of a bus
        for other = carried_signals (model, target)(2:end), clocks = [clocks; block_clocks(graph, other{1})]; endfor
      endif
      if (rows (clocks) > 1), clocks = unique (clocks, 'rows'); endif
      if (isempty (clocks) || any (isnan (clocks(:))))
        error ('ob_simulink:UnresolvedClock', 'Cannot determine compiled sample times for %s', paths{k});
      endif
      if (rows (clocks) == 1), value{k} = clocks;
      else value{k} = num2cell (clocks, 2); endif
    endfor
  endfor
  if (single_query), value = value{1}; endif
endfunction

function found = iterated_block (model, path)
  % The block at PATH if it is inside an iterator subsystem, or [].
  found = [];
  inside = false;
  for id = path
    if (id == 0), return; endif
    block = model.blocks(id);
    if (strcmp (block.type, 'Subsystem')), model = block.value; endif
    if (inside), found = block; endif
    if (isfield (block, 'simulink') && isfield (block.simulink, 'InputClock'))
      inside = true;
      model = block.value.repeated.template;
    endif
  endfor
endfunction

function model = step_iterators (model, step)
  % Simulink gives an iterator subsystem without a sampled input the step
  % of a fixed-step solver.
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    block = model.blocks(id);
    if (is_masked (block)), continue; endif
    if (isfield (block, 'simulink') && isfield (block.simulink, 'InputClock') && any (block.simulink.ActionRate(1) == [0 Inf]))
      model.blocks(id).simulink.ActionRate = [step 0];
      model.sample_times(id,:) = [step 0];
    endif
    model.blocks(id).value = step_iterators (block.value, step);
  endfor
endfunction

function found = first_iteration (model, path)
  % A block of a For Each or iterator body stands for its copy in the first iteration.
  found = [];
  body = model;
  for id = path
    if (isfield (body, 'repeated') && isfield (body.repeated, 'offset'))
      if (id > 0), id += body.repeated.offset; endif
    elseif (isfield (body, 'repeated'))
      found(end+1) = body.repeated.copy;
      body = body.blocks(found(end)).value;
    endif
    found(end+1) = id;
    if (id > 0), body = body.blocks(id).value; endif
  endfor
endfunction

function value = compiled_ports (systems, paths, dimensions)
  % Compile a fresh copy so workspace changes are visible without running
  % a simulation or mutating the open diagram. Keep data and controls apart.
  % Width inspection should not repeat the simulation warning per query.
  warning ('off', 'ob_simulink:NonuniformDemux', 'local');
  single_query = ! iscell (paths);
  if (single_query), paths = {paths}; endif
  value = targets = cell (size (paths));
  indices = zeros (size (paths));
  for k = 1:numel (paths)
    [indices(k), levels, id] = resolve_port_or_block (systems, paths{k});
    if (ischar (id))
      error ('ob_simulink:UnsupportedFeature', 'Query the parent subsystem for control port dimensions');
    endif
    targets{k} = [levels id];
  endfor
  for index = unique (indices(:))'
    entry = systems(index);
    model = realize_entry (entry, true, true, true);
    config = run_settings (entry.params, model);
    model = external_inputs (model, entry.params, config, entry.name);
    slots = find (indices == index);
    [found, groups] = cellfun (@(path) carried_signals (model, first_iteration (model, path)), targets(slots), 'UniformOutput', false);
    [unused, outputs, inputs] = ob_check_diagram (model, [found{:}]);
    last = 0;
    for j = 1:numel (slots)
      target = targets{slots(j)};
      counts = port_counts (ob_model_at (entry.model, target(1:end-1)), target(end));
      own = last + (1:numel (found{j}));
      last += numel (own);
      value{slots(j)} = port_info (counts, vertcat (outputs{own}), vertcat (inputs{own}), groups{j}, dimensions);
    endfor
  endfor
  if (single_query), value = value{1}; endif
endfunction

function [paths, groups] = carried_signals (model, path)
  % A bus has a port for each signal in the compiled model. PATHS are the
  % blocks with the signals of block PATH, GROUPS the port of each signal
  % ([] when they are the same).
  paths = {path}; groups = struct ('in', [], 'out', []);
  blocks = ob_model_at (model, path(1:end-1)).blocks;
  meta = block_meta (blocks(path(end)));
  if (isfield (meta, 'BusPorts')), groups = meta.BusPorts; return; endif
  if (! isfield (blocks, 'simulink')), return; endif
  copies = find (cellfun (@(other) isfield (other, 'CarrierOf') && other.CarrierOf == path(end), {blocks.simulink}));
  if (isempty (copies)), return; endif
  for id = copies, paths{end+1} = [path(1:end-1) id]; endfor
  groups.out = ones (1, numel (paths));
  ports = max (1, ob_block_ports (blocks(path(end))));
  groups.in = repmat (1:ports, 1, numel (paths));
  % The copies of a switch share its control input.
  control = find (strcmp (meta_kind (meta), {'MultiPortSwitch', 'Switch'}));
  if (! isempty (control)), groups.in(control+ports:ports:end) = 0; endif
endfunction

function value = port_info (counts, outputs, inputs, groups, dimensions)
  value = struct ('Inport', [], 'Outport', [], 'Enable', [], 'Trigger', [], ...
                  'State', [], 'LConn', [], 'RConn', [], 'Ifaction', [], ...
                  'Reset', [], 'Event', []);
  if (counts(1)), value.Inport = bus_sizes (inputs, groups.in, counts(1), dimensions); endif
  if (counts(2)), value.Outport = bus_sizes (outputs, groups.out, counts(2), dimensions); endif
  control = port_sizes ([1 1], dimensions);
  if (counts(3)), value.Enable = control; endif
  if (counts(4)), value.Trigger = control; endif
  if (counts(8)), value.Ifaction = control; endif
  if (counts(9)), value.Reset = control; endif
endfunction

function sizes = bus_sizes (shapes, groups, ports, dimensions)
  % A bus reports its total width, or -2, its number of signals and the
  % dimensions of each signal.
  sizes = [];
  if (isempty (groups)), sizes = port_sizes (shapes(1:ports,:), dimensions); return; endif
  for port = 1:ports
    own = port_sizes (shapes(groups == port,:), dimensions);
    signals = sum (groups == port);
    if (! dimensions), own = sum (own); elseif (signals > 1), own = [-2 signals own]; endif
    sizes = [sizes own];
  endfor
endfunction

function sizes = port_sizes (shapes, dimensions)
  % Simulink concatenates a rank followed by the extents of each port.
  % Both Octave vector orientations represent a default 1-D signal.
  widths = prod (shapes, 2)';
  if (! dimensions), sizes = widths; return; endif
  matrix = all (shapes > 1, 2);
  sizes = zeros (1, 2 * rows (shapes) + sum (matrix));
  offset = 0;
  for k = 1:rows (shapes)
    if (matrix(k))
      sizes(offset + (1:3)) = [2 shapes(k,:)];
      offset += 3;
    else
      sizes(offset + (1:2)) = [1 widths(k)];
      offset += 2;
    endif
  endfor
endfunction

function yes = is_hidden_index (block)
  % A For Each block has an output only to show the iteration number.
  yes = is_call_kind (block, {'ForEach'}) && ! is_true (block.simulink.Params.ShowIterationIndex);
endfunction

function value = port_counts (diagram, id)
  % Simulink's Ports vector [in out enable trigger state lconn rconn
  % ifaction reset event]; 'in' counts data inputs only.
  block = diagram.blocks(id);
  [inputs, outputs] = ob_block_ports (block);
  % The fresh built-in block reports a third provisional port. The
  % executable table has two data inputs (R2026b probe_library).
  meta = block_meta (block);
  if (inputs == 2 && ! isempty (meta) && strcmp (meta_kind (meta), 'Lookup_n-D') ...
      && ! any (ob_edges (diagram)(:, 3) == id))
    inputs = 3;
  endif
  if (isinf (inputs))
    % Function blocks take as many inputs as are wired (at least one).
    edges = ob_edges (diagram);
    inputs = max ([1; edges(edges(:, 3) == id, 4)]);
  endif
  % Octave Blocks gives sinks a pass-through value; Simulink sinks have no output port.
  if (any (strcmp (block.type, {'Scope', 'Outport'})) || is_hidden_index (block)), outputs = 0; endif
  value = zeros (1, 10); value(2) = outputs;
  if (strcmp (block.type, 'Subsystem'))
    mode = ob_execution_mode (block.value);
    called = is_called_block (block) || is_function_call (block.value);
    value(8) = ! called && (is_action (block.value) || is_action_block (block));
    value(3) = ! value(8) && ! called && (strcmp (mode, 'enabled') || ob_is_combined_mode (mode));
    value(4) = called || any (strcmp (mode, {'rising', 'falling', 'either'})) || ob_is_combined_mode (mode);
    value(9) = ob_is_resettable_mode (mode);
    inputs -= sum (value([3 4 8 9]));
  endif
  value(1) = inputs;
endfunction

function text = on_off (flag)
  if (flag), text = 'on'; else text = 'off'; endif
endfunction

function meta = native_meta (block)
  % Simulink-style view of a block built without add_block.
  names = struct ('Constant', 'Constant', 'Time', 'Clock', 'Step', 'Step', 'Gain', 'Gain', ...
                  'Sum', 'Sum', 'Product', 'Product', 'Integrator', 'Integrator', ...
                  'Scope', 'Scope', 'Inport', 'Inport', 'Outport', 'Outport', 'Subsystem', 'SubSystem', ...
                  'Function', 'MATLABFcn', 'Saturation', 'Saturate', 'Switch', 'Switch');
  key = strrep (strrep (block.type, ' ', ''), '-', '');
  if (isfield (names, block.type)), block_type = names.(block.type); else block_type = key; endif
  params = struct ();
  if (isnumeric (block.value) && ! isempty (block.value)), params.Value = mat2str (block.value, 17); endif
  meta = struct ('BlockType', block_type, 'MaskType', '', 'Kind', block_type, 'Params', params);
endfunction

function position = xy_to_position (x, y)
  cx = round (x * 1000); cy = round ((1 - y) * 600);
  position = [cx - 15, cy - 15, cx + 15, cy + 15];
endfunction

function [x, y] = position_to_xy (position)
  if (! isnumeric (position) || numel (position) != 4)
    error ('ob_simulink:InvalidParameter', 'set_param: Position must be [left top right bottom]');
  endif
  x = min (max ((position(1) + position(3)) / 2000, 0.02), 0.98);
  y = min (max (1 - (position(2) + position(4)) / 1200, 0.02), 0.98);
endfunction

%% ---------------------------------------------------------------- search

function paths = find_system (systems, varargin)
  if (isempty (varargin))
    paths = {systems.name}'; return;
  endif
  root = varargin{1}; filters = varargin(2:end);
  depth = Inf;
  keep = true (size (filters));
  for k = 1:2:numel (filters) - 1
    if (any (strcmpi (filters{k}, {'SearchDepth'}))), depth = filters{k+1}; keep(k:k+1) = false; endif
    if (any (strcmpi (filters{k}, {'FollowLinks', 'LookUnderMasks', 'MatchFilter', 'Variants', 'IncludeCommented'})))
      keep(k:k+1) = false;
    endif
  endfor
  filters = filters(keep);
  [index, levels] = resolve_diagram (systems, root);
  candidates = [{root}; collect(systems(index).model, levels, root, depth)];
  paths = {};
  for k = 1:numel (candidates)
    ok = true;
    for j = 1:2:numel (filters)
      try
        value = get_param (systems, candidates{k}, filters{j});
        ok = ischar (value) && strcmp (value, filters{j+1});
      catch
        ok = false;
      end_try_catch
      if (! ok), break; endif
    endfor
    if (ok), paths{end+1, 1} = candidates{k}; endif
  endfor
endfunction

function paths = collect (model, levels, prefix, depth)
  paths = {};
  if (depth < 1), return; endif
  diagram = ob_model_at (model, levels);
  names = display_names (diagram);
  for id = 1:numel (diagram.blocks)
    path = [prefix '/' strrep(names{id}, '/', '//')];
    paths{end+1, 1} = path;
    if (strcmp (diagram.blocks(id).type, 'Subsystem') && ! is_masked (diagram.blocks(id)))
      paths = [paths; collect(model, [levels id], path, depth - 1)];
    endif
  endfor
  if (isfield (diagram, 'simulink_ports'))
    for port = diagram.simulink_ports
      paths{end+1, 1} = [prefix '/' port.name];
    endfor
  endif
endfunction

%% ---------------------------------------------------------------- simulation

function substitution_warning (solver, substitute, model)
  % ode113, ode23s, ode23t and ode23tb have no Octave Blocks
  % implementation. FixedStepAuto with event location runs RK4.
  % Say so whenever such a run integrates continuous
  % states; without them every solver steps the discrete schedule alike.
  if ((any (strcmp (solver, {'ode113', 'ode23s', 'ode23t', 'ode23tb', 'FixedStepAuto'})) ...
       || (strcmp (solver,'ode23') && strcmp (substitute,'ode45'))) ...
      && ob_has_continuous (model))
    if (strcmp (substitute, 'rk4')), substitute = 'ode4'; endif
    warning ('ob_simulink:SolverSubstituted', ...
             'sim: Solver ''%s'' is not implemented in Octave Blocks; this run uses %s', ...
             solver, substitute);
  endif
endfunction

function fixed = fixed_solver (solver)
  fixed = any (strcmp (solver, {'rk4','ode1','ode2','ode3','ode5'}));
endfunction

function [config, options] = run_settings (params, model = [])
  % MODEL (realized) resolves FixedStep 'auto'; without it only the
  % parameters are validated.
  E = @(name) numeric_param (params.(name), name);
  start = E('StartTime'); stop = E('StopTime');
  solver = params.Solver;
  % ode113, ode23s, ode23t and ode23tb run on the nearest solver
  % Octave Blocks has; SimulationMetadata.ModelInfo keeps the Simulink name.
  map = struct ('ode4', 'rk4', 'ode45', 'ode45', 'ode15s', 'ode15s', 'ode23', 'ode23', ...
                'ode113', 'ode45', 'ode23s', 'ode15s', 'ode23t', 'ode15s', 'ode23tb', 'ode15s', ...
                'VariableStepAuto', 'ode45', 'FixedStepAuto', 'rk4');
  % Preserve the historical substitution only in the 1.0.1 profile.
  if (ob_legacy_solver ()), map.ode23 = 'ode45'; endif
  if (ob_r2026b () && fixed_solver (solver) && ! strcmp (solver,'rk4'))
    map.(solver) = solver;
  endif
  if (ob_r2026b () && any (strcmp (solver, {'FixedStepDiscrete', 'VariableStepDiscrete'})))
    % Without continuous states, every solver takes the same steps.
    if (! isempty (model) && ob_has_continuous (model))
      error ('ob_simulink:UnsupportedSolver', ...
             'ob_simulink: Solver ''%s'' cannot integrate continuous states; choose a continuous solver such as ode4 or ode45', solver);
    endif
    map.FixedStepDiscrete = 'rk4'; map.VariableStepDiscrete = 'ode45';
  endif
  if (! isfield (map, solver))
    error ('ob_simulink:UnsupportedSolver', ['ob_simulink: Solver ''%s'' is not supported (ode4, ode45, ode15s, ode23, ode113, ' ...
            'ode23s, ode23t, ode23tb, VariableStepAuto, FixedStepAuto)'], solver);
  endif
  options = struct ('solver', map.(solver));
  if (fixed_solver (options.solver) && ! strcmp (options.solver,'rk4'))
    options.fixed_step_codegen = true;
  endif
  if (! any (strcmpi (params.OutputOption, {'RefineOutputTimes', 'SpecifiedOutputTimes'})))
    error ('ob_simulink:InvalidParameter', 'sim: OutputOption must be RefineOutputTimes or SpecifiedOutputTimes');
  endif
  pulse_times = [];
  if (ob_r2026b () && ! isempty (model) && fixed_solver (options.solver))
    pulses = library_blocks (model, '', 'DiscretePulseGenerator');
    for k = 1:numel (pulses)
      meta = pulses{k}{2};
      if (isfield (meta, 'PulseTimes'))
        pulse_times = [pulse_times meta.PulseTimes(meta.PulseTimes > 0)];
      endif
    endfor
  endif
  span = stop - start;
  maxstep = Inf;
  if (! strcmpi (params.MaxStep, 'auto')), maxstep = E('MaxStep'); options.maxstep = maxstep; endif
  if (strcmpi (params.FixedStep, 'auto'))
    % With fixed-step integration, periodic hits determine the grid even
    % when continuous states are present (R2026b, mixed-rate probe).
    step = [];
    if (! isempty (model) && (((ob_r2026b () || ob_legacy_solver ()) && fixed_solver (options.solver)) ...
                             || ! ob_has_continuous (model)))
      step = common_step ([discrete_times(model) pulse_times]);
    endif
    if (isempty (step) && span == 0), step = min (1, maxstep); endif
    if (isempty (step)), step = min (span / 50, maxstep); endif
  else
    step = E('FixedStep');
  endif
  options.reltol = E('RelTol');
  if (strcmpi (params.AbsTol, 'auto')), options.abstol = 1e-6;
  else options.abstol = E('AbsTol'); endif
  options.zero_crossings = strcmpi (params.ZeroCrossControl, 'EnableAll');
  % Accelerator and Rapid Accelerator run the compiled C accelerator
  % (ob_accelerate); models outside its subset fall back to interpretation.
  if (! strcmp (simulation_mode (params.SimulationMode), 'normal')), options.accelerate = 'auto'; endif
  if (! any (strcmp (params.SaveFormat, {'Array', 'Structure', 'StructureWithTime', 'Dataset'})))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: SaveFormat must be Array, Structure, StructureWithTime or Dataset');
  endif
  if (! any (strcmpi (params.ReturnWorkspaceOutputs, {'on', 'off'})))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: ReturnWorkspaceOutputs must be on or off');
  endif
  if (! any (strcmpi (params.LoadExternalInput, {'on', 'off'})))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: LoadExternalInput must be on or off');
  endif
  if (! ischar (params.OctaveMultiportDiagnostics) ...
      || ! any (strcmpi (params.OctaveMultiportDiagnostics, {'on', 'off'})))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: OctaveMultiportDiagnostics must be on or off');
  endif
  config = ob_validate_config ([start stop step]);
  if (! isempty (pulse_times))
    ratios = pulse_times / step;
    if (any (ratios < 0.5 | ! isfinite (ratios) | abs (ratios - round (ratios)) > min (1/16, 32 * eps (ratios))))
      error ('ob_simulink:InvalidParameter', 'sim: Pulse Generator timing must be an integer multiple of the fixed step size');
    endif
  endif
  if (! isempty (model) && strcmpi (params.MaxStep, 'auto') && ! fixed_solver (options.solver) ...
      && span > 0 && has_major_hold (model))
    % Specified output times can be farther apart than the automatic
    % major-step bound reported by SolverInfo.
    options.maxstep = span / 50;
  endif
  options = ob_solver_options (options);
endfunction

function yes = has_major_hold (model)
  % True when compilation gives an unprotected continuous transfer a
  % major-step hold in the root's virtual hierarchy, i.e. the transfer
  % feeds an Integrator or continuous arithmetic.  ob_compile_model
  % decides, so the test is the one the run uses.  Only holds in the
  % root's virtual hierarchy count: a hold inside a conditional body
  % refreshes when the body executes, which the root step bound does not
  % change.
  yes = false;
  if (! has_unprotected_transfer (model)), return; endif
  try
    flat = ob_compile_model (model, true);
  catch
    return;          % the run reports the compilation error itself
  end_try_catch
  yes = ! isempty (flat.major_holds);
endfunction

function yes = has_unprotected_transfer (model)
  yes = false;
  for id = reshape (find (strcmp ({model.blocks.type}, 'Subsystem')), 1, [])
    child = model.blocks(id).value;
    if (isfield (child, 'unprotected_transfer') || has_unprotected_transfer (child))
      yes = true;
      return;
    endif
  endfor
endfunction

function step = common_step (values)
  step = [];
  if (isempty (values)), return; endif
  step = values(1);
  for value = values(2:end), step = float_gcd (step, value); endfor
  step = str2double (sprintf ('%.15g', step));      % drop rounding residue
endfunction

function yes = continuous_step_source (block)
  yes = isfield (block, 'simulink') && isfield (block.simulink, 'ContinuousStep') ...
        && block.simulink.ContinuousStep;
endfunction

function [values, fastest] = discrete_times (model)
  values = [];
  candidates = zeros (0,2);
  % A continuous source or state makes the solver step the base task.
  % Zero is a candidate for inheritance only, never a periodic hit.
  if (nargout > 1)
    types = {model.blocks.type};
    if (any (ismember (types, {'Time','Integrator','Limited Integrator'})) ...
        || any (arrayfun (@continuous_step_source, model.blocks(strcmp (types, 'Step')))))
      candidates = [0 0];
    endif
  endif
  for id = from_workspace_ids (model)
    rate = model.blocks(id).simulink.WorkspaceRate;
    values = [values rate(rate > 0)];
    if (nargout > 1 && rate(1) >= 0), candidates(end+1,:) = rate; endif
  endfor
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times))
    rates = model.sample_times;
    values = [values rates(rates(:, 1) > 0, 1)' rates(rates(:, 2) > 0, 2)'];
    if (nargout > 1), candidates = [candidates; rates(rates(:,1) > 0,:)]; endif
  endif
  for id = reshape (find (strcmp ({model.blocks.type}, 'Subsystem')), 1, [])
    % A Rate Limiter is inherited or continuous in Simulink, so its
    % Octave-only OctaveSampleTime is not a model rate.
    meta = block_meta (model.blocks(id));
    if (! isempty (meta) && strcmp (meta_kind (meta), 'RateLimiter')), continue; endif
    if (isfield (meta, 'TransferRate'))
      % A deterministic slow-to-fast builder contains only a slow delay.
      values = [values meta.TransferRate(meta.TransferRate > 0)];
      if (nargout > 1 && meta.TransferRate(1) > 0), candidates(end+1,:) = meta.TransferRate; endif
    endif
    if (nargout > 1)
      [child, rate] = discrete_times (model.blocks(id).value);
      if (! isempty (rate)), candidates(end+1,:) = rate; endif
    else
      child = discrete_times (model.blocks(id).value);
    endif
    values = [values child];
  endfor
  if (nargout > 1)
    % Constant input inherits an actual task, including its offset, rather
    % than the solver grid that combines every task's hits.
    % Equal periods resolve to the earliest hit regardless of block order.
    if (isempty (candidates)), fastest = candidates; return; endif
    period = min (candidates(:,1));
    fastest = [period min(candidates(candidates(:,1) == period,2))];
  endif
endfunction

function a = float_gcd (a, b)
  tolerance = 1e-9 * max (a, b);
  while (b > tolerance)
    r = rem (a, b);
    if (b - r <= tolerance), r = 0; endif
    a = b; b = r;
  endwhile
endfunction

function value = numeric_param (text, name)
  if (ischar (text)), value = evalin ('base', text); else value = text; endif
  if (! isnumeric (value) || ! isscalar (value) || ! isreal (value))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: %s must evaluate to a real scalar', name);
  endif
  value = double (value);
endfunction

function varargout = simulate (systems, count, name, varargin)
  index = require_entry (systems, name);
  params = systems(index).params;
  times = [];
  rest = varargin;
  if (! isempty (rest) && isnumeric (rest{1}))
    span = rest{1}; rest(1) = [];
    if (numel (span) == 2), params.StartTime = as_text (span(1)); params.StopTime = as_text (span(2));
    elseif (numel (span) > 2), times = span(:)';
    else params.StopTime = as_text (span); endif
  endif
  overrides = struct ();
  if (! isempty (rest) && isstruct (rest{1})), overrides = rest{1}; rest(1) = []; endif
  % sim(model, Name, Value) always returns one SimulationOutput in Simulink.
  name_value = ! isempty (rest);
  for field = fieldnames (overrides)'
    rest(end+1:end+2) = {field{1}, overrides.(field{1})};
  endfor
  if (mod (numel (rest), 2)), error ('ob_simulink:Usage', 'sim: options must be name/value pairs'); endif
  fields = fieldnames (params);
  for k = 1:2:numel (rest)
    match = find (strcmpi (fields, rest{k}), 1);
    if (isempty (match))
      if (strcmpi (rest{k}, 'SrcWorkspace'))
        if (! strcmpi (rest{k+1}, 'base'))
          error ('ob_simulink:UnsupportedFeature', 'sim: only SrcWorkspace base is supported');
        endif
        continue;
      endif
      if (any (strcmpi (rest{k}, {'SaveOutput', 'SaveTime'}))), continue; endif
      error ('ob_simulink:UnknownParameter', 'sim: unsupported parameter ''%s''', rest{k});
    endif
    params.(fields{match}) = as_text (rest{k+1});
    params = normalize_param (params, fields{match});
  endfor
  % Like Simulink, [t, x, y] = sim (...) needs ReturnWorkspaceOutputs 'off'
  % and the sim(model[, timespan[, options]]) form.
  legacy = ! name_value && strcmpi (params.ReturnWorkspaceOutputs, 'off');
  if (count > 1 && ! legacy)
    error ('ob_simulink:Usage', ['sim: Too many output arguments. Requested %d output(s), but only 1 output(s) available. ' ...
            'The [t, x, y] form needs ReturnWorkspaceOutputs ''off'' and no name/value pairs.'], count);
  endif
  started = clock (); total = tic ();
  [model, inherited_clock, solver_clock] = realize_model (systems(index).model, true, true, true, params);
  [config, options] = run_settings (params, model);
  if (isempty (times) && ! fixed_solver (options.solver) ...
      && strcmpi (params.OutputOption, 'SpecifiedOutputTimes'))
    requested = evaluate (params.OutputTimes, name, 'OutputTimes');
    if (! isnumeric (requested) || ! isreal (requested) || ! isvector (requested) || isempty (requested) ...
        || any (! isfinite (requested)) || any (diff (requested) <= 0))
      error ('ob_simulink:InvalidParameter', 'sim: OutputTimes must be a nonempty strictly increasing finite time vector');
    endif
    requested = double (requested(:)');
    if (requested(1) < config(1) || requested(end) > config(2))
      error ('ob_simulink:OutputTimesOutOfBounds', 'sim: OutputTimes must be within StartTime and StopTime');
    endif
    times = unique ([config(1) requested config(2)]);
  endif
  % Memory and Stop Simulation blocks depend on every step of the solver.
  stepped = ob_r2026b () && (ob_has_stop (model) || ! isempty (library_blocks (model, name, 'Memory')));
  if (stepped && ! isempty (times) && fixed_solver (options.solver))
    % A fixed-step solver keeps its own steps between the given end times.
    config(1:2) = times([1 end]); times = [];
  endif
  fixed_grid = ob_r2026b () && isempty (times) && fixed_solver (options.solver);
  stepped = stepped && ! fixed_solver (options.solver);
  library_context (model, name, fixed_grid || stepped);
  if (fixed_grid)
    [config, times] = solver_grid (config);
  endif
  % An explicit output-time vector can extend beyond the model's settings.
  % Extrapolate workspace inputs over the interval actually being simulated.
  input_config = config;
  if (! isempty (times)), input_config(1:2) = [times(1) times(end)]; endif
  model = external_inputs (model, params, input_config, name);
  if (! solver_clock), model = align_sample_times (model, input_config(1)); endif
  watched = [];
  if (ob_r2026b ()), [model, watched] = watch_merges (model, [], name); endif
  steps = [];
  if (stepped), [steps, options] = major_step_policy (model, options, params.ZeroCrossControl, input_config, ! isempty (times)); endif
  stepped = ! isempty (steps);
  crossings = params.ZeroCrossControl;
  if (stepped), crossings = 'DisableAll'; endif    % the policy locates them
  [model, options] = prepare_solver (model, options, crossings, false);
  prepared = model;
  model = open_feedback (prepared, options);
  % Keep the native fixed-step scheduling options. The selected tableau
  % belongs only to this sim call. The event locator has its own RK4 path.
  ode3 = ob_r2026b () && strcmp (params.Solver, 'FixedStepAuto') && ! options.zero_crossings && ob_has_continuous (model);
  if (! ode3), substitution_warning (params.Solver, options.solver, model); endif
  if (isempty (times) && config(1) == config(2)), times = config(1); endif
  mesh_bound = []; control_events = [];
  if (stepped)
    if (isempty (times)), times = config(1:2); endif
  elseif (isempty (times))
    adaptive = ob_r2026b () && any (strcmp (params.Solver, {'ode23','ode45','ode15s'})) ...
               && ! options.zero_crossings && ob_has_continuous (model);
    if (adaptive)
      [adaptive, control_events] = adaptive_mesh_model (model, ! strcmpi (params.ZeroCrossControl, 'DisableAll'));
      if (! adaptive && any (strcmp (params.Solver,{'ode23','ode45'})) ...
          && ob_has_transport_delay (model))
        candidate = ob_simulink_flow_policy (model, config(1:2), options, params.ZeroCrossControl, false, @delay_mesh_controls);
        adaptive = isfield (candidate,'simulink_delay45');
      endif
      if (adaptive && strcmp (params.Solver,'ode15s'))
        % IDA checks the sign at accepted steps, including the incoming
        % and outgoing sides of direct workspace controls.
        control_events.sources = [control_events.sources control_events.direct];
      endif
    endif
    if (adaptive)
      times = config(1:2);
      mesh_bound = options.maxstep;
      if (! isfinite (mesh_bound)), mesh_bound = (config(2)-config(1))/50; endif
    else
      times = ob_time_grid (config(1), config(2), config(3));
      if (ob_r2026b () && strcmpi (params.FixedStep, 'auto') && ! solver_clock ...
          && ! ob_has_continuous (model) && ! isempty (discrete_times (model)))
        % The grid is the common clock of the model, which counts from zero.
        phase = clock_phase ([config(3) 0], config(1));
        if (config(1) != 0 && phase > 0)
          times = config(1);
          if (config(1) + phase < config(2)), times = [times ob_time_grid(config(1) + phase, config(2), config(3))];
          elseif (config(2) > config(1)), times = config(1:2); endif
        endif
      endif
    endif
    if (inherited_clock && ! fixed_solver (options.solver) && ! ob_has_continuous (model))
      % A variable-step solver still logs intermediate major steps when
      % MaxStep is shorter than the discrete period. Each hit restarts
      % the output grid. Explicitly requested output times bypass this.
      bound = (config(2)-config(1)) / 50;
      if (isfinite (options.maxstep)), bound = options.maxstep; endif
      if (bound > 0 && bound < config(3))
        offsets = ob_time_grid (0, min (config(3), config(2)-config(1)), bound);
        mesh = offsets(1:end-1)' + times(1:end-1);
        margin = min (bound/16, 8*eps (max (abs (config(1:2)))));
        % The first and the last interval can be shorter than the others.
        times = [reshape(mesh(mesh < times(2:end)-margin), 1, []) config(2)];
      endif
    endif
  endif
  if (isempty (mesh_bound))
    % The adaptive mesh locates the controls that it supports itself.
    [prepared, options, located] = locate_controls (prepared, options, crossings);
    if (located), model = open_feedback (prepared, options); endif
    if (located && times(end) > times(1) && (! isfield (options, 'maxstep') || ! isfinite (options.maxstep)))
      options.maxstep = (times(end) - times(1)) / 50;
    endif
  endif
  execution = tic ();
  % Multiport Switch DiagnosticForDefault is checked only on request in 1.x.
  checks = strcmpi (params.OctaveMultiportDiagnostics, 'on');
  [routing, switches] = routing_blocks (model, [], name, checks);
  try
    rows = [];
    if (stepped)
      [candidate, ~, ~, resets] = ob_simulink_flow_policy (model, times, options, crossings, false, @delay_mesh_controls);
      if (isempty (resets)), model = candidate; endif
    elseif (ob_r2026b ())
      [model, times, options, rows] = ob_simulink_flow_policy (model, times, options, params.ZeroCrossControl, false, @delay_mesh_controls);
    else
      model.step_endpoint = fixed_solver (options.solver) && ! ob_legacy_solver ();
    endif
    if (isempty (mesh_bound) && ! isfield (options, 'simulink_delay45')), unlocated_warning (prepared, options, crossings); endif
    if (! fixed_solver (options.solver) && ! stepped), solver_step_warning (prepared); endif
    [result, accelerated, note] = run_model (model, times, options, params.SimulationMode, ode3, mesh_bound, params.ZeroCrossControl, control_events, steps);
    if (! isempty (rows))
      result.t = result.t(rows);
      result.values = result.values(rows,:);
      result.flat_values = result.flat_values(rows,:);
    endif
  catch err
    routing_failure (err, routing);
  end_try_catch
  merge_conflicts (watched, result);
  matches = routing_matches (routing, switches, result);
  routing_shape_check (routing, result, matches(1:numel (routing)));
  diagnostics = switch_diagnostics (switches, result, matches(numel (routing)+1:end));
  execution_time = toc (execution);
  out = struct ('tout', result.t(:));
  variables = {'tout'};
  % yout: root Outports in port order, in the model's SaveFormat.
  ports = find (strcmp ({model.blocks.type}, 'Outport'));
  [unused, order] = sort ([model.blocks(ports).value]);
  ports = ports(order);
  signals = cell (1, numel (ports)); labels = cell (1, numel (ports));
  names = display_names (systems(index).model);
  for k = 1:numel (ports)
    signals{k} = stack (result.values(:, ports(k)));
    labels{k} = [name '/' names{ports(k)}];
  endfor
  dataset = strcmp (params.SaveFormat, 'Dataset');
  if (dataset)
    % Root Outports log like Simulink's yout elements: the element and its
    % timeseries are named after the signal line (Octave Blocks lines have
    % no names, so ''), BlockPath is the Outport and PortType 'inport'.
    elements = dataset_element_list ();
    for k = 1:numel (ports)
      elements(k) = dataset_signal ('', labels{k}, 'inport', 1, result.t(:), signals{k});
      series = bus_timeseries (model, ports(k), result);
      if (! isempty (series)), elements(k).Values = series; endif
    endfor
    out.yout = dataset_struct ('yout', elements);
  else
    out.yout = output_format (signals, labels, result.t(:), params.SaveFormat);
  endif
  if (! isempty (ports)), variables{end+1} = 'yout'; endif
  % To Workspace variables, and logsout entries for Scope blocks (an
  % Octave Blocks extension), anywhere in the virtual hierarchy.  With
  % SaveFormat 'Dataset', logsout is a Dataset with one element per Scope.
  out.logsout = struct ();
  logged = dataset_element_list ();
  for item = result.signal_map
    if (isempty (item.outputs)), continue; endif
    [block, label, variable, format, shown] = block_at (systems(index).model, item.path);
    if (isempty (block)), continue; endif
    data = stack (result.flat_values(:, item.outputs(1)));
    if (! isempty (variable))
      entry = workspace_entry (data, result.t(:), [name '/' label], format);
      if (strcmp (format, 'Timeseries'))
        % Keep the original Structure With Time fields at all output times
        % for callers using the old default. The timeseries view logs hits.
        series = bus_timeseries (model, item.path, result);
        if (isempty (series)), entry = timeseries_entry (entry, model, item.path);
        else entry = series; endif
      endif
      out.(variable) = entry;
      variables{end+1} = variable;
      continue;
    endif
    if (dataset)
      % Simulink's Scope logging layout (BlockPath the Scope, PortType
      % 'inport', PortIndex 1), named after the Scope, as lines have no names.
      logged(end+1) = dataset_signal (shown, [name '/' label], 'inport', 1, result.t(:), data);
    else
      out.logsout.(valid_name (label)) = workspace_entry (data, result.t(:), [name '/' label], format);
    endif
    if (! any (strcmp (variables, 'logsout'))), variables{end+1} = 'logsout'; endif
  endfor
  if (dataset), out.logsout = dataset_struct ('logsout', logged); endif
  out.who = sort (variables)';
  out.ErrorMessage = '';
  out.SimulationMetadata = metadata (name, params, model, config, options, result, started, ...
                                     execution_time, toc (total));
  out.SimulationMetadata.Accelerated = accelerated;
  if (! isempty (note)), diagnostics(end+1).Diagnostic = struct ('message', note); endif
  out.SimulationMetadata.ExecutionInfo = struct ('WarningDiagnostics', diagnostics);
  if (ob_r2026b ())
    info = out.SimulationMetadata.ExecutionInfo;
    info.StopEvent = 'ReachedStopTime'; info.StopEventTime = result.t(end); info.StopEventSource = '';
    info.StopEventDescription = sprintf ('Reached stop time of %.15g', result.t(end));
    if (isfield (result, 'stop_path') && ! isempty (result.stop_path))
      info.StopEvent = 'ModelStop'; info.StopEventTime = result.stop_time;
      info.StopEventSource = [name '/' sink_label(systems(index).model, result.stop_path)];
      info.StopEventDescription = ['Stop requested by ' info.StopEventSource];
    endif
    out.SimulationMetadata.ExecutionInfo = info;
  endif
  out.result = result;
  if (! legacy)
    varargout{1} = out;
  else
    % Legacy outputs; state trajectories are not exposed, so x is empty.
    varargout = {out.tout, [], out.yout};
    varargout = varargout(1:max (1, count));
  endif
endfunction

function [found, switches] = routing_blocks (diagram, prefix, label, checks)
  % API Mux and Demux blocks in the virtual hierarchy (their flattened
  % signals are in ob_run's signal_map), with the output shapes their
  % executable selection matrices imply after any width inference.
  % Reject accidental broadcasting in the remaining runtime cases.
  % SWITCHES lists Multiport Switches to check against DiagnosticForDefault,
  % only when CHECKS (OctaveMultiportDiagnostics 'on') is true.
  found = struct ('path', {}, 'label', {}, 'kind', {}, 'expected', {});
  switches = struct ('path', {}, 'label', {}, 'keys', {}, 'policy', {});
  names = display_names (diagram);
  for id = 1:numel (diagram.blocks)
    block = diagram.blocks(id);
    if (! strcmp (block.type, 'Subsystem')), continue; endif
    meta = block_meta (block);
    kind = '';
    if (! isempty (meta)), kind = meta_kind (meta); endif
    here = [label '/' names{id}];
    if (any (strcmp (kind, {'Mux', 'Demux'})))
      if (isfield (block.value, 'signal_sizes'))
        found(end+1) = struct ('path', [prefix id], 'label', here, 'kind', kind, 'expected', {block.value.signal_sizes});
        continue;
      endif
      inner = block.value.blocks;
      gains = find (strcmp ({inner.type}, 'Gain'));
      if (strcmp (kind, 'Mux'))
        expected = {[rows(inner(gains(1)).value) 1]};
      else
        expected = arrayfun (@(g) [rows(inner(g).value) 1], gains, 'UniformOutput', false);
      endif
      found(end+1) = struct ('path', [prefix id], 'label', here, 'kind', kind, 'expected', {expected});
    elseif (strcmp (kind, 'MultiPortSwitch'))
      if (checks && ! strcmpi (meta.Params.DiagnosticForDefault, 'None'))
        % The builder's first block is the control Inport.
        switches(end+1) = struct ('path', [prefix id 1], 'label', here, ...
                                 'keys', meta.SwitchKeys, 'policy', meta.Params.DiagnosticForDefault);
      endif
    elseif ((isempty (meta) || strcmp (kind, 'SubSystem')) && strcmp (ob_execution_mode (block.value), 'virtual'))
      [nested, controls] = routing_blocks (block.value, [prefix id], here, checks);
      % Concatenating two empty structs in Octave loses their fields.
      if (! isempty (nested)), found = [found nested]; endif
      if (! isempty (controls)), switches = [switches controls]; endif
    endif
  endfor
endfunction

function [model, watched] = watch_merges (model, prefix, label)
  % The time at which each Merge block last had two inputs running in one
  % step, and at which a Selector has an index outside its range. The body
  % of a conditional subsystem has no signals of its own in the result, so
  % an extra output of the executable copy carries them.
  watched = struct ('path', {}, 'port', {}, 'label', {}, 'kind', {});
  names = display_names (model);
  for id = find (strcmp ({model.blocks.type}, 'Subsystem'))
    block = model.blocks(id);
    here = [label '/' names{id}];
    if (is_masked (block))
      node = find (strcmp ({block.value.blocks.name}, 'Conflict'));
      if (any (strcmp (meta_kind (block.simulink), {'Merge', 'Selector', 'MultiPortSwitch', 'IndexVector', 'SecondOrderIntegratorLimited'})) && ! isempty (node))
        watched(end+1) = struct ('path', [prefix id node], 'port', 1, 'label', here, 'kind', meta_kind (block.simulink));
      endif
      continue;
    endif
    if (strcmp (ob_execution_mode (block.value), 'virtual'))
      [body, inner] = watch_merges (block.value, [prefix id], here);
    else
      [body, inner] = watch_merges (block.value, [], here);
      [body, inner] = publish_watches (body, inner, [prefix id]);
    endif
    model.blocks(id).value = body;
    if (! isempty (inner)), watched = [watched inner]; endif
  endfor
endfunction

function [body, watched] = publish_watches (body, watched, path)
  if (isempty (watched)), return; endif
  options = ob_execution_options (body, false);
  policies = options.outputs;
  count = sum (strcmp ({body.blocks.type}, 'Outport'));
  if (ischar (policies)), policies = repmat ({policies}, 1, count); endif
  for k = 1:numel (watched)
    % Bring the signal up through the virtual subsystems of the body.
    [body, source] = publish_signal (body, watched(k).path, watched(k).port);
    body = publish_port (body, source);
    watched(k).path = path; watched(k).port = count + k;
  endfor
  body.execution.outputs = [reshape(policies, 1, []) repmat({'held'}, 1, numel (watched))];
  body.execution.initial_outputs = [options.initial_outputs repmat({-1e300}, 1, numel (watched))];
endfunction

function [model, source] = publish_signal (model, path, port)
  source = [path(1) port];
  if (isscalar (path)), return; endif
  [inner, below] = publish_signal (model.blocks(path(1)).value, path(2:end), port);
  source(2) = sum (strcmp ({inner.blocks.type}, 'Outport')) + 1;
  model.blocks(path(1)).value = publish_port (inner, below);
endfunction

function model = publish_port (model, source)
  id = numel (model.blocks) + 1;
  model.blocks(id).type = 'Outport';
  model.blocks(id).value = sum (strcmp ({model.blocks.type}, 'Outport'));
  model.blocks(id).name = 'Conflict time';
  model.blocks(id).x = .95; model.blocks(id).y = .1;
  model.edges = [ob_edges(model); source id 1];
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times)), model.sample_times(end+1:id,:) = 0; endif
endfunction

function merge_conflicts (watched, result)
  if (isempty (watched)), return; endif
  matches = routing_matches (watched, struct ('path', {}), result);
  first = Inf; label = ''; kind = '';
  for k = 1:numel (watched)
    if (! matches(k)), continue; endif
    times = [result.flat_values{:, result.signal_map(matches(k)).outputs(watched(k).port)}];
    times = times(times > -1e300);
    if (! isempty (times) && times(1) < first), first = times(1); label = watched(k).label; kind = watched(k).kind; endif
  endfor
  if (any (strcmp (kind, {'Selector', 'MultiPortSwitch', 'IndexVector'})))
    name = {'Selector', 'Multiport Switch', 'Index Vector'}{strcmp (kind, {'Selector', 'MultiPortSwitch', 'IndexVector'})};
    error ('ob_simulink:IndexOutOfRange', 'An index of %s block %s is outside its range at t = %.15g', name, label, first);
  elseif (strcmp (kind, 'SecondOrderIntegratorLimited'))
    error ('ob_simulink:UnsupportedFeature', ['%s reaches a limit of x at t = %.15g, where dx/dt returns to zero. ' ...
           'This needs a fixed-step solver'], label, first);
  elseif (isfinite (first))
    error ('ob_simulink:MergeConflict', ...
           'Two inputs of Merge block %s run in the same step, at t = %.15g. Only one of its subsystems may run at a time', label, first);
  endif
endfunction

function matches = routing_matches (routing, switches, result)
  % Match all hierarchical block paths in one batch. A separator keeps
  % paths such as [1 23] and [12 3] distinct.
  wanted = [{routing.path} {switches.path}];
  matches = zeros (size (wanted));
  if (isempty (wanted) || ! isfield (result, 'signal_map') || isempty (result.flat_values)), return; endif
  key = @(path) sprintf ('/%d', path);
  [unused, matches] = ismember (cellfun (key, wanted, 'UniformOutput', false), ...
                                cellfun (key, {result.signal_map.path}, 'UniformOutput', false));
endfunction

function diagnostics = switch_diagnostics (switches, result, matches)
  % Both backends expose the same accepted output samples. Check the
  % control itself since a valid last port may also be the fallback.
  diagnostics = struct ('Diagnostic', {});
  if (isempty (switches)), return; endif
  hits = struct ('sample', {}, 'message', {}, 'policy', {});
  for id = 1:numel (switches)
    item = switches(id);
    match = matches(id);
    if (! match), continue; endif
    samples = result.flat_values(:, result.signal_map(match).outputs(1));
    controls = reshape ([samples{:}], [], numel (samples));
    [channel, sample] = find (! ismember (fix (controls), item.keys), 1);
    if (isempty (sample)), continue; endif
    message = sprintf ('Multiport Switch ''%s'' selected its default port at time %.17g (control %.17g, element %d)', ...
                       item.label, result.t(sample), controls(channel, sample), channel);
    hits(end+1) = struct ('sample', sample, 'message', message, 'policy', item.policy);
  endfor
  [unused, order] = sort ([hits.sample]);
  for k = order
    if (strcmpi (hits(k).policy, 'Error'))
      error ('ob_simulink:MultiportDefault', '%s', hits(k).message);
    endif
    warning ('ob_simulink:MultiportDefault', '%s', hits(k).message);
    diagnostics(end+1).Diagnostic = struct ('message', hits(k).message);
  endfor
endfunction

function routing_shape_check (found, result, matches)
  for id = 1:numel (found)
    item = found(id);
    match = matches(id);
    if (! match), continue; endif
    outputs = result.signal_map(match).outputs;
    for k = 1:min (numel (outputs), numel (item.expected))
      value = result.flat_values(1, outputs(k));
      if (iscell (value)), value = value{1}; endif
      want = item.expected{k};
      if (isequal (size (value), want)), continue; endif
      if (strcmp (item.kind, 'Mux'))
        error ('ob_simulink:MuxWidth', ...
               ['ob_simulink: Mux ''%s'' output is %s where a %d-by-1 vector is expected: each input must be ' ...
                'a scalar or a vector of the expected width. Give explicit widths in Inputs ' ...
                'such as ''[2 1]'' for a column ''[1;2]'' followed by a scalar.'], ...
               item.label, size_text (value), want(1));
      else
        error ('ob_simulink:DemuxWidth', ...
               ['ob_simulink: Demux ''%s'' output %d is %s where %s is expected: the input must be a ' ...
                'vector of %d elements. Give explicit widths in Outputs such as ''[2 1]'' ' ...
                'for a three-element column split into a pair and a scalar.'], ...
               item.label, k, size_text (value), size_text (zeros (want)), sum (cellfun (@(w) w(1), item.expected)));
      endif
    endfor
  endfor
endfunction

function err = identified (err)
  % The native builders and the runtime report sizes and values that do not
  % fit without an identifier of their own.
  if (ob_r2026b () && (isempty (err.identifier) || strcmp (err.identifier, 'Octave:nonconformant-args')))
    err = struct ('message', err.message, 'identifier', 'ob_simulink:InvalidParameter', 'stack', err.stack);
  endif
endfunction

function routing_failure (err, found)
  % A dimension error in a model with Mux/Demux blocks most often comes
  % from an input of an undeclared width; say so next to the engine's text.
  if (isempty (found) || isempty (regexp (err.message, 'nonconformant|dimension|state shape', 'once')))
    rethrow (err);
  endif
  error ('ob_simulink:RoutingWidth', ...
         ['%s\n(ob_simulink: this model has Mux/Demux blocks (%s), whose inputs must be scalars or ' ...
          'vectors of the widths declared in Inputs/Outputs)'], ...
         err.message, strjoin ({found.label}, ', '));
endfunction

function text = size_text (value)
  text = sprintf ('%dx', size (value)); text(end) = [];
endfunction

function [yes, paths] = delay_mesh_controls (model, locate)
  [yes, events] = adaptive_mesh_model (model, locate, {}, true);
  % Delay history advances one accepted step at a time. Watch direct
  % table inputs here too, including between specified output times.
  paths = [events.sources events.direct];
endfunction

function [yes, events] = adaptive_mesh_model (model, locate = false, parents = {}, allow_delay = false)
  events = struct ('times', [], 'sources', {{}}, 'direct', {{}}, 'inputs', {cell(0,2)});
  % Explicit clocks and ordinary workspace tables can be evaluated at
  % solver stages. Other sources of boundaries have separate policies.
  types = {model.blocks.type};
  yes = all ((allow_delay & strcmp (types,'Transport Delay')) ...
             | ismember (types, {'Time','Constant','Integrator','Gain','Sum','Product', ...
             'Scope','Outport','Inport','Unit Delay','Discrete Integrator','Rate Transition','Subsystem'}));
  if (! yes || isfield (model,'unprotected_transfer'))
    yes = false; return;
  endif
  if (isfield (model,'inputs'))
    for k = 1:numel (model.inputs)
      signal = model.inputs{k};
      if (! isfield (signal,'t'))
        yes = false; return;
      endif
    endfor
  endif
  sampled = ismember (types, {'Unit Delay','Discrete Integrator','Rate Transition'});
  if (any (sampled) && (! isfield (model,'sample_times') || any (model.sample_times(sampled,1) <= 0)))
    yes = false; return;
  endif
  for id = find (strcmp (types, 'Subsystem'))
    child = model.blocks(id).value;
    mode = ob_execution_mode (child);
    if (polynomial_product (model.blocks(id))), continue; endif
    triggered = ob_is_combined_mode (mode) || any (strcmp (mode, {'rising','falling','either'}));
    if (triggered)
      % A resolved trigger clock schedules edge detection independently
      % of accepted solver steps. The body inherits event time, so its
      % delays need no periodic clocks of their own.
      if (isfield (model,'sample_times') && ! isempty (model.sample_times) ...
          && model.sample_times(id,1) > 0 ...
          && strcmp (ob_execution_options (child, false).control, 'sampled'))
        continue;
      endif
    endif
    % Each request identifies a port on this subsystem and the control
    % it ultimately feeds. Data Inports can forward a request through
    % several ancestors before the source clock or state is known.
    requests = cell (0,2);
    if (triggered || strcmp (mode, 'enabled') || ob_is_resettable_mode (mode))
      ports = sum (strcmp ({child.blocks.type}, 'Inport'));
      if (ob_is_combined_mode (mode))
        requests = {ports+1,'enabled'; ports+2,mode(9:end)};
      else
        requests = {ports+1,mode};
      endif
    elseif (! strcmp (mode, 'virtual'))
      yes = false; return;
    endif
    if (! triggered)
      owner = struct ('model',model,'id',id);
      [valid, inner] = adaptive_mesh_model (child, locate, [{owner} parents], ...
                                           allow_delay && strcmp (mode,'virtual'));
      if (! valid), yes = false; return; endif
      requests = [requests; inner.inputs];
      if (! isempty (inner.sources))
        prefix = id;
        if (! strcmp (mode,'virtual'))
          % Zero marks a conditional core. Its compiled signal map exists
          % only while the child is initialized, unlike a virtual body.
          if (! ob_has_continuous (child)), yes = false; return; endif
          prefix = [id 0];
        endif
        for path = inner.sources
          events.sources{end+1} = [prefix path{1}];
        endfor
      endif
    endif
    for k = 1:rows (requests)
      port = requests{k,1}; role = requests{k,2};
      source = model.edges(model.edges(:,3) == id & model.edges(:,4) == port,1);
      if (! isscalar (source)), yes = false; return; endif
      if (locate && strcmp (types{source}, 'Inport'))
        input = model.blocks(source).value;
        if (! isempty (parents))
          events.inputs(end+1,:) = {input,role};
          continue;
        endif
        if (! isfield (model,'inputs') || input > numel (model.inputs))
          yes = false; return;
        endif
        signal = model.inputs{input};
        if (! control_table (signal, model.blocks(source)))
          yes = false; return;
        endif
        events.times = [events.times; control_roots(signal,role)];
        events.direct{end+1} = source;
      elseif (locate && smooth_control (model, source, types, parents))
        events.sources{end+1} = source;
      elseif (any (strcmp (role, {'rising','falling','either'})) ...
              || ! (sampled(source) || strcmp (types{source}, 'Constant')))
        yes = false; return;
      endif
    endfor
  endfor
endfunction

function yes = polynomial_product (block)
  % The library's element-wise Product expands to a chain of times
  % functions. Division and arbitrary virtual bodies are not polynomials.
  meta = block_meta (block);
  yes = ! isempty (meta) && strcmp (meta_kind (meta), 'Product') ...
        && all (sum_signs (meta.Params.Inputs, '*/') == '*');
endfunction

function yes = control_table (signal, block)
  % The mesh scheduler brackets repeated times and final switches to
  % zero independently of the roots on each linear segment.
  held = strcmp (signal.method,'zoh');
  yes = (held || strcmp (signal.method,'linear')) && columns (signal.values) == 1;
  if (yes && (held || isfield (signal,'zero_after') || any (diff (signal.t) == 0)))
    meta = block_meta (block);
    yes = ! isempty (meta) && strcmp (meta_kind (meta),'FromWorkspace') ...
          && meta.WorkspaceRate(1) == 0;
  endif
endfunction

function yes = smooth_control (model, source, types, parents)
  % Stop at integrators. Their state is continuous even when the
  % derivative changes at a discrete hit.
  yes = false;
  seen = false (size (types));
  pending = source;
  while (! isempty (pending))
    id = pending(end); pending(end) = [];
    if (seen(id)), continue; endif
    seen(id) = true;
    switch types{id}
      % Only the delay mesh admits Transport Delay blocks. Their stored
      % samples define the control without following a feedback cycle.
      case {'Time','Integrator','Transport Delay'}
        yes = true;
      case 'Inport'
        % Follow a data dependency, not a separate event. The expression
        % in this body is the quantity that must cross zero.
        port = model.blocks(id).value;
        if (isempty (parents))
          yes = isfield (model,'inputs') && port <= numel (model.inputs) ...
                && control_table (model.inputs{port}, model.blocks(id));
          if (! yes), return; endif
          continue;
        endif
        owner = parents{1};
        edges = owner.model.edges;
        parent = edges(edges(:,3) == owner.id & edges(:,4) == port,1);
        if (! isscalar (parent)), yes = false; return; endif
        kinds = {owner.model.blocks.type};
        if (strcmp (kinds{parent}, 'Constant')), continue; endif
        if (! smooth_control (owner.model, parent, kinds, parents(2:end)))
          yes = false; return;
        endif
        yes = true;
      case 'Constant'
        continue;
      case {'Gain','Sum','Product','Subsystem'}
        if (strcmp (types{id},'Subsystem') && ! polynomial_product (model.blocks(id)))
          yes = false; return;
        endif
        pending = [pending model.edges(model.edges(:,3) == id,1)'];
      otherwise
        yes = false; return;
    endswitch
  endwhile
endfunction

function roots = control_roots (signal, mode)
  % Solve each linear segment at zero without overflowing on large,
  % opposite-signed samples. Select only the requested edge direction.
  t = signal.t(:); v = double (signal.values(:));
  held = strcmp (signal.method,'zoh');
  if (held)
    % At a repeated timestamp only the final held row is observable.
    last = [diff(t) != 0; true];
    t = t(last); v = v(last);
  endif
  a = v(1:end-1); b = v(2:end);
  rise = (a < 0 & b >= 0) | (a == 0 & b > 0);
  fall = (a > 0 & b <= 0) | (a == 0 & b < 0);
  if (ob_is_resettable_mode (mode)), mode = mode(7:end); endif
  if (strcmp (mode,'rising')), keep = rise;
  elseif (strcmp (mode,'falling')), keep = fall;
  else keep = rise | fall; endif
  k = find (keep);
  if (held)
    roots = t(k+1);
    return;
  endif
  scale = max (abs (a(k)), abs (b(k)));
  left = abs (a(k)) ./ scale; right = abs (b(k)) ./ scale;
  roots = t(k) + (t(k+1)-t(k)) .* (left ./ (left+right));
  % Preserve exact knots at the ends of zero plateaus.
  roots(right == 0) = t(k(right == 0)+1);
  roots = roots(:);
endfunction

function held = sampled_workspace (model, compiled = false)
  held = true;
  if (! isfield (model,'inputs') || isempty (model.inputs)), return; endif
  if (! compiled), model = ob_compile_model (model); endif
  types = {model.blocks.type};
  targets = model.edges(strcmp (types(model.edges(:,1)), 'External Input'),3);
  held = all (strcmp (types(targets), 'Rate Transition'));
endfunction

function [steps, options] = major_step_policy (model, options, crossings, span, requested)
  % The solver steps for ob_major_steps, or [] if the output times of the
  % ordinary runners already are the steps of Simulink's solver.
  steps = struct ('bound', Inf, 'hits', [], 'jumps', [], 'requested', requested, ...
                  'watch', struct ('path', {}, 'port', {}, 'other', {}, 'level', {}, 'direction', {}));
  steps = watch_diagram (steps, model, [], crossings, span);
  continuous = ob_has_continuous (model);
  if (span(1) == span(2)), steps = []; return; endif
  [periods, fastest] = discrete_times (model);
  if (! continuous && ! requested && ! ob_has_stop (model) && isempty ([steps.hits steps.jumps]) && isempty (steps.watch) ...
      && isempty (periods) && ! isfinite (options.maxstep))
    steps = []; return;
  endif
  if (continuous || isempty (periods) || (! isempty (fastest) && fastest(1) == 0))
    steps.bound = (span(2) - span(1)) / 50;
  endif
  if (isfinite (options.maxstep)), steps.bound = options.maxstep; endif
  options.zero_crossings = false;
endfunction

function steps = watch_diagram (steps, model, prefix, crossings, span)
  % Add the times and signals at which Simulink ends a step in this diagram.
  edges = ob_edges (model);
  rates = ob_sample_times (model);
  for id = 1:numel (model.blocks)
    block = model.blocks(id);
    if (rates(id,1) > 0), continue; endif
    meta = block_meta (block);
    kind = '';
    if (! isempty (meta)), kind = meta_kind (meta); endif
    wired = @(port) edges(find (edges(:,3) == id & edges(:,4) == port, 1),1:2);
    if (isfield (meta, 'PulseTimes') && strcmp (kind, 'DiscretePulseGenerator') && span(2) > span(1))
      first = evaluate (meta.Params.PhaseDelay, kind, 'PhaseDelay');
      count = ceil ((span(2) - first) / meta.PulseTimes(1));
      if (count > 1e6), error ('ob_simulink:UnsupportedFeature', 'sim: Pulse Generator %s has more than 1e6 periods', block.name); endif
      rises = first + (floor ((span(1) - first) / meta.PulseTimes(1)):count) * meta.PulseTimes(1);
      steps.hits = [steps.hits rises rises+meta.PulseTimes(2)];
    endif
    plain = strcmp (block.type, 'Subsystem') && (isempty (meta) || strcmp (kind, 'SubSystem'));
    if (plain)
      mode = ob_execution_mode (block.value);
      clocked = is_action_block (block) && block.simulink.ActionRate(1) > 0;
      if (! strcmp (mode, 'virtual') && ! is_action_block (block) && ! strcmpi (crossings, 'DisableAll') ...
          && (strcmpi (crossings, 'EnableAll') || local_crossings (block.value)))
        ports = sum (strcmp ({block.value.blocks.type}, 'Inport'));
        for port = ports+1:ob_block_ports (block)
          steps = watch_signal (steps, prefix, wired (port), [], 0, edge_direction (mode, port - ports));
        endfor
      endif
      if (clocked), continue; endif
      if (strcmp (mode, 'virtual')), steps = watch_diagram (steps, block.value, [prefix id], crossings, span);
      elseif (strcmp (mode, 'enabled') || ob_is_resettable_mode (mode))
        steps = watch_diagram (steps, block.value, [prefix id 0], crossings, span);
      endif
      continue;
    endif
    if (strcmpi (crossings, 'DisableAll') ...
        || (isfield (meta, 'Params') && isfield (meta.Params, 'ZeroCross') && ! is_true (meta.Params.ZeroCross) ...
            && ! strcmpi (crossings, 'EnableAll')))
      continue;
    endif
    P = @(field) double (evaluate (meta.Params.(field), kind, field));
    switch (kind)
      case 'Step', if (strcmp (block.type, 'Step')), steps.jumps(end+1) = block.value(1); endif
      case 'RelationalOperator'
        if (ob_block_ports (block) == 2), steps = watch_signal (steps, prefix, wired (1), wired (2), 0); endif
      case 'CompareToConstant', steps = watch_signal (steps, prefix, wired (1), [], P('const'));
      case {'CompareToZero', 'Signum', 'Abs', 'CoulombViscousFriction'}, steps = watch_signal (steps, prefix, wired (1), [], 0);
      case 'Ramp', steps.jumps(end+1) = P('start');
      case 'SaturationDynamic'
        steps = watch_signal (steps, prefix, wired (2), wired (1), 0);
        steps = watch_signal (steps, prefix, wired (2), wired (3), 0);
      case 'Switch'
        level = 0;
        if (! strcmp (strrep (meta.Params.Criteria, ' ', ''), 'u2~=0')), level = P('Threshold'); endif
        steps = watch_signal (steps, prefix, wired (2), [], level);
      case 'Saturate'
        steps = watch_signal (steps, prefix, wired (1), [], P('LowerLimit'));
        steps = watch_signal (steps, prefix, wired (1), [], P('UpperLimit'));
      case 'DeadZone'
        steps = watch_signal (steps, prefix, wired (1), [], P('LowerValue'));
        steps = watch_signal (steps, prefix, wired (1), [], P('UpperValue'));
      case 'MinMax'
        % The selected input stops being equal to the output.
        for port = 1:ob_block_ports (block), steps = watch_signal (steps, prefix, [id 1], wired (port), NaN); endfor
      case {'If', 'SwitchCase'}
        for port = unique (edges(edges(:,1) == id,2))', steps = watch_signal (steps, prefix, [id port], [], []); endfor
      case 'Relay', steps = watch_signal (steps, prefix, [id 1], [], []);
      case 'Integrator'
        if (strcmp (block.type, 'Limited Integrator'))
          limits = [block.value.lower(:); block.value.upper(:)];
          for level = limits(isfinite (limits))', steps = watch_signal (steps, prefix, [id 1], [], level); endfor
          if (! strcmp (block.value.reset, 'none'))
            steps = watch_signal (steps, prefix, wired (2), [], 0, edge_direction (['reset_' block.value.reset], 1));
          endif
        endif
    endswitch
  endfor
endfunction

function direction = edge_direction (mode, port)
  % Only the edge that acts on a subsystem or an Integrator is located.
  direction = 0;
  if (port == 2 || ! strncmp (mode, 'enabled', 7))
    if (! isempty (strfind (mode, 'rising'))), direction = 1;
    elseif (! isempty (strfind (mode, 'falling'))), direction = -1; endif
  endif
endfunction

function steps = watch_signal (steps, prefix, source, other, level, direction = 0)
  if (isempty (source)), return; endif
  if (! isempty (other)), other = {[prefix other(1)], other(2)}; endif
  if (! isscalar (level)), level = level(:); endif
  steps.watch(end+1) = struct ('path', [prefix source(1)], 'port', source(2), 'other', {other}, 'level', {level}, 'direction', direction);
endfunction

function [result, accelerated, note] = run_model (model, times, options, mode, ode3, mesh_bound, crossings, control_events, steps = [])
  if (ob_r2026b ()), model.simulink_controls = true; endif
  % Normal mode interprets.  Accelerator modes run ob_run with
  % accelerate = true first, so that a fallback can be reported, and then,
  % exactly like accelerate = 'auto', interpret a model the accelerator
  % cannot take (outside the C subset, no compiler, or Transport Delay
  % capacity), noting why in SimulationMetadata.ExecutionInfo.
  note = ''; accelerated = false;
  % Scalar Outport InitialOutputs take their port's width from the start,
  % as in Simulink, also before a delayed first execution.
  % Inherited arithmetic on a shifted clock has no output until its first
  % hit. Use the same executable-only hold as sampled workspace data, so
  % every consumer (including feedback) observes the same initial zeros.
  if (isfield (model, 'sample_times') && ! isempty (model.sample_times) ...
      && any (model.sample_times(:, 2) > 0))
    [clocks, arithmetic] = ob_signal_clocks (model, ob_edges (model));
    selected = find (arithmetic & clocks(:, 2)' > 0);
    if (! isempty (selected))
      [model, unused, sizes] = ob_expand_initial_outputs (model);
      for id = reshape (selected, 1, [])
        if (! isempty (sizes{id}))
          model = workspace_sampler (model, id, struct ('shape', sizes{id}), clocks(id, :));
        endif
      endfor
    endif
  endif
  model = ob_expand_initial_outputs (model);
  stiff = strcmp (options.solver,'ode15s');
  jumps = []; endings = [];
  delayed = isfield (model,'simulink_delay45');
  if ((((delayed || ! isempty (mesh_bound)) && ! stiff) || ! isempty (steps)) && ! strcmpi (crossings, 'DisableAll') && isfield (model,'inputs'))
    for id = from_workspace_ids (model)
      source = model.blocks(id);
      if (source.simulink.WorkspaceRate(1) != 0), continue; endif
      signal = model.inputs{source.value};
      if (strcmp (signal.method,'linear'))
        jumps = [jumps; signal.t(find (diff (signal.t) == 0))];
      endif
      if (isfield (signal,'zero_after') && signal.zero_after)
        endings(end+1,1) = signal.t(end);
      endif
    endfor
  endif
  jumps = [jumps; endings];
  if (! isempty (steps))
    if (! isequal (options.accelerate, false))
      note = 'Memory and Stop Simulation blocks use the interpreter with a variable-step solver.';
      options.accelerate = false;
    endif
    steps.jumps = [steps.jumps jumps'];
    result = ob_major_steps (model, times, options, steps);
    return;
  endif
  if (delayed && ! isempty (jumps))
    model.ob_mesh_events = struct ('jumps', jumps(jumps > times(1) & jumps < times(end)), ...
                                   'endings', endings(endings > times(1) & endings < times(end)));
  endif
  if (! isempty (mesh_bound))
    planning = options; planning.accelerate = false;
    if (isfield (model,'simulink_delay45'))
      if (strcmpi (mode,'accelerator'))
        compiled = options;
        compiled.accelerate = true;
        compiled.maxstep = mesh_bound;
        try
          result = ob_accelerate (model, times, compiled, 8, true);
          accelerated = true;
          return;
        catch err
          if (! any (strcmp (err.identifier, {'octave_blocks:accelerate_unsupported', ...
                                               'octave_blocks:accelerate_unavailable', ...
                                               'octave_blocks:accelerate_capacity'})))
            rethrow (err);
          endif
          note = err.message;
        end_try_catch
      endif
      result = ob_simulink_mesh45 (model, times, planning, mesh_bound, jumps, endings, control_events);
      if (isempty (note) && ! isequal (options.accelerate,false))
        note = 'Adaptive Transport Delay history uses the interpreter.';
      endif
      return;
    endif
    if (! isequal (options.accelerate,false))
      rapid_workspace = ! stiff && strcmpi (mode,'rapid-accelerator') ...
        && isempty (control_events.times) && isfield (model,'inputs') && ! isempty (model.inputs);
      if (isempty (control_events.sources) && (stiff || rapid_workspace || (isempty (jumps) && sampled_workspace (model))))
        compiled = options;
        compiled.maxstep = mesh_bound;
        compiled.accelerate = true;
        if (stiff && strcmpi (mode,'accelerator')), compiled.accelerate = 'auto'; endif
        try
          accel_model = model;
          if (rapid_workspace)
            accel_model.ob_mesh_events = struct ( ...
              'jumps', jumps(jumps > times(1) & jumps < times(end)), ...
              'endings', endings(endings > times(1) & endings < times(end)));
          endif
          result = ob_accelerate (accel_model, times, compiled, 8, true);
          accelerated = true;
          return;
        catch err
          if (! any (strcmp (err.identifier, {'octave_blocks:accelerate_unsupported', ...
                                               'octave_blocks:accelerate_unavailable', ...
                                               'octave_blocks:accelerate_capacity'})))
            rethrow (err);
          endif
          if (stiff), note = sprintf ('Adaptive ode15s output uses the interpreter. %s',err.message); endif
        end_try_catch
      elseif (stiff)
        note = 'Adaptive ode15s state crossings use the interpreter to preserve event states.';
      endif
    endif
    if (stiff)
      result = ob_simulink_mesh15s (model, times, planning, mesh_bound, control_events.sources);
      return;
    endif
    result = ob_simulink_mesh45 (model, times, planning, mesh_bound, jumps, endings, control_events);
    if (isequal (options.accelerate,false)), return; endif
    if (! isempty (control_events.sources))
      note = ['Adaptive ' options.solver ' state crossings use the interpreter to preserve event states.'];
      return;
    endif
    if (! isempty (result.inputs))
      % The fallback C runner splits integration at every input knot.
      if (! isempty (jumps) || ! sampled_workspace (result.compiled_model, true))
        note = ['Adaptive ' options.solver ' with continuous workspace inputs uses the interpreter to preserve solver-stage sampling.'];
        return;
      endif
    endif
    % Compiled execution accepts an explicit vector of output times.
    times = result.t';
    clear result;
  endif
  if (isfield (model, 'simulink_level45') && ! isequal (options.accelerate, false))
    note = 'Adaptive Simulink level-reset history uses the interpreter.';
    options.accelerate = false;
  endif
  if (ode3)
    if (! isequal (options.accelerate, false))
      compiled = options;
      compiled.solver = 'ode3';
      compiled.fixed_step_codegen = true;
      compiled.accelerate = true;
      try
        result = ob_run (model, times, compiled);
        accelerated = true;
        return;
      catch err
        if (! any (strcmp (err.identifier, {'octave_blocks:accelerate_unsupported', ...
                                            'octave_blocks:accelerate_unavailable', ...
                                            'octave_blocks:accelerate_capacity'})))
          rethrow (err);
        endif
        note = sprintf ('FixedStepAuto uses interpreted ode3. %s', err.message);
      end_try_catch
    endif
    options.accelerate = false;
    model.simulink_ode3 = true;
    result = ob_run (model, times, options);
    result.solver = 'ode3';
    result.solver_options.solver = 'ode3';
    return;
  endif
  if (delayed && isfield (model,'ob_mesh_events') && ! isempty (model.ob_mesh_events.jumps))
    if (! isequal (options.accelerate,false))
      try
        compiled = options;
        compiled.maxstep = model.simulink_delay45;
        compiled.accelerate = true;
        model.ob_mesh_events.requested = true;
        result = ob_accelerate (model,times,compiled,8,true);
        accelerated = true;
        return;
      catch err
        if (! any (strcmp (err.identifier, {'octave_blocks:accelerate_unsupported', ...
                                            'octave_blocks:accelerate_unavailable', ...
                                            'octave_blocks:accelerate_capacity'})))
          rethrow (err);
        endif
        note = err.message;
      end_try_catch
    endif
    options.accelerate = false;
    result = ob_simulink_mesh45 (model, times, options, model.simulink_delay45, jumps, endings, struct ('times',[]), true);
    return;
  endif
  if (isequal (options.accelerate, false))
    result = interpreted_output (model, times, options);
    return;
  endif
  try
    options.accelerate = true;
    result = ob_run (model, times, options);
    accelerated = true;
  catch err
    if (! any (strcmp (err.identifier, {'octave_blocks:accelerate_unsupported', ...
                                        'octave_blocks:accelerate_unavailable', ...
                                        'octave_blocks:accelerate_capacity'})))
      rethrow (err);
    endif
    note = sprintf ('SimulationMode ''%s'' ran in normal (interpreted) mode: %s', mode, err.message);
    options.accelerate = false;
    result = interpreted_output (model, times, options);
    result.accelerate_fallback = struct ('identifier', err.identifier, 'message', err.message);
  end_try_catch
endfunction

function result = interpreted_output (model, times, options)
  if (isfield (model,'simulink_delay45'))
    result = ob_simulink_mesh45 (model, times, options, model.simulink_delay45, [], [], [], true);
  else
    result = ob_run (model, times, options);
  endif
endfunction

function text = simulation_mode (value)
  % Simulink's SimulationMode, case-insensitive and stored in lower case
  % (recorded in simulink-conditional-outputs-reference.json).  Both
  % accelerator modes run Octave Blocks' compiled C accelerator.
  modes = {'normal', 'accelerator', 'rapid-accelerator'};
  match = find (strcmpi (modes, value), 1);
  if (isempty (match))
    if (any (strcmpi (value, {'software-in-the-loop (sil)', 'processor-in-the-loop (pil)', 'external'})))
      error ('ob_simulink:UnsupportedSimulationMode', 'ob_simulink: SimulationMode ''%s'' is not supported (normal, accelerator, rapid-accelerator)', value);
    endif
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Invalid setting for block_diagram parameter ''SimulationMode'': ''%s'' (normal, accelerator, rapid-accelerator)', ...
           value);
  endif
  text = modes{match};
endfunction

function yout = output_format (signals, labels, t, format)
  % Simulink's Array, Structure and StructureWithTime yout formats.
  if (isempty (signals)), yout = []; return; endif
  if (strcmp (format, 'Array'))
    if (all (cellfun (@(s) ndims (s) == 2, signals)))
      yout = [signals{:}];
    else
      yout = signals;          % matrix-valued ports cannot share one array
    endif
    return;
  endif
  time = [];
  if (strcmp (format, 'StructureWithTime')), time = t; endif
  dimensions = cellfun (@sample_dimensions, signals, 'UniformOutput', false);
  entries = struct ('values', signals, 'dimensions', dimensions, 'label', '', 'blockName', labels);
  yout = struct ('time', time, 'signals', entries);
endfunction

function entry = timeseries_entry (entry, model, path)
  for id = path(1:end-1), model = model.blocks(id).value; endfor
  edges = ob_edges (model);
  source = edges(edges(:, 3) == path(end), 1);
  t = entry.time;
  data = entry.signals.values;
  keep = true (size (t));
  if (isscalar (source))
    clocks = ob_signal_clocks (model, edges);
    keep = clock_hits (t, clocks(source, :));
  endif
  entry.Name = '';
  entry.Time = t(keep);
  entry.IsTimeFirst = ndims (data) < 3;
  if (entry.IsTimeFirst), entry.Data = data(keep, :);
  else entry.Data = data(:, :, keep); endif
  entry.Length = numel (entry.Time);
endfunction

function values = bus_timeseries (model, path, result)
  % The bus that enters a root Outport or To Workspace block, as a structure
  % with one timeseries for each signal. [] for an ordinary signal.
  values = [];
  diagram = ob_model_at (model, path(1:end-1));
  meta = block_meta (diagram.blocks(path(end)));
  if (! isfield (meta, 'BusSignals')), return; endif
  edges = ob_edges (diagram);
  sources = edges(edges(:,3) == path(end),1:2);
  if (isfield (block_meta (diagram.blocks(sources(1))), 'SignalHelper'))
    % The block that joins the signals to a vector.
    wires = sortrows (edges(edges(:,3) == sources(1),:), 4);
    sources = wires(:,1:2);
  endif
  clocks = virtual_clock_resolver (model, @common_clock);
  for k = 1:rows (sources)
    source = [path(1:end-1) sources(k,1)];
    item = find (cellfun (@(other) isequal (other, source), {result.signal_map.path}), 1);
    data = stack (result.flat_values(:,result.signal_map(item).outputs(sources(k,2))));
    keep = clock_hits (result.t(:), clocks (source, sources(k,2)));
    if (ndims (data) < 3), data = data(keep,:); else data = data(:,:,keep); endif
    % valid_name differs from Simulink only for a name without a first letter.
    parts = strsplit (meta.BusSignals{k}, '.');
    for j = 1:numel (parts)
      if (isempty (regexp (parts{j}, '^[A-Za-z]', 'once'))), parts{j} = ['signal_' parts{j}]; endif
      parts{j} = valid_name (parts{j});
    endfor
    values = setfield (values, parts{:}, dataset_signal (parts{end}, '', '', 1, result.t(keep)(:), data).Values);
  endfor
endfunction

function keep = clock_hits (t, rate)
  % The output times at which a signal with clock RATE is computed.
  keep = true (size (t));
  if (isinf (rate(1)))
    keep(2:end) = false;
  elseif (rate(1) > 0)
    % The clocks of the executable copy count from the start of the run
    % (align_sample_times).
    origin = 0;
    if (ob_r2026b () && ! isempty (t)), origin = t(1); endif
    ticks = (t - origin - rate(2)) / rate(1);
    keep = ticks >= 0 & abs (ticks - round (ticks)) <= 16 * eps (max (1, abs (ticks)));
  endif
endfunction

function entry = workspace_entry (data, t, label, format)
  % To Workspace layouts ('Structure With Time' is Simulink's struct layout).
  if (strcmp (format, 'Array')), entry = data; return; endif
  time = t;
  if (strcmp (format, 'Structure')), time = []; endif
  signals = struct ('values', data, 'dimensions', sample_dimensions (data), 'label', '');
  entry = struct ('time', time, 'signals', signals, 'blockName', label);
endfunction

function elements = dataset_element_list ()
  elements = struct ('Name', {}, 'PropagatedName', {}, 'BlockPath', {}, 'PortType', {}, 'PortIndex', {}, ...
                     'Values', {});
endfunction

function element = dataset_signal (name, block_path, port_type, port_index, t, data)
  % A Simulink.SimulationData.Signal-like struct whose Values field is a
  % timeseries-like struct.  Data keeps Simulink's layout: N-by-1 for a
  % scalar, N-by-n for a vector, r-by-c-by-N (time last) for a matrix.
  values = struct ('Name', name, 'Time', t, 'Data', data, 'IsTimeFirst', ndims (data) < 3, ...
                   'Length', numel (t));
  element = struct ('Name', name, 'PropagatedName', '', 'BlockPath', block_path, 'PortType', port_type, ...
                    'PortIndex', port_index, 'Values', values);
endfunction

function ds = dataset_struct (name, elements)
  % Simulink.SimulationData.Dataset-like struct (see SIMULINK_API.md):
  % Name, numElements, Elements (the element structs) and the access
  % functions getElement (by index or name), get (the same) and
  % getElementNames, called as ds.getElement (k).  The handles call the
  % public ob_simulink ('dataset_element', ...), so they survive clear
  % functions and Octave's text/binary save and load.  MAT files cannot
  % hold function handles: save rmfield (ds, {'getElement', 'get',
  % 'getElementNames'}) and rebuild it with ob_simulink ('dataset', s).
  names = reshape ({elements.Name}, [], 1);
  ds = struct ('Name', name, 'numElements', numel (elements));
  ds.Elements = elements;
  ds.getElement = @(key) ob_simulink ('dataset_element', name, elements, key);
  ds.get = ds.getElement;
  ds.getElementNames = @() names;
endfunction

function value = dataset_lookup (name, elements, key)
  % Simulink's getElement: an index, or a name giving the element, a
  % Dataset of every match when names repeat, or [] (with Simulink's
  % warning) when nothing matches.
  count = numel (elements);
  if (ischar (key) && (rows (key) == 1 || isempty (key)))
    match = find (strcmp ({elements.Name}, key));
    if (isempty (match))
      warning ('ob_simulink:DatasetElementNotFound', 'Did not find any Dataset element using ''%s''.', key);
      value = [];
    elseif (isscalar (match))
      value = elements(match);
    else
      value = dataset_struct (name, elements(match));
    endif
  elseif (isnumeric (key) && isscalar (key) && isreal (key) && key == fix (key) && key >= 1 && key <= count)
    value = elements(key);
  else
    error ('ob_simulink:DatasetIndex', ...
           'To access an element by index, use a scalar numeric integer from 1 to %d.', count);
  endif
endfunction

function dims = sample_dimensions (data)
  % Size of one logged sample: rows hold samples, a third dimension stacks matrices.
  if (ndims (data) == 3), dims = [rows(data) columns(data)];
  else dims = columns (data); endif
endfunction

function info = metadata (name, params, model, config, options, result, started, execution_time, total_time)
  % Keeps the original fields (Solver is the Octave Blocks solver that ran)
  % and adds Simulink's ModelInfo and TimingInfo layout.
  continuous = ob_has_continuous (model);
  solver = params.Solver;
  fixed = fixed_solver (options.solver) || strcmp (solver, 'FixedStepAuto');
  % Like Simulink, a model without continuous states reports the discrete
  % solver whatever solver was chosen (recorded R2026b: ode4 ->
  % FixedStepDiscrete, ode45 -> VariableStepDiscrete).
  if (! continuous && fixed), solver = 'FixedStepDiscrete';
  elseif (! continuous), solver = 'VariableStepDiscrete';
  elseif (strcmp (solver, 'VariableStepAuto')), solver = 'ode45';
  elseif (strcmp (result.solver, 'ode3')), solver = 'ode3';
  elseif (strcmp (solver, 'FixedStepAuto')), solver = 'ode4'; endif
  if (fixed)
    solver_info = struct ('Type', 'Fixed-Step', 'Solver', solver, 'FixedStepSize', config(3));
  else
    maxstep = (config(2) - config(1)) / 50;
    if (isfield (options, 'maxstep') && isfinite (options.maxstep)), maxstep = options.maxstep; endif
    solver_info = struct ('Type', 'Variable-Step', 'Solver', solver, 'MaxStepSize', maxstep);
  endif
  model_info = struct ('ModelName', name, 'StartTime', config(1), 'StopTime', config(2), ...
                       'SolverInfo', solver_info, 'SimulationMode', params.SimulationMode);
  timing = struct ('WallClockTimestampStart', datestr (started, 'yyyy-mm-dd HH:MM:SS.FFF'), ...
                   'WallClockTimestampStop', datestr (clock (), 'yyyy-mm-dd HH:MM:SS.FFF'), ...
                   'InitializationElapsedWallTime', total_time - execution_time, ...
                   'ExecutionElapsedWallTime', execution_time, 'TotalElapsedWallTime', total_time);
  info = struct ('ModelName', name, 'Solver', result.solver, ...
                 'IntegrationSteps', result.integration_steps, 'Events', {result.events}, ...
                 'ModelInfo', model_info, 'TimingInfo', timing, 'UserString', '', 'UserData', []);
endfunction

function data = stack (values)
  % Stack per-time samples; scalars and row vectors become rows.
  if (all (cellfun (@isscalar, values)))
    data = cell2mat (values(:));
  elseif (all (cellfun (@isvector, values)))
    data = cell2mat (cellfun (@(v) v(:)', values(:), 'UniformOutput', false));
  else
    data = cat (3, values{:});
  endif
endfunction

function [block, label, variable, format, shown] = block_at (model, path)
  % Logged sink at a flattened PATH: To Workspace (VARIABLE and its
  % SaveFormat) or Scope.  Display and Terminator log nothing, like Simulink.
  % SHOWN is the sink's own display name.
  block = []; label = ''; variable = ''; format = 'Structure With Time'; shown = '';
  diagram = model; names = {};
  for k = 1:numel (path)
    if (path(k) > numel (diagram.blocks)), block = []; return; endif
    current = diagram.blocks(path(k));
    if (k == numel (path) && ! strcmp (current.type, 'Scope')), return; endif
    shown = current.name;
    meta = block_meta (current);
    if (! isempty (meta) && isfield (meta, 'DisplayName')), shown = meta.DisplayName; endif
    names{end+1} = shown;
    if (k < numel (path))
      if (! strcmp (current.type, 'Subsystem')), return; endif
      diagram = current.value;
    endif
  endfor
  label = strjoin (names, '/');
  if (isempty (meta))
    block = current;                        % a native Scope
  elseif (strcmp (meta_kind (meta), 'ToWorkspace'))
    variable = evaluate_name (meta.Params.VariableName);
    format = save_format (meta.Params.SaveFormat);
    block = current;
  elseif (strcmp (meta_kind (meta), 'Scope'))
    block = current;
  endif
endfunction

function label = sink_label (model, path)
  names = {};
  for id = path(path > 0)
    block = model.blocks(id);
    names{end+1} = block.name;
    meta = block_meta (block);
    if (! isempty (meta) && isfield (meta, 'DisplayName')), names{end} = meta.DisplayName; endif
    model = block.value;
  endfor
  label = strjoin (names, '/');
endfunction

function name = evaluate_name (text)
  name = strtrim (text);
  if (! isvarname (name)), error ('ob_simulink:InvalidParameter', 'ob_simulink: To Workspace VariableName must be an identifier'); endif
endfunction

function name = valid_name (text)
  name = regexprep (text, '[^A-Za-z0-9_]', '_');
  if (isempty (name) || ! isletter (name(1))), name = ['x' name]; endif
  name = name(1:min (end, namelengthmax ()));
endfunction

function yes = is_true (value)
  if (ischar (value)), yes = any (strcmpi (value, {'on', 'true', '1', 'yes'}));
  else yes = logical (value); endif
endfunction

%% ------------------------------------------------ Phase 1-5 high-priority API

function set_current_system (sys_path)
  setappdata (0, '__octave_blocks_gcs__', sys_path);
endfunction

function set_current_block (blk_path)
  setappdata (0, '__octave_blocks_gcb__', blk_path);
  parts = split_path (blk_path);
  if (numel (parts) >= 2)
    setappdata (0, '__octave_blocks_gcs__', strjoin (parts(1:end-1), '/'));
  else
    setappdata (0, '__octave_blocks_gcs__', blk_path);
  endif
endfunction

function cur = get_current_system (systems)
  cur = getappdata (0, '__octave_blocks_gcs__');
  if (isempty (cur) || ! ischar (cur) || isempty (find_entry (systems, root_name (cur))))
    if (isempty (systems)), cur = '';
    else cur = systems(end).name; endif
  endif
endfunction

function cur = get_current_block (systems)
  cur = getappdata (0, '__octave_blocks_gcb__');
  if (isempty (cur) || ! ischar (cur) || ! path_exists (systems, cur))
    cur = '';
  endif
endfunction

function ok = path_exists (systems, p)
  ok = false;
  if (! ischar (p) || isempty (p)), return; endif
  if (any (p == char (1)))
    [owner, kind, port] = port_reference (systems, p);
    if (isempty (kind) || ! path_exists (systems, owner)), return; endif
    try
      [index, levels, id] = resolve (systems, owner);
      counts = port_counts (ob_model_at (systems(index).model, levels), id);
      if (strcmp (kind, 'inport')), counts(2) = sum (counts([1 3 4 8 9])); endif
      ok = port <= counts(2);
    catch
      ok = false;
    end_try_catch
    return;
  endif
  parts = split_path (p);
  if (isempty (find_entry (systems, parts{1}))), return; endif
  if (numel (parts) == 1), ok = true; return; endif
  try
    resolve_port_or_block (systems, p);
    ok = true;
  catch
    ok = false;
  end_try_catch
endfunction

%% ------------------------------------------------------- ports and lines

function [owner, kind, port] = port_reference (systems, text)
  % The block, kind ('inport', 'outport' or 'line') and number behind a
  % port or line handle, or behind the text that add_line returns. A line
  % is identified by the output port that drives it. KIND is '' for a block.
  owner = ''; kind = ''; port = 0;
  if (! ob_r2026b () || ! ischar (text)), return; endif
  parts = strsplit (text, char (1));
  if (numel (parts) == 3)
    owner = parts{1}; kind = parts{2}; port = str2double (parts{3});
    return;
  endif
  found = regexp (text, '^(.+?):(.+)/(\d+)->.+$', 'tokens', 'once');
  if (isempty (found) || path_exists (systems, text) || ! path_exists (systems, [found{1} '/' found{2}])), return; endif
  owner = [found{1} '/' found{2}]; kind = 'line'; port = str2double (found{3});
endfunction

function value = port_handles (systems, path, lines)
  % PortHandles or LineHandles of a block, in Simulink's order.
  [index, levels, id] = resolve (systems, path);
  diagram = ob_model_at (systems(index).model, levels);
  counts = port_counts (diagram, id);
  edges = ob_edges (diagram);
  names = display_names (diagram);
  parent = strjoin (split_path (path)(1:end-1), '/');
  value = struct ('Inport', [], 'Outport', [], 'Enable', [], 'Trigger', [], 'State', [], ...
                  'LConn', [], 'RConn', [], 'Ifaction', [], 'Reset', [], 'Event', []);
  input = 0;
  for field = {'Inport', 'Enable', 'Trigger', 'Ifaction', 'Reset'}
    for k = 1:counts(strcmp (fieldnames (value), field{1}))
      input++;
      if (! lines), value.(field{1})(k) = port_handle (path, 'inport', input); continue; endif
      wire = edges(edges(:,3) == id & edges(:,4) == input,1:2);
      value.(field{1})(k) = -1;
      if (! isempty (wire)), value.(field{1})(k) = port_handle ([parent '/' strrep(names{wire(1)}, '/', '//')], 'line', wire(2)); endif
    endfor
  endfor
  for k = 1:counts(2)
    if (! lines), value.Outport(k) = port_handle (path, 'outport', k);
    elseif (any (edges(:,1) == id & edges(:,2) == k)), value.Outport(k) = port_handle (path, 'line', k);
    else value.Outport(k) = -1; endif
  endfor
endfunction

function h = port_handle (path, kind, port)
  h = handle_of ([path char(1) kind char(1) sprintf('%d', port)]);
endfunction

function value = get_port_param (systems, owner, kind, port, name)
  [index, levels, id] = resolve (systems, owner);
  diagram = ob_model_at (systems(index).model, levels);
  switch (name)
    case 'Name'
      value = '';
      if (strcmp (kind, 'inport'))
        wire = ob_edges (diagram);
        wire = wire(wire(:,3) == id & wire(:,4) == port,1:2);
        if (! isempty (wire)), value = port_name (diagram.blocks(wire(1)), wire(2)); endif
      else
        value = port_name (diagram.blocks(id), port);
      endif
    case 'Type', value = {'port', 'line'}{1 + strcmp(kind, 'line')};
    case 'Parent'
      value = owner;
      if (strcmp (kind, 'line')), value = strjoin (split_path (owner)(1:end-1), '/'); endif
    case 'PortType', value = kind;
    case 'PortNumber', value = port;
    otherwise
      error ('ob_simulink:UnknownParameter', 'get_param: a %s does not have a parameter named ''%s'' (supported: Name, Type, Parent, PortType, PortNumber)', ...
             kind, name);
  endswitch
endfunction

function systems = set_port_param (systems, owner, kind, port, varargin)
  [index, levels, id] = resolve (systems, owner);
  model = systems(index).model;
  diagram = ob_model_at (model, levels);
  block = diagram.blocks(id);
  for k = 1:2:numel (varargin)
    if (! any (strcmp (varargin{k}, {'Name', 'SignalNameFromLabel'})))
      error ('ob_simulink:UnknownParameter', 'set_param: a %s does not have a parameter named ''%s'' (supported: Name)', kind, varargin{k});
    elseif (strcmp (kind, 'inport'))
      error ('ob_simulink:InvalidParameter', 'set_param: the name of a signal belongs to the output port that drives it');
    elseif (is_call_kind (block, {'BusSelector'}) && ! is_true (block.simulink.Params.OutputAsBus))
      error ('ob_simulink:InvalidParameter', 'set_param: a line from Bus Selector %s has the name of the element it selects', block.name);
    endif
    text = varargin{k+1};
    if (! ischar (text) || rows (text) > 1)
      error ('ob_simulink:InvalidParameter', 'set_param: the name of a line must be text');
    endif
    names = {};
    if (isfield (block, 'signal_names') && iscell (block.signal_names)), names = block.signal_names; endif
    names(end+1:port) = {''};
    names{port} = strtrim (text);
    block.signal_names = names;
  endfor
  diagram.blocks = ob_store_meta_block (diagram.blocks, id, block);
  systems(index).model = ob_set_model_at (model, levels, diagram);
  systems(index).dirty = true;
endfunction

function name = port_name (block, port)
  % The name of the line at output PORT. Simulink shows the element that a
  % Bus Selector selects in angle brackets.
  name = '';
  if (is_call_kind (block, {'BusSelector'}) && ! is_true (block.simulink.Params.OutputAsBus))
    items = bus_items (block.simulink.Params.OutputSignals, block.name);
    name = ['<' regexp(items{port}, '[^.]*$', 'match', 'once') '>'];
  elseif (isfield (block, 'signal_names') && iscell (block.signal_names) && numel (block.signal_names) >= port)
    name = block.signal_names{port};
  endif
endfunction

function names = port_names (diagram, id, direction)
  % Simulink reports the names that a Bus Selector gives only at the other
  % end of its lines.
  counts = port_counts (diagram, id);
  names = repmat ({''}, 1, counts(1 + strcmp (direction, 'output')));
  if (strcmp (direction, 'output') && is_call_kind (diagram.blocks(id), {'BusSelector'}) && ! is_true (diagram.blocks(id).simulink.Params.OutputAsBus)), return; endif
  for k = 1:numel (names)
    if (strcmp (direction, 'output')), names{k} = port_name (diagram.blocks(id), k); continue; endif
    wire = ob_edges (diagram);
    wire = wire(wire(:,3) == id & wire(:,4) == k,1:2);
    if (! isempty (wire)), names{k} = port_name (diagram.blocks(wire(1)), wire(2)); endif
  endfor
endfunction

function h = get_block_handle (systems, arg)
  if (iscell (arg))
    h = cellfun (@(p) get_block_handle (systems, p), arg);
    return;
  endif
  if (isnumeric (arg) && isscalar (arg))
    p = handle_to_path (arg);
    if (isempty (p) || ! path_exists (systems, p)), h = -1; else h = double (arg); endif
    return;
  endif
  if (! ischar (arg) || ! path_exists (systems, arg))
    h = -1; return;
  endif
  h = handle_of (arg);
endfunction

function h = handle_of (arg)
  reg = getappdata (0, '__octave_blocks_handles__');
  if (isempty (reg) || ! isstruct (reg))
    reg = struct ('next', 1001, 'paths', {{}}, 'ids', {[]});
  endif
  idx = find (strcmp (reg.paths, arg), 1);
  if (! isempty (idx))
    h = reg.ids(idx);
  else
    h = double (reg.next);
    reg.next += 1;
    reg.paths{end+1} = arg;
    reg.ids(end+1) = h;
    setappdata (0, '__octave_blocks_handles__', reg);
  endif
endfunction

function p = handle_to_path (h)
  p = '';
  reg = getappdata (0, '__octave_blocks_handles__');
  if (isempty (reg) || ! isstruct (reg)), return; endif
  idx = find (reg.ids == h, 1);
  if (! isempty (idx)), p = reg.paths{idx}; endif
endfunction

function p = path_from_arg (systems, arg)
  if (iscell (arg))
    p = cellfun (@(x) path_from_arg (systems, x), arg, 'UniformOutput', false);
    return;
  endif
  if (ischar (arg))
    p = arg; return;
  endif
  if (isnumeric (arg))
    if (isscalar (arg))
      p = handle_to_path (arg);
      if (isempty (p) || ! path_exists (systems, p))
        error ('ob_simulink:NotFound', 'ob_simulink: invalid Simulink handle');
      endif
    else
      p = cell (size (arg));
      for k = 1:numel (arg)
        pk = handle_to_path (arg(k));
        if (isempty (pk) || ! path_exists (systems, pk))
          error ('ob_simulink:NotFound', 'ob_simulink: invalid Simulink handle');
        endif
        p{k} = pk;
      endfor
    endif
    return;
  endif
  error ('ob_simulink:Usage', 'ob_simulink: expected a block path or handle');
endfunction

function names = all_block_diagrams (systems, filter = '')
  if (isempty (systems)), names = {}; return; endif
  if (isempty (filter))
    names = {systems.name}';
  else
    if (! ischar (filter) || ! any (strcmpi (filter, {'model', 'library', 'subsystem'})))
      error ('ob_simulink:InvalidParameter', 'allBlockDiagrams: type must be ''model'', ''library'', or ''subsystem''');
    endif
    keep = strcmpi ({systems.bd_type}, filter);
    names = {systems(keep).name}';
  endif
endfunction

function systems = add_user_param (systems, path, varargin)
  if (mod (numel (varargin), 2) || isempty (varargin))
    error ('ob_simulink:Usage', 'add_param: use add_param(object, ''Param'', value, ...)');
  endif
  parts = split_path (path);
  index = require_entry (systems, parts{1});
  if (numel (parts) == 1)
    for k = 1:2:numel (varargin)
      if (! ischar (varargin{k}) || ! isvarname (varargin{k}))
        error ('ob_simulink:InvalidName', 'add_param: parameter name must be a valid identifier');
      endif
      systems(index).user_params.(varargin{k}) = varargin{k+1};
    endfor
    systems(index).dirty = true;
    return;
  endif
  [index, levels, id] = resolve (systems, path);
  diagram = ob_model_at (systems(index).model, levels);
  block = diagram.blocks(id);
  if (! isfield (block, 'user_params') || ! isstruct (block.user_params))
    block.user_params = struct ();
  endif
  for k = 1:2:numel (varargin)
    if (! ischar (varargin{k}) || ! isvarname (varargin{k}))
      error ('ob_simulink:InvalidName', 'add_param: parameter name must be a valid identifier');
    endif
    block.user_params.(varargin{k}) = varargin{k+1};
  endfor
  diagram.blocks = ob_store_meta_block (diagram.blocks, id, block);
  systems(index).model = ob_set_model_at (systems(index).model, levels, diagram);
  systems(index).dirty = true;
endfunction

function systems = delete_user_param (systems, path, varargin)
  if (isempty (varargin))
    error ('ob_simulink:Usage', 'delete_param: supply at least one parameter name');
  endif
  parts = split_path (path);
  index = require_entry (systems, parts{1});
  if (numel (parts) == 1)
    for k = 1:numel (varargin)
      if (isfield (systems(index).user_params, varargin{k}))
        systems(index).user_params = rmfield (systems(index).user_params, varargin{k});
      endif
    endfor
    systems(index).dirty = true;
    return;
  endif
  [index, levels, id] = resolve (systems, path);
  diagram = ob_model_at (systems(index).model, levels);
  block = diagram.blocks(id);
  if (isfield (block, 'user_params') && isstruct (block.user_params))
    for k = 1:numel (varargin)
      if (isfield (block.user_params, varargin{k}))
        block.user_params = rmfield (block.user_params, varargin{k});
      endif
    endfor
    diagram.blocks = ob_store_meta_block (diagram.blocks, id, block);
    systems(index).model = ob_set_model_at (systems(index).model, levels, diagram);
    systems(index).dirty = true;
  endif
endfunction

function [systems, replaced] = replace_blocks (systems, sys_arg, varargin)
  % replace_block(sys, 'BlockType', 'Gain', 'simulink/Math Operations/Slider Gain', 'noprompt')
  args = varargin;
  if (! isempty (args) && ischar (args{end}) && strcmpi (args{end}, 'noprompt'))
    args(end) = [];
  endif
  if (numel (args) < 2)
    error ('ob_simulink:Usage', 'replace_block: expected system, search criteria, and replacement library path');
  endif
  replacement = args{end};
  if (isempty (strfind (replacement, '/')))
    replacement = ['built-in/' replacement];
  endif
  filters = args(1:end-1);
  if (numel (filters) == 1)
    filters = {'BlockType', filters{1}};
  endif
  root = path_from_arg (systems, sys_arg);
  matches = find_system (systems, root, filters{:});
  % Exclude the root diagram itself.
  matches = matches(! strcmp (matches, root));
  replaced = {};
  for k = 1:numel (matches)
    old_path = matches{k};
    [index, levels, id] = resolve (systems, old_path);
    diagram = ob_model_at (systems(index).model, levels);
    old_blk = diagram.blocks(id);
    old_x = old_blk.x; old_y = old_blk.y;
    old_name = display_names (diagram){id};
    edges = ob_edges (diagram);
    in_edges = edges(edges(:, 3) == id, :);
    out_edges = edges(edges(:, 1) == id, :);
    names_before = display_names (diagram);
    parent = strjoin (split_path (old_path)(1:end-1), '/');
    in_src = cell (rows (in_edges), 2);
    for e = 1:rows (in_edges)
      in_src{e, 1} = sprintf ('%s/%d', names_before{in_edges(e, 1)}, in_edges(e, 2));
      in_src{e, 2} = sprintf ('%s/%d', old_name, in_edges(e, 4));
    endfor
    out_dst = cell (rows (out_edges), 2);
    for e = 1:rows (out_edges)
      out_dst{e, 1} = sprintf ('%s/%d', old_name, out_edges(e, 2));
      out_dst{e, 2} = sprintf ('%s/%d', names_before{out_edges(e, 3)}, out_edges(e, 4));
    endfor
    systems = delete_block (systems, old_path);
    [systems, new_path] = add_block (systems, replacement, old_path);
    [index2, levels2, id2] = resolve (systems, new_path);
    d2 = ob_model_at (systems(index2).model, levels2);
    d2.blocks(id2).x = old_x; d2.blocks(id2).y = old_y;
    systems(index2).model = ob_set_model_at (systems(index2).model, levels2, d2);
    for e = 1:rows (in_edges)
      try, systems = edit_line (systems, true, parent, in_src{e, 1}, in_src{e, 2}); catch, end_try_catch
    endfor
    for e = 1:rows (out_edges)
      try, systems = edit_line (systems, true, parent, out_dst{e, 1}, out_dst{e, 2}); catch, end_try_catch
    endfor
    replaced{end+1, 1} = new_path;
  endfor
  if (! isempty (replaced)), systems = mark_dirty (systems, root); endif
endfunction

function systems = add_terms (systems, sys_path)
  [index, levels] = resolve_diagram (systems, sys_path);
  diagram = ob_model_at (systems(index).model, levels);
  names = display_names (diagram);
  edges = ob_edges (diagram);
  g_idx = 0; t_idx = 0;
  for id = 1:numel (diagram.blocks)
    pc = port_counts (diagram, id);
    nin = pc(1); nout = pc(2);
    for p = 1:nin
      if (! any (edges(:, 3) == id & edges(:, 4) == p))
        g_idx += 1;
        gname = unique_block_name (systems, sys_path, sprintf ('Ground%d', g_idx));
        [systems, ~] = add_block (systems, 'simulink/Sources/Ground', [sys_path '/' gname]);
        systems = edit_line (systems, true, sys_path, [gname '/1'], sprintf ('%s/%d', names{id}, p));
      endif
    endfor
    for p = 1:nout
      if (! any (edges(:, 1) == id & edges(:, 2) == p))
        t_idx += 1;
        tname = unique_block_name (systems, sys_path, sprintf ('Terminator%d', t_idx));
        [systems, ~] = add_block (systems, 'simulink/Sinks/Terminator', [sys_path '/' tname]);
        systems = edit_line (systems, true, sys_path, sprintf ('%s/%d', names{id}, p), [tname '/1']);
      endif
    endfor
  endfor
  systems = mark_dirty (systems, sys_path);
endfunction

function name = unique_block_name (systems, sys_path, base)
  [index, levels] = resolve_diagram (systems, sys_path);
  used = display_names (ob_model_at (systems(index).model, levels));
  name = base; k = 1;
  while (any (strcmp (used, name)))
    k += 1; name = sprintf ('%s_%d', base, k);
  endwhile
endfunction

function systems = connect_blocks (systems, sys_arg, src_arg, dst_arg, varargin)
  sys_path = path_from_arg (systems, sys_arg);
  src_path = path_from_arg (systems, src_arg);
  dst_path = path_from_arg (systems, dst_arg);
  src_parts = split_path (src_path);
  dst_parts = split_path (dst_path);
  src_name = src_parts{end};
  dst_name = dst_parts{end};
  sport = 1; dport = 1;
  if (numel (varargin) >= 1 && isnumeric (varargin{1})), sport = varargin{1}; endif
  if (numel (varargin) >= 2 && isnumeric (varargin{2})), dport = varargin{2}; endif
  systems = edit_line (systems, true, sys_path, ...
                       sprintf ('%s/%d', src_name, sport), sprintf ('%s/%d', dst_name, dport));
  systems = mark_dirty (systems, sys_path);
endfunction

function systems = delete_contents (systems, sys_path)
  [index, levels] = resolve_diagram (systems, sys_path);
  systems(index).model = ob_set_model_at (systems(index).model, levels, empty_model ());
  systems(index).dirty = true;
endfunction

function [systems, sub_path] = create_subsystem (systems, block_args, varargin)
  paths = path_from_arg (systems, block_args);
  if (ischar (paths)), paths = {paths}; endif
  if (isempty (paths)), error ('ob_simulink:Usage', 'createSubsystem: supply at least one block'); endif
  first_parts = split_path (paths{1});
  parent = strjoin (first_parts(1:end-1), '/');
  [index, levels] = resolve_diagram (systems, parent);
  diagram = ob_model_at (systems(index).model, levels);
  sel_ids = zeros (1, numel (paths));
  for k = 1:numel (paths)
    [~, lv, id] = resolve (systems, paths{k});
    if (! isequal (lv, levels))
      error ('ob_simulink:Usage', 'createSubsystem: all selected blocks must share the same parent diagram');
    endif
    sel_ids(k) = id;
  endfor
  sel_ids = unique (sel_ids);
  sub_name = unique_block_name (systems, parent, 'Subsystem');
  if (! isempty (varargin) && ischar (varargin{1}) && strcmpi (varargin{1}, 'Name') && numel (varargin) >= 2)
    sub_name = varargin{2};
  endif
  sub_path = [parent '/' sub_name];
  edges = ob_edges (diagram);
  names = display_names (diagram);
  in_ext = edges(! ismember (edges(:, 1), sel_ids) & ismember (edges(:, 3), sel_ids), :);
  out_ext = edges(ismember (edges(:, 1), sel_ids) & ! ismember (edges(:, 3), sel_ids), :);
  int_edges = edges(ismember (edges(:, 1), sel_ids) & ismember (edges(:, 3), sel_ids), :);
  % Build child diagram with Inports, selected blocks, and Outports.
  child = empty_model ();
  id_map = zeros (1, numel (diagram.blocks));
  for k = 1:numel (sel_ids)
    child.blocks(k) = diagram.blocks(sel_ids(k));
    id_map(sel_ids(k)) = k;
  endfor
  child.edges = zeros (0, 4);
  for e = 1:rows (int_edges)
    child.edges(end+1, :) = [id_map(int_edges(e, 1)), int_edges(e, 2), id_map(int_edges(e, 3)), int_edges(e, 4)];
  endfor
  % Create one Inport per unique external source (src_id, src_port).
  in_keys = zeros (0, 2);
  in_port_map = zeros (rows (in_ext), 1);
  for e = 1:rows (in_ext)
    key = in_ext(e, 1:2);
    found = find (in_keys(:, 1) == key(1) & in_keys(:, 2) == key(2), 1);
    if (isempty (found))
      in_keys(end+1, :) = key;
      pnum = rows (in_keys);
      in_blk = struct ('type', 'Inport', 'value', pnum, 'name', sprintf ('In%d', pnum), 'x', 0.08, 'y', 0.5);
      child.blocks = ob_store_meta_block (child.blocks, numel (child.blocks) + 1, in_blk);
      in_id = numel (child.blocks);
      in_port_map(e) = pnum;
      child.edges(end+1, :) = [in_id, 1, id_map(in_ext(e, 3)), in_ext(e, 4)];
    else
      in_port_map(e) = found;
      in_id = numel (sel_ids) + found;
      child.edges(end+1, :) = [in_id, 1, id_map(in_ext(e, 3)), in_ext(e, 4)];
    endif
  endfor
  % Create one Outport per unique internal source (src_id, src_port) leaving the group.
  out_keys = zeros (0, 2);
  out_port_map = zeros (rows (out_ext), 1);
  for e = 1:rows (out_ext)
    key = out_ext(e, 1:2);
    found = find (out_keys(:, 1) == key(1) & out_keys(:, 2) == key(2), 1);
    if (isempty (found))
      out_keys(end+1, :) = key;
      pnum = rows (out_keys);
      out_blk = struct ('type', 'Outport', 'value', pnum, 'name', sprintf ('Out%d', pnum), 'x', 0.92, 'y', 0.5);
      child.blocks = ob_store_meta_block (child.blocks, numel (child.blocks) + 1, out_blk);
      out_id = numel (child.blocks);
      out_port_map(e) = pnum;
      child.edges(end+1, :) = [id_map(key(1)), key(2), out_id, 1];
    else
      out_port_map(e) = found;
    endif
  endfor
  % Rebuild parent diagram: keep unselected blocks, add new Subsystem, rewire edges.
  keep_ids = setdiff (1:numel (diagram.blocks), sel_ids);
  new_parent = empty_model ();
  p_map = zeros (1, numel (diagram.blocks));
  for k = 1:numel (keep_ids)
    new_parent.blocks = ob_store_meta_block (new_parent.blocks, k, diagram.blocks(keep_ids(k)));
    p_map(keep_ids(k)) = k;
  endfor
  cx = mean ([diagram.blocks(sel_ids).x]); cy = mean ([diagram.blocks(sel_ids).y]);
  sub_blk = struct ('type', 'Subsystem', 'value', child, 'name', sub_name, 'x', cx, 'y', cy);
  sub_blk.simulink = struct ('BlockType', 'SubSystem', 'MaskType', '', 'Kind', 'SubSystem', 'Params', struct ());
  sub_id = numel (keep_ids) + 1;
  new_parent.blocks = ob_store_meta_block (new_parent.blocks, sub_id, sub_blk);
  new_parent.edges = zeros (0, 4);
  for e = 1:rows (edges)
    s = edges(e, 1); d = edges(e, 3);
    if (! ismember (s, sel_ids) && ! ismember (d, sel_ids))
      new_parent.edges(end+1, :) = [p_map(s), edges(e, 2), p_map(d), edges(e, 4)];
    endif
  endfor
  for pnum = 1:rows (in_keys)
    new_parent.edges(end+1, :) = [p_map(in_keys(pnum, 1)), in_keys(pnum, 2), sub_id, pnum];
  endfor
  for e = 1:rows (out_ext)
    new_parent.edges(end+1, :) = [sub_id, out_port_map(e), p_map(out_ext(e, 3)), out_ext(e, 4)];
  endfor
  systems(index).model = ob_set_model_at (systems(index).model, levels, new_parent);
  systems(index).dirty = true;
  set_current_block (sub_path);
endfunction

function systems = expand_subsystem (systems, sub_path)
  [index, levels, sub_id] = resolve (systems, sub_path);
  parent = ob_model_at (systems(index).model, levels);
  sub_blk = parent.blocks(sub_id);
  if (! strcmp (sub_blk.type, 'Subsystem'))
    error ('ob_simulink:Usage', 'expandSubsystem: ''%s'' is not a Subsystem', sub_path);
  endif
  child = sub_blk.value;
  p_edges = ob_edges (parent);
  c_edges = ob_edges (child);
  % Find Inport and Outport blocks inside child.
  in_ids = find (strcmp ({child.blocks.type}, 'Inport'));
  out_ids = find (strcmp ({child.blocks.type}, 'Outport'));
  body_ids = setdiff (1:numel (child.blocks), [in_ids, out_ids]);
  keep_parent = setdiff (1:numel (parent.blocks), sub_id);
  merged = empty_model ();
  p_map = zeros (1, numel (parent.blocks));
  used_names = {};
  for k = 1:numel (keep_parent)
    b = parent.blocks(keep_parent(k));
    merged.blocks = ob_store_meta_block (merged.blocks, k, b);
    p_map(keep_parent(k)) = k;
    used_names{end+1} = b.name;
  endfor
  c_map = zeros (1, numel (child.blocks));
  for k = 1:numel (body_ids)
    b = child.blocks(body_ids(k));
    base = b.name; nm = base; n = 1;
    while (any (strcmp (used_names, nm))), n += 1; nm = sprintf ('%s_%d', base, n); endwhile
    b.name = nm; used_names{end+1} = nm;
    nid = numel (merged.blocks) + 1;
    merged.blocks = ob_store_meta_block (merged.blocks, nid, b);
    c_map(body_ids(k)) = nid;
  endfor
  merged.edges = zeros (0, 4);
  for e = 1:rows (p_edges)
    if (p_edges(e, 1) != sub_id && p_edges(e, 3) != sub_id)
      merged.edges(end+1, :) = [p_map(p_edges(e, 1)), p_edges(e, 2), p_map(p_edges(e, 3)), p_edges(e, 4)];
    endif
  endfor
  for e = 1:rows (c_edges)
    s = c_edges(e, 1); d = c_edges(e, 3);
    if (c_map(s) > 0 && c_map(d) > 0)
      merged.edges(end+1, :) = [c_map(s), c_edges(e, 2), c_map(d), c_edges(e, 4)];
    endif
  endfor
  % Rewire incoming parent edges through child Inports.
  for e = 1:rows (p_edges)
    if (p_edges(e, 3) == sub_id)
      pnum = p_edges(e, 4);
      in_blk_id = in_ids(arrayfun (@(k) child.blocks(k).value == pnum, in_ids));
      if (! isempty (in_blk_id))
        ce = c_edges(c_edges(:, 1) == in_blk_id(1), :);
        for j = 1:rows (ce)
          if (c_map(ce(j, 3)) > 0)
            merged.edges(end+1, :) = [p_map(p_edges(e, 1)), p_edges(e, 2), c_map(ce(j, 3)), ce(j, 4)];
          endif
        endfor
      endif
    endif
  endfor
  % Rewire outgoing parent edges through child Outports.
  for e = 1:rows (p_edges)
    if (p_edges(e, 1) == sub_id)
      pnum = p_edges(e, 2);
      out_blk_id = out_ids(arrayfun (@(k) child.blocks(k).value == pnum, out_ids));
      if (! isempty (out_blk_id))
        ce = c_edges(c_edges(:, 3) == out_blk_id(1), :);
        for j = 1:rows (ce)
          if (c_map(ce(j, 1)) > 0)
            merged.edges(end+1, :) = [c_map(ce(j, 1)), ce(j, 2), p_map(p_edges(e, 3)), p_edges(e, 4)];
          endif
        endfor
      endif
    endif
  endfor
  systems(index).model = ob_set_model_at (systems(index).model, levels, merged);
  systems(index).dirty = true;
endfunction

function handles = find_blocks (systems, root_arg, varargin)
  root = path_from_arg (systems, root_arg);
  args = varargin;
  opts = struct ('SearchDepth', -1, 'RegExp', false, 'CaseSensitive', true);
  if (! isempty (args) && isstruct (args{end}))
    user_opts = args{end}; args(end) = [];
    if (isfield (user_opts, 'SearchDepth')), opts.SearchDepth = user_opts.SearchDepth; endif
    if (isfield (user_opts, 'RegExp')), opts.RegExp = logical (user_opts.RegExp); endif
    if (isfield (user_opts, 'CaseSensitive')), opts.CaseSensitive = logical (user_opts.CaseSensitive); endif
  endif
  depth = Inf;
  if (opts.SearchDepth >= 0), depth = opts.SearchDepth; endif
  [index, levels] = resolve_diagram (systems, root);
  candidates = collect (systems(index).model, levels, root, depth);
  handles = [];
  for k = 1:numel (candidates)
    ok = true;
    for j = 1:2:numel (args)
      try
        val = get_param (systems, candidates{k}, args{j});
        pat = args{j+1};
        if (! ischar (val)), ok = isequal (val, pat);
        elseif (opts.RegExp)
          if (opts.CaseSensitive), ok = ! isempty (regexp (val, pat, 'once'));
          else ok = ! isempty (regexpi (val, pat, 'once')); endif
        else
          if (opts.CaseSensitive), ok = strcmp (val, pat);
          else ok = strcmpi (val, pat); endif
        endif
      catch
        ok = false;
      end_try_catch
      if (! ok), break; endif
    endfor
    if (ok), handles(end+1, 1) = get_block_handle (systems, candidates{k}); endif
  endfor
endfunction

function handles = find_blocks_of_type (systems, root_arg, btype, varargin)
  handles = find_blocks (systems, root_arg, 'BlockType', btype, varargin{:});
endfunction

function systems = arrange_system (systems, sys_path)
  [index, levels] = resolve_diagram (systems, sys_path);
  diagram = ob_model_at (systems(index).model, levels);
  n = numel (diagram.blocks);
  if (n == 0), return; endif
  edges = ob_edges (diagram);
  level = zeros (1, n);
  for iter = 1:n
    changed = false;
    for e = 1:rows (edges)
      u = edges(e, 1); v = edges(e, 3);
      if (u != v && level(v) < level(u) + 1)
        level(v) = level(u) + 1; changed = true;
      endif
    endfor
    if (! changed), break; endif
  endfor
  max_lvl = max (level);
  for l = 0:max_lvl
    ids = find (level == l);
    x = 0.08 + 0.84 * (l / max (1, max_lvl));
    m = numel (ids);
    for j = 1:m
      y = 0.85 - 0.70 * ((j - 0.5) / m);
      diagram.blocks(ids(j)).x = x;
      diagram.blocks(ids(j)).y = y;
    endfor
  endfor
  systems(index).model = ob_set_model_at (systems(index).model, levels, diagram);
  systems(index).dirty = true;
endfunction

function order_paths = get_execution_order (systems, sys_path)
  index = require_entry (systems, sys_path);
  model = realize_entry (systems(index));
  flat = ob_compile_model (model, true);
  order = ob_execution_order (flat, true);
  n = numel (order);
  order_paths = cell (n, 1);
  for k = 1:n
    id = order(k);
    order_paths{k} = [systems(index).name '/' flat.blocks(id).name];
  endfor
endfunction

function st = get_sample_times (systems, sys_path)
  index = require_entry (systems, sys_path);
  model = realize_entry (systems(index));
  flat = ob_compile_model (model, true);
  rates = flat.sample_times;
  if (isempty (rates)), rates = [0 0]; endif
  urates = unique (rates, 'rows');
  st = struct ('Value', {}, 'Description', {});
  for k = 1:rows (urates)
    val = urates(k, :);
    if (isinf (val(1))), desc = 'Constant';
    elseif (val(1) == 0), desc = 'Continuous';
    else desc = sprintf ('Discrete (Ts = %g)', val(1)); endif
    st(k) = struct ('Value', val, 'Description', desc);
  endfor
endfunction

function info = mdl_info (file)
  if (! ischar (file) || isempty (file))
    error ('ob_simulink:Usage', 'Simulink.MDLInfo: expected a model file path');
  endif
  [folder, name, ext] = fileparts (file);
  if (isempty (ext)), file = [file '.mat']; endif
  if (! exist (file, 'file'))
    error ('ob_simulink:NotFound', 'Simulink.MDLInfo: file ''%s'' not found', file);
  endif
  [model, config, options] = ob_load_model (file);
  desc = '';
  if (isfield (model, 'description')), desc = model.description; endif
  meta = struct ('BlockCount', numel (model.blocks), 'EdgeCount', rows (ob_edges (model)), ...
                 'Solver', options.solver, 'Config', config);
  info = struct ('BlockDiagramName', name, 'FileName', file, 'Description', desc, ...
                 'Metadata', meta, 'ReleaseName', 'Octave-Blocks 1.1.0');
endfunction

function cs = make_config_set (name, params)
  cs = struct ('Name', name, 'Type', 'ConfigSet', 'Params', params);
endfunction

function entry = sync_active_config_from_params (entry, params)
  for k = 1:numel (entry.config_sets)
    if (strcmp (entry.config_sets{k}.Name, entry.active_config))
      entry.config_sets{k}.Params = params;
      return;
    endif
  endfor
endfunction

function systems = attach_config_set (systems, sys_name, cs, allow_rename = false)
  idx = require_entry (systems, sys_name);
  if (! isstruct (cs) || ! isfield (cs, 'Name') || ! isfield (cs, 'Params'))
    error ('ob_simulink:InvalidParameter', 'attachConfigSet: expected a Simulink.ConfigSet struct');
  endif
  merged = default_params ();
  fnames = fieldnames (cs.Params);
  for k = 1:numel (fnames)
    merged.(fnames{k}) = cs.Params.(fnames{k});
  endfor
  cs.Params = merged;
  existing = cellfun (@(c) c.Name, systems(idx).config_sets, 'UniformOutput', false);
  if (any (strcmp (existing, cs.Name)))
    if (! allow_rename)
      error ('ob_simulink:NameInUse', 'attachConfigSet: ConfigSet ''%s'' is already attached', cs.Name);
    endif
    base = cs.Name; n = 1;
    while (any (strcmp (existing, sprintf ('%s%d', base, n)))), n += 1; endwhile
    cs.Name = sprintf ('%s%d', base, n);
  endif
  systems(idx).config_sets{end+1} = cs;
  systems(idx).dirty = true;
endfunction

function [systems, cs] = detach_config_set (systems, sys_name, cs_name)
  idx = require_entry (systems, sys_name);
  if (strcmp (systems(idx).active_config, cs_name))
    error ('ob_simulink:Usage', 'detachConfigSet: cannot detach the active ConfigSet ''%s''', cs_name);
  endif
  names = cellfun (@(c) c.Name, systems(idx).config_sets, 'UniformOutput', false);
  pos = find (strcmp (names, cs_name), 1);
  if (isempty (pos))
    error ('ob_simulink:NotFound', 'detachConfigSet: ConfigSet ''%s'' not found', cs_name);
  endif
  cs = systems(idx).config_sets{pos};
  systems(idx).config_sets(pos) = [];
  systems(idx).dirty = true;
endfunction

function cs = get_active_config_set (systems, sys_name)
  idx = require_entry (systems, sys_name);
  cs = get_config_set (systems, sys_name, systems(idx).active_config);
endfunction

function systems = set_active_config_set (systems, sys_name, cs_name)
  idx = require_entry (systems, sys_name);
  cs = get_config_set (systems, sys_name, cs_name);
  systems(idx).active_config = cs.Name;
  merged = default_params ();
  fnames = fieldnames (cs.Params);
  for k = 1:numel (fnames)
    merged.(fnames{k}) = cs.Params.(fnames{k});
  endfor
  systems(idx).params = merged;
  systems(idx).dirty = true;
endfunction

function cs = get_config_set (systems, sys_name, cs_name)
  idx = require_entry (systems, sys_name);
  names = cellfun (@(c) c.Name, systems(idx).config_sets, 'UniformOutput', false);
  pos = find (strcmp (names, cs_name), 1);
  if (isempty (pos))
    error ('ob_simulink:NotFound', 'getConfigSet: ConfigSet ''%s'' not found', cs_name);
  endif
  cs = systems(idx).config_sets{pos};
endfunction

function names = get_config_sets (systems, sys_name)
  idx = require_entry (systems, sys_name);
  names = cellfun (@(c) c.Name, systems(idx).config_sets, 'UniformOutput', false);
endfunction

function varargout = dlinmod_system (systems, sys_name, ts = 0, x = [], u = [])
  idx = require_entry (systems, sys_name);
  graph = ob_linmod_model (realize_entry (systems(idx)));
  sys = ob_linearize (graph, x, u);
  if (ts > 0 && ! isempty (sys.A))
    [Ad, Bd, Cd, Dd] = ob_c2d_state_space (sys.A, sys.B, sys.C, sys.D, ts);
    varargout = {Ad, Bd, Cd, Dd};
  else
    varargout = {sys.A, sys.B, sys.C, sys.D};
  endif
endfunction

function varargout = findop_system (systems, command, sys_name, varargin)
  idx = require_entry (systems, sys_name);
  graph = ob_linmod_model (realize_entry (systems(idx)));
  op = ob_findop (graph, varargin{:});
  if (strcmp (command, 'trim'))
    varargout = {op.x, op.u, op.y, op.dx};
  else
    varargout = {op};
  endif
endfunction

%% ------------------------------------------------------------ Wave A helpers

function outs = simulate_input_array (systems, sim_in, varargin)
  stop_on_error = 'off';
  for k = 1:2:numel (varargin)
    if (k + 1 <= numel (varargin) && strcmpi (varargin{k}, 'StopOnError'))
      stop_on_error = varargin{k+1};
    endif
  endfor
  n = numel (sim_in);
  if (n == 0)
    outs = struct ([]);
    return;
  endif
  out_cells = cell (size (sim_in));
  for k = 1:n
    si = sim_in(k);
    try
      if (! isempty (si.PreSimFcn) && isa (si.PreSimFcn, 'function_handle'))
        si_new = si.PreSimFcn (si);
        if (! isempty (si_new)), si = si_new; endif
      endif
      mname = si.ModelName;
      if (isempty (find_entry (systems, mname)))
        error ('ob_simulink:NotFound', 'sim: system ''%s'' is not loaded', mname);
      endif
      % Work on a snapshot of systems so SimulationInput never mutates the loaded model.
      sys_work = systems;
      % Apply BlockParameters
      for j = 1:numel (si.BlockParameters)
        bp = si.BlockParameters(j);
        sys_work = set_param (sys_work, bp.BlockPath, bp.Name, bp.Value);
      endfor
      % Collect ModelParameters overrides
      mparams = {};
      for j = 1:numel (si.ModelParameters)
        mp = si.ModelParameters(j);
        mparams(end+1:end+2) = {mp.Name, mp.Value};
      endfor
      % Undo each assignment even when a later override or simulation fails.
      vars = si.Variables;
      if (! isempty (si.ExternalInput))
        ext_var = sprintf ('__ob_simin_ext_%d__', k);
        while (any (strcmp ({vars.Name}, ext_var)))
          ext_var = [ext_var '_'];
        endwhile
        vars(end+1) = struct ('Name', ext_var, 'Value', {si.ExternalInput}, ...
                              'Workspace', 'global-workspace');
        mparams(end+1:end+2) = {'LoadExternalInput', 'on', 'ExternalInput', ext_var};
      endif
      saved_vars = struct ('name', {}, 'existed', {}, 'value', {});
      unwind_protect
        for j = 1:numel (vars)
          v = vars(j);
          if (! isvarname (v.Name))
            error ('ob_simulink:InvalidParameter', 'Invalid workspace variable name');
          endif
          ex = evalin ('base', sprintf ('exist (''%s'', ''var'')', v.Name));
          old_val = [];
          if (ex), old_val = evalin ('base', v.Name); endif
          saved_vars(end+1) = struct ('name', v.Name, 'existed', logical (ex), 'value', {old_val});
          assignin ('base', v.Name, v.Value);
        endfor
        out = simulate (sys_work, 1, mname, mparams{:});
        if (! isempty (si.UserString))
          out.SimulationMetadata.UserString = si.UserString;
        endif
        if (! isempty (si.UserData))
          out.SimulationMetadata.UserData = si.UserData;
        endif
      unwind_protect_cleanup
        for j = numel (saved_vars):-1:1
          if (saved_vars(j).existed)
            assignin ('base', saved_vars(j).name, saved_vars(j).value);
          else
            evalin ('base', sprintf ('clear (''%s'')', saved_vars(j).name));
          endif
        endfor
      end_unwind_protect
      if (! isempty (si.PostSimFcn) && isa (si.PostSimFcn, 'function_handle'))
        out = si.PostSimFcn (out);
      endif
      out_cells{k} = out;
    catch err
      if (strcmpi (stop_on_error, 'on'))
        rethrow (err);
      endif
      out_cells{k} = struct ('tout', [], 'yout', [], 'logsout', struct (), ...
                             'who', {{}}, 'ErrorMessage', err.message, ...
                             'SimulationMetadata', struct ('ModelInfo', struct ('ModelName', si.ModelName), ...
                                                           'ExecutionInfo', struct ('StopEvent', 'Error', 'ErrorDiagnostic', err.message)));
    end_try_catch
  endfor
  if (n == 1)
    outs = out_cells{1};
  else
    all_fields = {};
    for k = 1:n
      all_fields = union (all_fields, fieldnames (out_cells{k}));
    endfor
    for k = 1:n
      s = out_cells{k};
      for f = 1:numel (all_fields)
        if (! isfield (s, all_fields{f})), s.(all_fields{f}) = []; endif
      endfor
      s = orderfields (s, all_fields);
      if (k == 1)
        outs = repmat (s, size (sim_in));
      else
        outs(k) = s;
      endif
    endfor
  endif
endfunction

function loops_out = get_algebraic_loops (systems, sys_path)
  idx = require_entry (systems, sys_path);
  model = realize_entry (systems(idx));
  flat = ob_compile_model (model, true);
  [~, ~, ~, loops] = ob_execution_order (flat, true);
  n = numel (loops);
  loops_out = struct ('AlgebraicLoopId', {}, 'BlockHandles', {}, 'BlockPaths', {}, 'IsArtificial', {});
  for k = 1:n
    ids = loops{k};
    bpaths = cell (numel (ids), 1);
    bhandles = zeros (numel (ids), 1);
    for j = 1:numel (ids)
      bpaths{j} = [systems(idx).name '/' flat.blocks(ids(j)).name];
      bhandles(j) = get_block_handle (systems, bpaths{j});
    endfor
    loops_out(k) = struct ('AlgebraicLoopId', k, 'BlockHandles', bhandles, ...
                           'BlockPaths', {bpaths}, 'IsArtificial', false);
  endfor
endfunction

function xinit = get_initial_state (systems, sys_path)
  idx = require_entry (systems, sys_path);
  model = realize_entry (systems(idx));
  flat = ob_compile_model (model, true);
  sigs = struct ('values', {}, 'dimensions', {}, 'label', {}, 'blockName', {}, 'stateName', {});
  for k = 1:numel (flat.blocks)
    b = flat.blocks(k);
    if (any (strcmp (b.type, {'Integrator', 'Limited Integrator', 'Unit Delay', 'Discrete Integrator'})))
      v = b.value;
      if (isstruct (v))
        if (isfield (v, 'x0')), val = v.x0;
        elseif (isfield (v, 'initial')), val = v.initial;
        else val = 0; endif
      elseif (isnumeric (v) && ! isempty (v))
        val = v(1);
      else
        val = 0;
      endif
      lbl = 'CSTATE';
      if (any (strcmp (b.type, {'Unit Delay', 'Discrete Integrator'}))), lbl = 'DSTATE'; endif
      sigs(end+1) = struct ('values', double (val(:)'), 'dimensions', numel (val), ...
                            'label', lbl, 'blockName', [systems(idx).name '/' b.name], ...
                            'stateName', b.name);
    endif
  endfor
  xinit = struct ('time', 0, 'signals', sigs);
endfunction

function cs = get_model_checksum (systems, sys_path, is_sub = false)
  if (is_sub)
    [idx, levels] = resolve_diagram (systems, sys_path);
    target = ob_model_at (systems(idx).model, levels);
    model = realize_model (target);
  else
    idx = require_entry (systems, sys_path);
    model = realize_entry (systems(idx));
  endif
  % Structural checksum (matches Simulink.BlockDiagram.getChecksum):
  % captures block types, names, values, clocks, edges, and structural solver
  % config while ignoring tunable parameter values (e.g. Gain/Constant values).
  parts = checksum_parts (model, false);
  if (! is_sub)
    p = systems(idx).params;
    structural_params = {'Solver', 'SolverType', 'FixedStep', 'ZeroCrossControl'};
    for k = 1:numel (structural_params)
      fn = structural_params{k};
      if (isfield (p, fn))
        parts{end+1} = sprintf ('P:%s=%s', fn, as_text (p.(fn)));
      endif
    endfor
  endif
  cs = checksum_from_text (strjoin (parts, '\n'));
endfunction

function parts = checksum_parts (model, library)
  % Text of one diagram and the diagrams inside it, without the layout.
  % LIBRARY marks the inside of a library block built from primitives. Its
  % Gain and Constant values also encode settings, so they are all kept.
  tunable = {'Gain', 'Constant', 'Saturation', 'Dead Zone'};
  parts = {};
  for k = 1:numel (model.blocks)
    b = model.blocks(k);
    if (! library && any (strcmp (b.type, tunable)) && isnumeric (b.value))
      vtag = sprintf ('num:%s', mat2str (size (b.value)));
    elseif (strcmp (b.type, 'Subsystem'))
      vtag = ['{' strjoin(checksum_parts(b.value, library || is_masked (b)), '\n') '}'];
    else
      vtag = disp_compact (b.value);
    endif
    parts{end+1} = sprintf ('B:%d:%s:%s:%s', k, b.type, b.name, vtag);
  endfor
  if (! isempty (model.edges))
    parts{end+1} = sprintf ('E:%s', mat2str (model.edges));
  endif
  if (isfield (model, 'sample_times') && any (model.sample_times(:) != 0))
    parts{end+1} = sprintf ('T:%s', disp_compact (model.sample_times));
  endif
  if (isfield (model, 'execution'))
    parts{end+1} = sprintf ('X:%s', disp_compact (model.execution));
  endif
endfunction

function s = disp_compact (v)
  % 17 digits tell any two different doubles apart.
  if (isnumeric (v) || islogical (v) || (ischar (v) && rows (v) > 1))
    s = mat2str (v(:,:), 17);
    if (ndims (v) > 2), s = [mat2str(size (v)) s]; endif
  elseif (ischar (v))
    s = v;
  elseif (isstruct (v) && numel (v) != 1)
    items = arrayfun (@disp_compact, v, 'UniformOutput', false);
    s = [mat2str(size (v)) '[' strjoin(items(:)', ',') ']'];
  elseif (isstruct (v))
    f = sort (fieldnames (v));
    items = cell (1, numel (f));
    for k = 1:numel (f)
      items{k} = [f{k} '=' disp_compact(v.(f{k}))];
    endfor
    s = ['{' strjoin(items, ',') '}'];
  elseif (iscell (v))
    items = cellfun (@disp_compact, v, 'UniformOutput', false);
    s = ['[' strjoin(items(:)', ',') ']'];
  elseif (isa (v, 'function_handle'))
    s = func2str (v);
  else
    s = class (v);
  endif
endfunction

function cs = checksum_from_text (txt)
  hex = hash ('sha256', txt);
  cs = zeros (4, 1, 'uint32');
  for k = 1:4
    chunk = hex((k-1)*8 + 1 : k*8);
    cs(k) = uint32 (hex2dec (chunk));
  endfor
endfunction

function [config, times] = solver_grid (config)
  % Simulink uses integer ticks relative to zero, including when the
  % requested start is off-grid. Snap near-integers before ceil/floor
  % so round-off in e.g. 0.3/0.1 cannot drop a boundary hit.
  ticks = config(1:2) / config(3);
  if (any (abs (ticks) > flintmax ()))
    error ('ob_simulink:InvalidParameter', 'sim: FixedStep is too small to represent the solver grid');
  endif
  near = abs (ticks - round (ticks)) <= min (1/16, 8 * eps (ticks));
  ticks(near) = round (ticks(near));
  first = ceil (ticks(1));
  last = max (first, floor (ticks(2)));
  times = (first:last) * config(3);
  config(1:2) = times([1 end]);
endfunction

function [model, config, options] = executable_model (entry, name, watch = false)
  % The model that sim runs with the stored settings, for a run that starts
  % at CONFIG(1). WATCH adds the signals that sim uses to check Merge blocks.
  params = entry.params;
  [model, ~, solver_clock] = realize_model (entry.model, true, true, true, params);
  [config, options] = run_settings (params, model);
  if (ob_r2026b () && fixed_solver (options.solver)), config = solver_grid (config); endif
  model = external_inputs (model, params, config, name);
  if (! solver_clock), model = align_sample_times (model, config(1)); endif
  if (watch), model = watch_merges (model, [], name); endif
  [model, options] = prepare_solver (model, options, params.ZeroCrossControl);
endfunction

function info = build_accel_target (systems, sys_path, varargin)
  % Build the C accelerator for the model as it is now, saved or not, and
  % run one step of it. ob_accelerate raises an error if it cannot build.
  t0 = tic ();
  idx = require_entry (systems, sys_path);
  % With the checks that sim adds, so that sim can use the same program.
  [model, config, options] = executable_model (systems(idx), systems(idx).name, ob_r2026b ());
  options.accelerate = true;
  times = [config(1), config(1) + config(3)];
  [~, built] = ob_accelerate (model, times, options);
  info = struct ('ModelName', systems(idx).name, ...
                 'Checksum', get_model_checksum (systems, sys_path, false), ...
                 'Accelerated', true, ...
                 'BuildTime', toc (t0), ...
                 'Note', built.compiler_note);
endfunction
