function [info, guards] = ob_codegen_conditional (model, file, config, options = struct (), compiled = [], build = struct ('count_steps', false, 'standalone', true))
  % Atomic bodies are typed recursive units, never flattened into double state.
  % compiled optionally carries the root model's ob_compile_model and
  % ob_execution_order results; guards is the event inventory (or []).
  guards = [];
  options = ob_solver_options (options);
  % This exporter has no Transport Delay history to resize.
  if (isfield (build, 'capacity_scale') && build.capacity_scale != 1)
    error ('ob_codegen:InvalidOption', 'ob_codegen: capacity_scale requires a Transport Delay history in the flat exporter');
  endif
  if (ob_has_continuous_control(model) && !options.zero_crossings)
    error ('ob_codegen:Unsupported', 'ob_codegen: continuous subsystem control requires zero_crossings');
  endif
  unit = ob_c_conditional_unit (model, {}, 'ob_', true, compiled);
  % The recursive count includes states hidden inside conditional children.
  % Without states or events the clock scheduler has no ODE steps to take.
  if (any (strcmp (options.solver, {'ode23', 'ode45', 'ode15s'})) && unit.continuous_count > 0)
    if (! isa (options.reltol, 'double') || ! isa (options.abstol, 'double') || ! isa (options.maxstep, 'double'))
      error ('ob_codegen:InvalidOption', 'ob_codegen: %s C export needs double reltol, abstol and maxstep', options.solver);
    endif
    unit.adaptive_options = options;
  endif
  unit.link_flags = ob_c_solver_libraries (options.solver, unit.continuous_count > 0);
  [unit, clocks] = ob_c_clock_inventory (unit);
  unit.clock_inventory = clocks;
  unit.maxstep = options.maxstep;
  unit.count_steps = build.count_steps;
  unit.standalone = build.standalone;
  unit.ida_mesh = isfield (build,'ida_mesh') && build.ida_mesh;
  unit.command_mesh = isfield (build,'command_mesh') && build.command_mesh;
  if (unit.ida_mesh || unit.command_mesh)
    if (! unit.continuous_count || options.zero_crossings)
      error ('ob_codegen:Unsupported','ob_codegen: adaptive subsystem logging needs continuous states and sampled controls');
    endif
    validate_mesh (unit,unit.ida_mesh);
  endif
  if (options.zero_crossings && ob_has_continuous_control (model) && ! isempty (unit.flat.major_holds))
    % The interpreter refreshes such a hold at every stop of a continuous
    % control (Step times, input knots, guard crossings); the C event loop
    % reconciles there without a refresh.
    error ('ob_codegen:Unsupported', ['ob_codegen: an unprotected Rate Transition hold refreshed at major steps ' ...
           'is not exported with continuous subsystem controls; run the model interpreted']);
  endif
  if (options.zero_crossings)
    [unit, guards] = ob_c_event_inventory (unit);
    unit = event_flow_units (unit);
    unit.event_inventory = guards;
    unit.event_options = options;
  endif
  lines = ob_emit_c_conditional (unit, ob_time_grid(config(1),config(2),config(3)));
  text = [strjoin(lines, char(10)) char(10)];
  prefix = 'ob_';
  if (isfield (build, 'symbol_prefix')), prefix = build.symbol_prefix; endif
  text = ob_c_apply_prefix (text, prefix);
  folder = fileparts(file); if (isempty(folder)), folder = pwd(); endif
  temporary = [tempname(folder) '.c']; fid = -1;
  unwind_protect
    fid = fopen(temporary,'wb');
    if (fid < 0), error('ob_codegen:WriteFailed', 'ob_codegen: cannot write output directory'); endif
    written = fwrite(fid,text,'char'); status = fclose(fid); fid = -1;
    if (written != numel(text) || status != 0), error('ob_codegen:WriteFailed', 'ob_codegen: source write failed'); endif
    [ok,message] = ob_store_file(temporary,file);
    if (! ok), error('ob_codegen:WriteFailed', 'ob_codegen: %s',message); endif
  unwind_protect_cleanup
    if (fid >= 0), fclose(fid); endif
    if (exist(temporary,'file')), unlink(temporary); endif
  end_unwind_protect
  inputs = unit.flat.inputs;
  info = struct('source',file,'paths',{unit.paths},'shapes',{unit.shapes}, ...
    'offsets',unit.offsets,'value_count',unit.value_count,'state_count',unit.state_count, ...
    'continuous_state_count',unit.continuous_count, ...
    'clock_count',numel(clocks),'clocks',{clocks}, ...
    'signal_map',{unit.signal_map},'solver',options.solver, ...
    'input_shapes',{cellfun(@(s) s.shape,inputs,'uniformoutput',false)}, ...
    'input_offsets',unit.input_offsets,'input_value_count',unit.input_count, ...
    'sample_times',unit.flat.sample_times, ...
    'typed_conditional',any(strcmp(unit.types,'Conditional Subsystem')));
  info.zero_crossings = options.zero_crossings;
  info.link_flags = unit.link_flags;
  info.event_guard_count = 0;
  if (options.zero_crossings), info.event_guard_count = numel(unit.event_inventory); endif
  if (! strcmp (prefix, 'ob_')), info.symbol_prefix = prefix; endif
endfunction

function validate_mesh (unit,stiff)
  delayed = ismember (unit.types,{'Unit Delay','Discrete Integrator','Rate Transition'});
  if (stiff && any (unit.flat.sample_times(:,2)>0))
    error ('ob_codegen:Unsupported','ob_codegen: automatic offset-clock output retains interpreter timing');
  endif
  if (any (unit.flat.sample_times(delayed,1)<=0) || ! isempty (unit.flat.major_holds) ...
      || any (strcmp (unit.types,'Step')))
    error ('ob_codegen:Unsupported','ob_codegen: adaptive subsystem logging needs explicit clocks and smooth inputs');
  endif
  for id = find (strcmp (unit.types,'Conditional Subsystem'))
    validate_mesh (unit.children{id},stiff);
  endfor
endfunction

function unit = event_flow_units (unit)
  % Keep flow classification aligned with ob_needs_continuous_flow.
  controls = ! unit.root && strcmp(unit.options.control,'continuous');
  for id = 1:unit.n
    if (isempty(unit.children{id})), continue; endif
    unit.children{id} = event_flow_units (unit.children{id});
    controls |= unit.children{id}.continuous_controls;
  endfor
  unit.continuous_controls = controls;
  unit.needs_flow = unit.has_continuous || unit.clocked || controls;
endfunction
