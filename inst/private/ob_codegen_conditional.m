function info = ob_codegen_conditional (model, file, config, options = struct (), build = [])
  if (isempty (build))
    build = struct ('standalone', true, 'count_steps', false);
  elseif (! isempty (build.external_shapes) || build.capacity_scale != 1)
    error ('ob_codegen:InvalidOption', 'ob_codegen: typed models do not support external shapes or delay history scaling');
  endif
  % Atomic bodies are typed recursive units, never flattened into double state.
  options = ob_solver_options (options);
  if (ob_has_continuous_control(model) && !options.zero_crossings)
    error ('ob_codegen:Unsupported', 'ob_codegen: continuous subsystem control requires zero_crossings');
  endif
  unit = ob_c_conditional_unit (model);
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
  if (build.count_steps && ! isfield (unit, 'adaptive_options'))
    text = instrument_steps (text, unit.continuous_count > 0);
  endif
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

function source = instrument_steps (source, continuous)
  % Add the step counter for exports without an adaptive integrator.
  % Adaptive models count distinct accepted times directly. Every place that must be
  % instrumented is matched exactly; a source of any other shape is
  % rejected (unsupported) rather than miscounted.
  %
  % Steps: ob_run counts one step per RK4 segment that has continuous
  % states to integrate (none while every enabled body with states is
  % disabled and the root has none) and, with zero crossings, one per
  % accepted event flow (each '*m=candidate;' commit in
  % ob_integrate_events).
  %
  if (! isempty (strfind (source, 'integration_steps')) || ! isempty (strfind (source, 'ob_accel_')))
    error ('ob_codegen:Unsupported', 'ob_codegen: the typed export already declares accelerator fields');
  endif
  marker = '} ob_model;';
  if (numel (strfind (source, marker)) != 1)
    error ('ob_codegen:Unsupported', 'ob_codegen: the typed export has no unique root context');
  endif
  source = strrep (source, marker, ['  double integration_steps;' char(10) marker]);
  if (! continuous), return; endif
  % Activity of the shared continuous states (ob_shared_rhs guards).
  active = '1';
  body = regexp (source, 'static int ob_shared_rhs\(.*?\n  return OB_OK;\}', 'match', 'once');
  if (! isempty (body))
    guards = regexp (body, '\n  if\(([^\n]*?)\)memcpy\(dy\+', 'tokens');
    if (isempty (guards)), active = '0';
    else active = strjoin (cellfun (@(g) ['(' strrep(g{1}, 'm->', 'work.') ')'], guards, 'uniformoutput', false), '||');
    endif
  endif
  call = 'status=ob_integrate_shared(&work,start,end);';
  source = strrep (source, call, ['work.integration_steps+=(' active ')?1.0:0.0;' call]);
  call = 'status=ob_integrate(&work,start,end,work.state);';
  source = strrep (source, call, ['work.integration_steps+=1.0;' call]);
  source = strrep (source, '*m=candidate;', '*m=candidate;m->integration_steps+=1.0;');
  uses = numel (regexp (source, 'ob_integrate(_shared)?\(&work', 'match')) ...
         + numel (strfind (source, '*m=candidate;'));
  if (uses != numel (strfind (source, 'integration_steps+=')))
    error ('ob_codegen:Unsupported', 'ob_codegen: the typed export integrates in a way the step counter does not recognize');
  endif
endfunction
