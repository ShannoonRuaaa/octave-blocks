function [info, guards] = ob_codegen_conditional (model, file, config, options = struct (), build = [], compiled = [])
  if (isempty (build))
    build = struct ('standalone', true, 'count_steps', false);
  elseif (! isempty (build.external_shapes) || build.capacity_scale != 1)
    error ('ob_codegen:InvalidOption', 'ob_codegen: typed models do not support external shapes or delay history scaling');
  endif
  % Atomic bodies are typed recursive units, never flattened into double state.
  % compiled optionally carries the root model's ob_compile_model and
  % ob_execution_order results; guards is the event inventory (or []).
  guards = [];
  options = ob_solver_options (options);
  if (ob_has_continuous_control(model) && !options.zero_crossings)
    error ('ob_codegen:Unsupported', 'ob_codegen: continuous subsystem control requires zero_crossings');
  endif
  unit = ob_c_conditional_unit (model, {}, 'ob_', true, compiled);
  unit.count_steps = build.count_steps;
  unit.maxstep = options.maxstep;
  % The recursive count includes states hidden inside conditional children.
  % Without states or events the clock scheduler has no ODE steps to take.
  if (! strcmp (options.solver, 'rk4') && unit.continuous_count > 0)
    if (! isa (options.reltol, 'double') || ! isa (options.abstol, 'double') || ! isa (options.maxstep, 'double'))
      error ('ob_codegen:InvalidOption', 'ob_codegen: %s C export needs double reltol, abstol and maxstep', options.solver);
    endif
    unit.adaptive_options = options;
  endif
  unit.link_flags = ob_c_solver_libraries (options.solver, unit.continuous_count > 0);
  [unit, clocks] = ob_c_clock_inventory (unit);
  unit.clock_inventory = clocks;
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
  times = [];
  if (build.standalone), times = ob_time_grid (config(1), config(2), config(3)); endif
  lines = ob_emit_c_conditional (unit, times);
  text = [strjoin(lines, char(10)) char(10)];
  folder = fileparts(file); if (isempty(folder)), folder = pwd(); endif
  temporary = [tempname(folder) '.c']; fid = -1;
  unwind_protect
    fid = fopen(temporary,'wb');
    if (fid < 0), error('ob_codegen:WriteFailed', 'ob_codegen: cannot write output directory'); endif
    written = fwrite(fid,text,'char'); status = fclose(fid); fid = -1;
    if (written != numel(text) || status != 0), error('ob_codegen:WriteFailed', 'ob_codegen: source write failed'); endif
    [ok,message] = movefile(temporary,file,'f');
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
