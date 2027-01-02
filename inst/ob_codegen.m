function info = ob_codegen (model, file, config = [0 10 0.1], options = struct (), build = struct ())
  % Export a validated static real-double model as standalone C99.
  %
  %   info = ob_codegen (model, file, config, options)
  %
  % The whole root model, including nested subsystems, becomes one C99
  % source file with a callable model API; compile it with -DOB_STANDALONE
  % to add a CSV runner over the config output grid.  An existing file is
  % replaced only after validation and generation succeed.  Models outside
  % the C subset raise identified errors (ob_codegen:Unsupported, ...);
  % see doc/CODEGEN.md for the supported blocks, the C API and limits.
  %
  % Inputs:
  %   model    Octave Blocks model struct.
  %   file     Output path ending in .c; its folder must exist.
  %   config   [start stop step] output grid for the standalone runner
  %            (default [0 10 0.1]).
  %   options  Optional solver settings struct, as for ob_run. Choose
  %            rk4 (default), ode1, ode2, ode3, ode5, ode23, ode45 or ode15s.
  %            Enable fixed_step_codegen for ode1, ode2, ode3 and ode5.
  %            Continuous ode15s exports use SUNDIALS IDA for continuous states.
  %   build    Internal build options (see below).
  %
  % Outputs:
  %   info  Export metadata struct: source (the file), paths and shapes of
  %         the compiled blocks, offsets, value_count, state_count,
  %         continuous_state_count, signal_map, solver, link_flags, input_shapes,
  %         input_offsets, input_value_count, sample_times, clock_count,
  %         clocks, typed_conditional, zero_crossings, event_guard_count.
  %
  % Example:
  %   file = fullfile (tempdir (), 'oscillator.c');
  %   info = ob_codegen (ob_oscillator (), file, [0 10 0.1]);
  %   % then: gcc -std=c99 -O2 -DOB_STANDALONE oscillator.c -lm -o model
  %
  % build is internal (used by ob_accelerate); its optional fields are
  %   record_times  host step times used to size Transport Delay histories
  %                 (default: the config output grid)
  %   standalone    false omits the OB_STANDALONE CSV runner (default true)
  %   ida_mesh      use only continuous input table boundaries for flat
  %                 ode15s command output (default false)
  %   ode23_observer, ode45_observer  include the corresponding callback in flat
  %                 exports (defaults to the standalone setting)
  %   count_steps   true adds ob_model.integration_steps, the number of integration
  %                 steps taken, as ob_run reports it (default false)
  %   capacity_scale  power-of-two factor applied to every Transport Delay
  %                 history capacity (default 1; ob_accelerate doubles it
  %                 after OB_DELAY_OVERFLOW). Conditional and event
  %                 exports have no delay history and require 1.
  %   external_shapes struct array (id, shape) of flat Function blocks with
  %                 no C mapping, evaluated by the host through
  %                 ob_external_call (ob_accelerate's MEX gateway calls the
  %                 Octave function); the output shape is fixed and the
  %                 source does not compile without that host function
  %   event_inventory true adds info.event_inventory, the typed exporter's
  %                 event guard inventory (default false)
  %   symbol_prefix C identifier prefix replacing 'ob_' (and uppercase for
  %                 'OB_') so multiple generated models can link together
  %                 (default 'ob_'; must match ^[A-Za-z][A-Za-z0-9_]*_$)
  %   function_translations struct array (id, expression, inputs, note) of
  %                 external_shapes blocks that ob_accelerate translated to a
  %                 C expression of ob_in[0..inputs-1] (translate_functions;
  %                 flat exports only, default none); a block whose inputs
  %                 and output are all 1x1 in the export is computed by that
  %                 expression, with note as a C comment, and calls
  %                 ob_external_call only for an evaluation whose C value is
  %                 NaN or Inf (Octave then decides, e.g. a complex result
  %                 where C has a domain error); others keep the call.  The
  %                 expression may use the helpers ob_tr_pow, ob_tr_min,
  %                 ob_tr_max and ob_tr_hypot (NaN for any NaN operand),
  %                 which the export then defines.  When it is nonempty,
  %                 info.translated_functions lists the flat ids
  %                 translated.  The solver option translate_functions has no
  %                 effect on ob_codegen itself: a standalone export has no
  %                 host, so user Functions stay ob_codegen:Unsupported.
  %
  % Both exporters share the ode45 kernel for smooth integration segments.
  config = ob_validate_config (config);
  options = ob_solver_options (options);
  if (any (strcmp (options.solver, {'ode1','ode2','ode3','ode5'})) && ! isfield (options,'fixed_step_codegen'))
    error ('ob_codegen:Unsupported', 'ob_codegen: set fixed_step_codegen to true to export %s', options.solver);
  endif
  build = build_options (build, config);
  if ((build.command_mesh && ! any (strcmp (options.solver,{'ode23','ode45'}))) ...
      || (build.ida_mesh && ! strcmp (options.solver,'ode15s')))
    error ('ob_codegen:Unsupported', 'ob_codegen: automatic output mode does not match the requested solver');
  endif
  stiff = strcmp (options.solver, "ode15s");
  adaptive = stiff || any (strcmp (options.solver, {"ode45", "ode23"}));
  if (! ischar (file) || rows (file) != 1 || isempty (file) || any (file == 0))
    error ('ob_codegen:InvalidOutput', "ob_codegen: supply a C source file path");
  endif
  [folder, unused, extension] = fileparts (file);
  if (! strcmpi (extension, ".c")), error ('ob_codegen:InvalidOutput', "ob_codegen: output must have a .c extension"); endif
  if (isempty (folder)), folder = pwd (); endif
  if (! exist (folder, "dir")), error ('ob_codegen:InvalidOutput', "ob_codegen: output directory does not exist"); endif
  if (isstruct (model) && isscalar (model) && isfield (model, 'blocks') ...
      && isstruct (model.blocks) && isfield (model.blocks, 'type'))
    ob_require_runtime_support (model, options, 'ob_codegen');
    if (ob_has_stop (model))
      error ('ob_codegen:Unsupported', 'ob_codegen: generated C does not end a run early; remove the Stop Simulation blocks');
    endif
  endif
  if (options.zero_crossings || ob_has_continuous_control(model))
    reject_typed (model, options);
    [info, guards] = ob_codegen_conditional (model, file, config, options, [], build);
    if (build.event_inventory), info.event_inventory = guards; endif
    return;
  endif
  [flat, signal_map, paths] = ob_compile_model (model);
  requested_delay = ! build.command_mesh && isfield (flat, 'simulink_delay45');
  if (requested_delay)
    % Use the command controller but keep the caller's output schedule.
    % Its default MaxStep depends on the simulation span, not the dummy
    % CSV configuration supplied by the accelerator.
    bound = flat.simulink_delay45;
    if (! any (strcmp (options.solver,{'ode23','ode45'})) || ! isscalar (bound) ...
        || ! isnumeric (bound) || ! isreal (bound) || ! isfinite (bound) || bound <= 0 ...
        || ! any (strcmp ({flat.blocks.type},'Transport Delay')))
      error ('ob_codegen:Unsupported','ob_codegen: invalid adaptive delay settings');
    endif
    options.maxstep = min (options.maxstep, bound);
    build.command_mesh = true;
  endif
  if (isfield (flat, 'simulink_level45'))
    error ('ob_codegen:Unsupported', 'ob_codegen: adaptive Simulink stage history needs the interpreter');
  endif
  try
    [order, edges, stateful] = ob_execution_order (flat);
  catch err
    if (strcmp (err.identifier, 'ob_execution_order:AlgebraicLoop'))
      error ('ob_codegen:Unsupported', '%s', err.message);
    endif
    rethrow (err);
  end_try_catch
  types = {flat.blocks.type};
  if (any (ismember (types, {'Conditional Subsystem', 'Multiple Function'})))
    reject_typed (model, options);
    % Reuse this compile; nothing above has changed model or its results.
    compiled = struct ('flat', {flat}, 'signal_map', {signal_map}, 'paths', {paths}, ...
                       'order', {order}, 'edges', {edges}, 'stateful', {stateful});
    [info, guards] = ob_codegen_conditional (model, file, config, options, compiled, build);
    if (build.event_inventory), info.event_inventory = guards; endif
    return;
  endif
  if (adaptive && ! (isa (options.reltol, 'double') && isa (options.abstol, 'double') ...
                     && isa (options.maxstep, 'double')))
    % The C port reproduces ob_run's Dormand-Prince path, which ob_run takes
    % only for double settings (private/ob_runtime_integrate.m lean_ode45);
    % other classes run Octave's ode45 in their own arithmetic.
    error ('ob_codegen:InvalidOption', 'ob_codegen: %s C export needs double reltol, abstol and maxstep', options.solver);
  endif
  external = build_externals (build.external_shapes, flat, types);
  ode4 = isfield (flat, 'simulink_ode4') && flat.simulink_ode4;
  stateful |= strcmp (types, 'Rate Transition');
  % A Transport Delay keeps an input history instead of a numeric state;
  % it is stateful only for execution ordering.
  limited = find (strcmp (types, 'Limited Integrator'));
  delays = find (strcmp (types, 'Transport Delay'));
  stateful(delays) = false;
  parameters = cell (1, numel (flat.blocks));
  for id = [limited delays]
    parameters{id} = ob_block_parameters (flat.blocks(id));
  endfor
  resettable = limited(cellfun (@(p) ! strcmp (p.reset, 'none'), parameters(limited)));
  n = numel (flat.blocks);
  if (n == 0), error ('ob_codegen:EmptyModel', "ob_codegen: add at least one block before export"); endif
  sources_by_block = ob_c_adjacency (n, edges);
  [shapes, expressions] = ob_c_shapes (flat, order, edges, paths, sources_by_block, external);
  translated = split_translations (build.function_translations, external, shapes, sources_by_block);
  sizes = cellfun (@prod, shapes);
  offsets = cumsum ([0 sizes(1:end-1)]);
  state_offsets = zeros (1, n); state_size = 0;
  for id = find (stateful)
    state_offsets(id) = state_size; state_size += sizes(id);
  endfor
  if (! isfield (flat, 'sample_times')), flat.sample_times = zeros (n, 2); endif
  rates = flat.sample_times;
  explicit = find (rates(:, 1)' > 0);
  inherited = find ((strcmp (types, 'Unit Delay') | strcmp (types, 'Discrete Integrator')) & rates(:, 1)' == 0);
  continuous = find (strcmp (types, "Integrator") | strcmp (types, 'Limited Integrator'));
  steps = find (strcmp (types, "Step"));
  if (ode4), steps = []; endif
  inputs = {};
  if (isfield (flat, 'inputs')), inputs = flat.inputs; endif
  input_sizes = cellfun (@(signal) prod(signal.shape), inputs);
  input_offsets = cumsum ([0 input_sizes(1:end-1)]);
  if (isempty (inputs)), input_offsets = []; endif
  times = ob_time_grid (config(1), config(2), config(3));
  delay = struct ();
  if (! isempty (delays))
    % Adaptive integration records every accepted interior point as well (several per output
    % interval at tight tolerances), so its histories start four times larger;
    % ob_accelerate doubles them again after OB_DELAY_OVERFLOW.
    delay = delay_info (delays, parameters, shapes, sources_by_block, offsets, flat, ...
                        build.record_times, rates(explicit, 1), steps, inputs, ...
                        ! isempty (continuous), build.count_steps && ! adaptive, ...
                        build.capacity_scale * (1 + 3 * adaptive));
    delay.maxstep = Inf;
    delay.command_mesh = build.command_mesh;
    if (build.command_mesh)
      % Recheck the graph even if a caller supplied a policy flag.
      % Only the compatibility interface opts into a left-continuous
      % initial boundary. Native adaptive logging needs smooth history.
      command_history = isfield (flat,'simulink_delay45');
      if (command_history), flat = rmfield (flat,'simulink_delay45'); endif
      checked = ob_simulink_flow_policy (flat, config(1:2), options, 'DisableAll', ! command_history);
      if (! isfield (checked,'simulink_delay45') || ! isempty (external.ids))
        error ('ob_codegen:Unsupported','ob_codegen: unsupported delay input graph or initial history for adaptive logging');
      endif
    endif
    if (! adaptive && ! isempty (continuous)), delay.maxstep = double (options.maxstep); endif
  endif
  lines = {};
  method = 'RK4'; libraries = ob_c_solver_libraries (options.solver, ! isempty (continuous));
  if (stiff)
    method = 'ode15s (discrete clocks only)';
    if (! isempty (continuous))
      method = 'ode15s (SUNDIALS IDA, dense BDF)';
    endif
  elseif (strcmp (options.solver, 'ode23'))
    method = 'adaptive ode23 (Bogacki-Shampine 2(3))';
  elseif (! strcmp (options.solver, 'rk4'))
    method = ['fixed-step ' options.solver];
  elseif (adaptive)
    method = 'adaptive ode45 (Dormand-Prince 5(4))';
  endif
  add (['/* Generated by Octave Blocks. C99; real doubles, fixed sizes, ' method '. */'], ...
       ['/* Build a CSV runner with: cc -std=c99 -O2 -DOB_STANDALONE model.c ' strjoin([libraries {'-lm'}],' ') ' -o model */'], ...
       '/* Without OB_STANDALONE, include this file in a host translation unit. */');
  if (! isempty (delays))
    add ('/* Transport Delay histories live at the end of ob_model and are rolled back', ...
         '   in place: init and step keep only OB_DELAY_CORE_BYTES (the context', ...
         '   without its histories) and a few value arrays on the stack, never a', ...
         '   copy of ob_model.  The CSV runner keeps its context in static storage. */');
  endif
  add ('#include <math.h>', '#include <stddef.h>', '#include <string.h>', '#include <float.h>', ...
       '#ifdef OB_STANDALONE', '#include <stdio.h>', '#endif', ...
       sprintf ('enum { OB_BLOCK_COUNT = %d, OB_VALUE_COUNT = %d, OB_STATE_COUNT = %d };', n, sum(sizes), state_size), ...
       sprintf ('#define OB_STATE_STORAGE %d', max(1, state_size)), ...
       sprintf ('enum { OB_INPUT_PORT_COUNT = %d, OB_INPUT_VALUE_COUNT = %d };', numel(inputs), sum(input_sizes)), ...
       sprintf ('#define OB_INPUT_STORAGE %d', max(1, sum(input_sizes))), ...
       sprintf ('#define OB_INPUT_PORT_STORAGE %d', max(1, numel(inputs))), ...
       'enum { OB_OK = 0, OB_BAD_ARGUMENT = 1, OB_NONFINITE = 2, OB_INPUT_ERROR = 3 };');
  if (adaptive)
    % Both adaptive solvers report failure to reach a segment end.
    add ('enum { OB_STEP_FAILED = 7 };');
  endif
  if (! isempty (external.ids))
    lines = [lines external_declarations(external, flat, shapes, sources_by_block)];
  endif
  if (! isempty (translated.ids)), lines = [lines translation_helpers(translated.expressions)]; endif
  if (! isempty (delays)), lines = [lines ob_c_delay_lines('declarations', delay)]; endif
  if (! isempty (resettable)), add (sprintf ('#define OB_RESET_STORAGE %d', numel (resettable))); endif
  % The fixed-output accelerator shares the uninstrumented ode45
  % kernel with the precompiled engine. Only logging hosts need callbacks.
  requested = build.ode45_observer;
  if (strcmp (options.solver,'ode23')), requested = build.ode23_observer; endif
  observe = adaptive && ! isempty (continuous) && (stiff || requested || build.command_mesh);
  if (observe)
    observer = ob_c_step_observer (options.solver);
    add (observer.type);
  endif
  add ('typedef int (*ob_input_provider)(double time, int left, double *values, size_t count, void *user);', ...
       'typedef double (*ob_input_event)(double after, double before, void *user);', ...
       'typedef struct {', '  double state[OB_STATE_STORAGE];', ...
       '  double pending[OB_STATE_STORAGE];', '  unsigned char pending_valid[OB_BLOCK_COUNT];', ...
       '  double tick[OB_BLOCK_COUNT];', '  double start_time;', ...
       '  double value[OB_VALUE_COUNT];', '  double time;', '  int initialized;', ...
       '  ob_input_provider input_provider;', '  ob_input_event input_event;', '  void *input_user;');
  mesh_jumps = []; mesh_endings = [];
  if (observe)
    add (observer.fields);
    if (build.command_mesh)
      if (stiff || ! isempty (limited))
        error ('ob_codegen:InvalidOption','ob_codegen: unsupported command mesh model');
      endif
      add (sprintf ('  double proposed_step, scale[%d];',sum (sizes(continuous))));
      if (isfield (model,'ob_mesh_events') && ! isempty (model.ob_mesh_events.jumps))
        mesh_endings = model.ob_mesh_events.endings(:)';
        mesh_jumps = unique (model.ob_mesh_events.jumps(:)');
        add ('  double recovery, last_trial, mesh_horizon;', '  int has_recovery;');
      endif
    endif
  endif
  if (! isempty (resettable))
    % Previous sampled reset signal of each resettable Limited Integrator.
    add ('  double reset_memory[OB_RESET_STORAGE];', '  unsigned char reset_valid[OB_RESET_STORAGE];');
  endif
  if (build.count_steps), add ('  double integration_steps;'); endif
  % Delay histories come last: rollback saves everything before delay_t.
  if (! isempty (delays)), lines = [lines ob_c_delay_lines('fields', delay)]; endif
  ode_points = 0;
  if (adaptive && ! build.command_mesh && ! isempty (delays) && ! isempty (continuous))
    % Accepted adaptive points of one segment, recorded after it (scratch, zero
    % between calls, after the histories so rollback never copies it).
    ode_points = max (delay.capacity);
    add (sprintf ('  double ode_t[%d];', ode_points), ...
         sprintf ('  double ode_y[%d];', ode_points * sum (sizes(continuous))));
  endif
  add ('} ob_model;', ...
       ['const size_t ob_block_offset[OB_BLOCK_COUNT] = {' integer_list(offsets) '};'], ...
       ['const size_t ob_block_rows[OB_BLOCK_COUNT] = {' integer_list(cellfun(@(s) s(1), shapes)) '};'], ...
       ['const size_t ob_block_cols[OB_BLOCK_COUNT] = {' integer_list(cellfun(@(s) s(2), shapes)) '};']);
  add (['const double ob_sample_period[OB_BLOCK_COUNT] = {' number_list(rates(:, 1)') '};'], ...
       ['const double ob_sample_offset[OB_BLOCK_COUNT] = {' number_list(rates(:, 2)') '};']);
  metadata_offsets = input_offsets;
  metadata_rows = cellfun (@(signal) signal.shape(1), inputs);
  metadata_cols = cellfun (@(signal) signal.shape(2), inputs);
  if (isempty (inputs)), metadata_offsets = metadata_rows = metadata_cols = 0; endif
  add (['const size_t ob_input_offset[OB_INPUT_PORT_STORAGE] = {' integer_list(metadata_offsets) '};'], ...
       ['const size_t ob_input_rows[OB_INPUT_PORT_STORAGE] = {' integer_list(metadata_rows) '};'], ...
       ['const size_t ob_input_cols[OB_INPUT_PORT_STORAGE] = {' integer_list(metadata_cols) '};']);
  labels = cellfun (@(p) strtrim(sprintf('%d ', p)), paths, 'uniformoutput', false);
  path_literals = cellfun (@(p) ['"' strrep(p, ' ', '/') '"'], labels, 'uniformoutput', false);
  add (['const char *const ob_block_path[OB_BLOCK_COUNT] = {' strjoin(path_literals, ',') '};']);
  for id = 1:n
    if (strcmp (types{id}, 'Limited Integrator'))
      % The initial state is the clipped initial condition; limits broadcast
      % to the state shape, with infinite bounds as HUGE_VAL.
      params = parameters{id};
      add (sprintf ('static const double p%d[%d] = {%s};', id, numel(params.initial), number_list(params.initial(:)')), ...
           sprintf ('static const double lo%d[%d] = {%s};', id, numel(params.initial), limit_list(params.lower, params.initial)), ...
           sprintf ('static const double hi%d[%d] = {%s};', id, numel(params.initial), limit_list(params.upper, params.initial)));
    elseif (stateful(id) || any (strcmp (types{id}, {"Constant", "Gain"})))
      add (sprintf ('static const double p%d[%d] = {%s};', id, numel(flat.blocks(id).value), number_list(flat.blocks(id).value(:)')));
    endif
  endfor
  if (any (strcmp (types, "Gain") | strcmp (types, "Product")))
    add ('static void ob_multiply(double *out, const double *a, size_t ar, size_t ac,', ...
         '                        const double *b, size_t br, size_t bc) {', ...
         '  if (ar * ac == 1) {', ...
         '    for (size_t i = 0; i < br * bc; ++i) out[i] = a[0] * b[i];', ...
         '  } else if (br * bc == 1) {', ...
         '    for (size_t i = 0; i < ar * ac; ++i) out[i] = a[i] * b[0];', ...
         '  } else {', '    for (size_t c = 0; c < bc; ++c) {', ...
         '      for (size_t r = 0; r < ar; ++r) {', '        double value = 0.0;', ...
         '        for (size_t k = 0; k < ac; ++k) value += a[r + k*ar] * b[k + c*br];', ...
         '        out[r + c*ar] = value;', '      }', '    }', '  }', '}');
  endif
  % Delay intervals split at input knots even without continuous states.
  split_inputs = ! build.command_mesh && (! isempty (continuous) || ! isempty (delays));
  boundaries = 1:numel (inputs);
  if (stiff && build.ida_mesh && ! isempty (inputs))
    sampled = strcmp (types,'Rate Transition') & rates(:,1)' > 0;
    boundaries = ob_continuous_input_ports (flat, edges, sampled);
    split_inputs = split_inputs && ! isempty (boundaries);
  endif
  lines = [lines ob_c_input_lines(inputs, split_inputs, ode4, boundaries)];
  if (! isempty (delays)), lines = [lines ob_c_delay_lines('support', delay)]; endif
  add ('static int ob_eval(const ob_model *model, double time, const double *state, double *v, int side, const unsigned char *hit, double *sampled_state) {', ...
       '  const int left = side > 0;', ...
       '  (void)model; (void)time; (void)state; (void)left; (void)hit; (void)sampled_state;');
  if (! isempty (inputs))
    add ('  double input[OB_INPUT_STORAGE];', ...
         '  int input_status = ob_read_inputs(model, time, side, input);', ...
         '  if (input_status != OB_OK) return input_status;');
  endif
  for id = order
    sources = sources_by_block{id};
    o = offsets(id); count = sizes(id); block = flat.blocks(id);
    add (sprintf ('  /* Block %s: %s */', strrep(labels{id}, ' ', '/'), block.type));
    switch (block.type)
      case 'Constant'
        add (sprintf ('  memcpy(v + %d, p%d, %d * sizeof(double));', o, id, count));
      case 'External Input'
        add (sprintf ('  memcpy(v + %d, input + %d, %d * sizeof(double));', o, input_offsets(block.value), count));
      case 'Time'
        add (sprintf ('  v[%d] = time;', o));
      case 'Step'
        p = block.value;
        if (isfield (flat, 'step_endpoint') && flat.step_endpoint)
          add (sprintf ('  v[%d] = time < %s ? %s : %s;', o, c_number(p(1)), c_number(p(2)), c_number(p(3))));
        else
          add (sprintf ('  v[%d] = (time < %s || (left && time == %s)) ? %s : %s;', ...
                        o, c_number(p(1)), c_number(p(1)), c_number(p(2)), c_number(p(3))));
        endif
      case 'Rate Transition'
        add (sprintf ('  if (hit && hit[%d]) {', id-1), ...
             sprintf ('    memcpy(sampled_state + %d, v + %d, %d*sizeof(double));', state_offsets(id), offsets(sources(1)), count), ...
             sprintf ('    memcpy(v + %d, v + %d, %d*sizeof(double));', o, offsets(sources(1)), count), ...
             '  } else {', ...
             sprintf ('    memcpy(v + %d, state + %d, %d*sizeof(double));', o, state_offsets(id), count), '  }');
      case {'Unit Delay', 'Integrator', 'Discrete Integrator'}
        add (sprintf ('  memcpy(v + %d, state + %d, %d * sizeof(double));', o, state_offsets(id), count));
      case 'Limited Integrator'
        % Octave min (max (x, lower), upper), including its tie and signed-zero choices.
        add (sprintf ('  for (size_t i = 0; i < %d; ++i) {', count), ...
             sprintf ('    const double clipped = state[%d + i] >= lo%d[i] ? state[%d + i] : lo%d[i];', state_offsets(id), id, state_offsets(id), id), ...
             sprintf ('    v[%d + i] = clipped <= hi%d[i] ? clipped : hi%d[i];', o, id, id), '  }');
      case 'Transport Delay'
        add (sprintf ('  ob_delay_output(model, %d, time, left, v + %d);', find (delays == id) - 1, o));
      case {'Scope', 'Inport', 'Outport'}
        add (sprintf ('  memcpy(v + %d, v + %d, %d * sizeof(double));', o, offsets(sources(1)), count));
      case {'Saturation', 'Dead Zone'}
        lower = c_number (block.value(1)); upper = c_number (block.value(2));
        add (sprintf ('  for (size_t i = 0; i < %d; ++i) {', count), ...
             sprintf ('    const double signal = v[%d + i];', offsets(sources(1))));
        if (strcmp (block.type, 'Saturation'))
          add (sprintf ('    v[%d + i] = signal < %s ? %s : (signal > %s ? %s : signal);', ...
                        o, lower, lower, upper, upper));
        else
          add (sprintf ('    v[%d + i] = signal < %s ? signal - %s : (signal > %s ? signal - %s : 0.0);', ...
                        o, lower, lower, upper, upper));
        endif
        add ('  }');
      case 'Switch'
        control = input_expression (offsets(sources(2)), shapes{sources(2)}, shapes{id});
        add (sprintf ('  for (size_t i = 0; i < %d; ++i)', count), ...
             sprintf ('    v[%d + i] = %s >= %s ? v[%d + i] : v[%d + i];', ...
                      o, control, c_number(block.value), offsets(sources(1)), offsets(sources(3))));
      case {'Gain', 'Product'}
        if (strcmp (block.type, 'Gain'))
          a = sprintf ('p%d', id); ashape = size (block.value); bsource = sources(1);
        else
          a = sprintf ('v + %d', offsets(sources(1))); ashape = shapes{sources(1)}; bsource = sources(2);
        endif
        bshape = shapes{bsource};
        add (sprintf ('  ob_multiply(v + %d, %s, %d, %d, v + %d, %d, %d);', ...
                      o, a, ashape(1), ashape(2), offsets(bsource), bshape(1), bshape(2)));
      case {'Sum', 'Function'}
        host = find (external.ids == id, 1);
        slot = find (translated.ids == id, 1);
        if (! isempty (slot))
          % A user Function translated to C by ob_accelerate (scalar inputs
          % and output; see split_translations).  A NaN or Inf value, which
          % includes every C domain error where Octave's value would be
          % complex, is left to the Octave function through the host call
          % below, so such an evaluation behaves exactly as without the
          % translation.
          add ('  {', ['    /* ' translated.notes{slot} ' */'], ...
               sprintf ('    const double ob_in[%d] = {%s};', numel (sources), ...
                        strjoin (arrayfun (@(s) sprintf ('v[%d]', offsets(s)), sources, 'uniformoutput', false), ', ')));
          if (isempty (strfind (translated.expressions{slot}, 'ob_in['))), add ('    (void)ob_in;'); endif
          add (sprintf ('    const double ob_r = %s;', translated.expressions{slot}), ...
               '    if (isfinite(ob_r)) {', sprintf ('      v[%d] = ob_r;', o), ...
               '    } else {', ...
               sprintf ('      const double *arguments[%d] = {%s};', numel (sources), ...
                        strjoin (arrayfun (@(s) sprintf ('v + %d', offsets(s)), sources, 'uniformoutput', false), ', ')), ...
               sprintf ('      const int external_status = ob_external_call(%d, arguments, v + %d);', host - 1, o), ...
               '      if (external_status != OB_OK) return external_status;', '    }', '  }');
          continue;
        endif
        if (! isempty (host))
          % No C mapping: the host evaluates the Octave function (accelerated
          % builds only); it checks the result's class and shape.
          add ('  {', sprintf ('    const double *arguments[%d] = {%s};', numel (sources), ...
                              strjoin (arrayfun (@(s) sprintf ('v + %d', offsets(s)), sources, 'uniformoutput', false), ', ')), ...
               sprintf ('    const int external_status = ob_external_call(%d, arguments, v + %d);', host - 1, o), ...
               '    if (external_status != OB_OK) return external_status;', '  }');
          continue;
        endif
        if (strcmp (block.type, 'Sum')), expression = '(INPUT_A + INPUT_B)';
        else expression = expressions{id}; endif
        if (isempty (expression))
          lines = [lines ob_c_array_function(block.name, shapes{sources(1)}, offsets(sources(1)), o)];
          continue;
        endif
        add (sprintf ('  for (size_t i = 0; i < %d; ++i) {', count));
        a = input_expression (offsets(sources(1)), shapes{sources(1)}, shapes{id});
        expression = strrep (expression, 'INPUT_A', a);
        if (numel (sources) > 1)
          b = input_expression (offsets(sources(2)), shapes{sources(2)}, shapes{id});
          expression = strrep (expression, 'INPUT_B', b);
        endif
        add (sprintf ('    v[%d + i] = %s;', o, expression), '  }');
    endswitch
  endfor
  add ('  for (size_t i = 0; i < OB_VALUE_COUNT; ++i) if (!isfinite(v[i])) return OB_NONFINITE;', ...
       '  return OB_OK;', '}');
  lines = [lines ob_c_schedule_lines(flat, edges, offsets, state_offsets, sizes, sources_by_block, ...
                                     reset_lines(resettable, parameters, sources_by_block, offsets, state_offsets, sizes, labels, ! adaptive), ...
                                     delay_record_lines(delays))];
  % Large flat rollback copies and output buffers can each exceed the
  % host's entire main-thread stack. Allocate per call to keep reentrancy.
  large = isempty (delays) && sum (sizes) + 2*state_size + 2*n > 32768;
  if (large)
    add ('#include <stdlib.h>', 'enum { OB_NO_MEMORY = 8 };');
    alloc = {'  ob_model *work = malloc(sizeof(*work));', '  if (!work) return OB_NO_MEMORY;'};
    commit = {'  if (status == OB_OK) *model = *work;', '  free(work);', '  return status;', '}'};
    buffer = {'  double *values = malloc(sizeof(model->value));', '  if (!values) return OB_NO_MEMORY;'};
    release = {'  free(values);'};
  else
    buffer = {'  double values[OB_VALUE_COUNT];'}; release = {};
  endif
  add ('int ob_model_outputs(ob_model *model) {', ...
       '  if (!model || !model->initialized || !isfinite(model->time)) return OB_BAD_ARGUMENT;', ...
       buffer{:}, '  int status = ob_eval(model, model->time, model->state, values, 0, NULL, NULL);', ...
       '  if (status == OB_OK) memcpy(model->value, values, sizeof(model->value));', ...
       release{:}, '  return status;', '}');
  provider_head = {'int ob_model_set_input_provider(ob_model *model, ob_input_provider provider, ob_input_event event, void *user) {', ...
                   '  if (!model || !model->initialized || (!provider && (event || user))) return OB_BAD_ARGUMENT;', ...
                   '  if (OB_INPUT_PORT_COUNT == 0 && provider) return OB_BAD_ARGUMENT;'};
  init_head = {'int ob_model_init_inputs(ob_model *model, double start_time, ob_input_provider provider, ob_input_event event, void *user) {', ...
               '  if (!model || !isfinite(start_time) || (!provider && (event || user))) return OB_BAD_ARGUMENT;', ...
               '  if (OB_INPUT_PORT_COUNT == 0 && provider) return OB_BAD_ARGUMENT;'};
  if (large)
    add (provider_head{:}, alloc{:}, '  *work = *model;', ...
         '  work->input_provider = provider; work->input_event = event; work->input_user = user;', ...
         '  int status = ob_model_outputs(work);', commit{:}, ...
         'static int ob_init_work(ob_model *work, double start_time, ob_input_provider provider, ob_input_event event, void *user) {', ...
         '  memset(work, 0, sizeof(*work));');
  elseif (isempty (delays))
    add (provider_head{:}, '  ob_model work = *model;', ...
         '  work.input_provider = provider; work.input_event = event; work.input_user = user;', ...
         '  int status = ob_model_outputs(&work);', ...
         '  if (status == OB_OK) *model = work;', '  return status;', '}', ...
         init_head{:}, '  ob_model work;', '  memset(&work, 0, sizeof(work));');
  else
    % Providers change only the core; initialization resets the histories
    % in place (ob_c_delay_lines rollback helpers) instead of building a
    % second context on the stack.
    add (provider_head{:}, '  unsigned char saved[OB_DELAY_CORE_BYTES];', ...
         '  memcpy(saved, model, sizeof(saved));', ...
         '  model->input_provider = provider; model->input_event = event; model->input_user = user;', ...
         '  int status = ob_model_outputs(model);', ...
         '  if (status != OB_OK) memcpy(model, saved, sizeof(saved));', '  return status;', '}', ...
         'static int ob_delay_init(ob_model *work, double start_time, ob_input_provider provider, ob_input_event event, void *user) {', ...
         '  memset(work, 0, OB_DELAY_CORE_BYTES);');
  endif
  mark = numel (lines);
  add ('  work.input_provider = provider; work.input_event = event; work.input_user = user;', ...
       '  work.time = start_time; work.start_time = start_time; work.initialized = 1;');
  for id = explicit
    add (sprintf ('  if (!isfinite(start_time + ob_sample_period[%d]) || start_time + ob_sample_period[%d] <= start_time) return OB_BAD_ARGUMENT;', id-1, id-1), ...
         sprintf ('  const double first%d = ob_tick_time(&work, %d);', id, id-1), ...
         sprintf ('  if (!isfinite(first%d) || first%d < start_time || (ob_sample_offset[%d] > 0.0 && first%d <= start_time)) return OB_BAD_ARGUMENT;', id, id, id-1, id));
  endfor
  for id = find (stateful)
    add (sprintf ('  memcpy(work.state + %d, p%d, %d * sizeof(double));', state_offsets(id), id, sizes(id)));
  endfor
  if (large)
    lines(mark+1:end) = in_place (lines(mark+1:end));
    add ('  return ob_process_hits(work, start_time, 1, 0);', '}', init_head{:}, alloc{:}, ...
         '  int status = ob_init_work(work, start_time, provider, event, user);', commit{:});
  elseif (isempty (delays))
    add ('  int status = ob_process_hits(&work, start_time, 1, 0);', '  if (status == OB_OK) *model = work;', ...
         '  return status;', '}');
  else
    lines(mark+1:end) = in_place (lines(mark+1:end));
    add ('  return ob_process_hits(work, start_time, 1, 0);', '}', init_head{:}, ...
         '  ob_delay_undo undo;', '  ob_delay_begin_init(model, &undo);', ...
         '  const int status = ob_delay_init(model, start_time, provider, event, user);', ...
         '  ob_delay_finish_init(model, &undo, status);', '  return status;', '}');
  endif
  add ('int ob_model_init(ob_model *model, double start_time) {', ...
       '  return ob_model_init_inputs(model, start_time, NULL, NULL, NULL);', '}');
  if (observe)
    add (observer.setter{:});
  endif
  if (adaptive && ! isempty (continuous))
    ode = adaptive_info (continuous, types, parameters, sources_by_block, offsets, ...
                         state_offsets, sizes, options, ! isempty (delays), build.count_steps, ode_points);
    ode.observe_step = observe;
    ode.command_mesh = build.command_mesh;
    if (build.command_mesh)
      if (ode.delays)
        if (! command_history), ode.maxstep = min ([ode.maxstep delay.delay(:)']); endif
        inputs_to_delay = [sources_by_block{delays}];
        if (all (strcmp (types(inputs_to_delay), 'Integrator')))
          ode.delay_offsets = state_offsets(inputs_to_delay);
          ode.delay_widths = delay.input_width;
        endif
      endif
      ode.command_jumps = ! isempty (mesh_jumps);
      if (ode.command_jumps)
        is_ending = double (ismember (mesh_jumps, mesh_endings));
        add (sprintf ('enum { OB_MESH_JUMP_COUNT = %d };', numel (mesh_jumps)), ...
             ['static const double ob_mesh_jumps[OB_MESH_JUMP_COUNT] = {' number_list(mesh_jumps) '};'], ...
             ['static const unsigned char ob_mesh_is_ending[OB_MESH_JUMP_COUNT] = {' integer_list(is_ending) '};']);
      endif
    endif
    if (stiff), lines = [lines ob_c_ida_lines(ode)];
    else lines = [lines ob_c_ode45_lines(ode)]; endif
  elseif (! isempty (continuous) && isempty (limited) && isempty (delays))
    add ('static int ob_rhs(const ob_model *model, double time, const double *state, double *dy, int left) {', ...
         '  double v[OB_VALUE_COUNT];', '  int status = ob_eval(model, time, state, v, left ? 1 : -1, NULL, NULL);', ...
         '  if (status != OB_OK) return status;', '  memset(dy, 0, OB_STATE_STORAGE * sizeof(double));');
    for id = continuous
      source = sources_by_block{id};
      add (sprintf ('  memcpy(dy + %d, v + %d, %d * sizeof(double));', state_offsets(id), offsets(source), sizes(id)));
    endfor
    add ('  return OB_OK;', '}', ...
         'static int ob_integrate(const ob_model *model, double start, double end, double *state) {');
    if (strcmp (options.solver, 'rk4'))
      add ('  double k1[OB_STATE_STORAGE], k2[OB_STATE_STORAGE], k3[OB_STATE_STORAGE], k4[OB_STATE_STORAGE];', ...
           '  double stage[OB_STATE_STORAGE];', '  const double h = end - start;', ...
           '  int status = ob_rhs(model, start, state, k1, 0); if (status != OB_OK) return status;', ...
           '  for (size_t i = 0; i < OB_STATE_COUNT; ++i) stage[i] = state[i] + h/2.0*k1[i];', ...
           '  status = ob_rhs(model, start + h/2.0, stage, k2, 0); if (status != OB_OK) return status;', ...
           '  for (size_t i = 0; i < OB_STATE_COUNT; ++i) stage[i] = state[i] + h/2.0*k2[i];', ...
           '  status = ob_rhs(model, start + h/2.0, stage, k3, 0); if (status != OB_OK) return status;', ...
           '  for (size_t i = 0; i < OB_STATE_COUNT; ++i) stage[i] = state[i] + h*k3[i];', ...
           '  status = ob_rhs(model, end, stage, k4, 1); if (status != OB_OK) return status;', ...
           '  for (size_t i = 0; i < OB_STATE_COUNT; ++i) state[i] += h/6.0*(k1[i] + 2.0*k2[i] + 2.0*k3[i] + k4[i]);');
    else
      lines = [lines ob_c_fixed_step(options.solver, 'flat')];
    endif
    add ('  return OB_OK;', '}');
  elseif (! isempty (continuous))
    period = [];
    if (ode4 && ! isempty (limited) && isfield (flat, 'ode4_period')), period = flat.ode4_period; endif
    lines = [lines limited_integrate_lines(continuous, limited, parameters, sources_by_block, offsets, state_offsets, sizes, types, ode4, period, options.solver)];
  endif
  if (! isempty (delays)), lines = [lines ob_c_delay_lines('interval', delay)]; endif
  step_head = {'int ob_model_step(ob_model *model, double next_time) {', ...
               '  if (!model || !model->initialized || !isfinite(next_time) || next_time <= model->time)', ...
               '    return OB_BAD_ARGUMENT;', ...
               '  const double dt = next_time - model->time;', ...
               '  if (!isfinite(dt)) return OB_BAD_ARGUMENT;'};
  if (isempty (delays) && ! large), add (step_head{:}, '  ob_model work = *model;'); endif
  mark = numel (lines);
  add ('  int status = ob_model_outputs(&work);', '  if (status != OB_OK) return status;');
  for id = inherited
    source = sources_by_block{id};
    if (strcmp (types{id}, 'Unit Delay'))
      add (sprintf ('  memcpy(work.pending + %d, work.value + %d, %d*sizeof(double));', state_offsets(id), offsets(source), sizes(id)));
    else
      add (sprintf ('  for (size_t i = 0; i < %d; ++i)', sizes(id)), ...
           sprintf ('    work.pending[%d+i] = work.state[%d+i] + dt*work.value[%d+i];', state_offsets(id), state_offsets(id), offsets(source)));
    endif
    add (sprintf ('  work.pending_valid[%d] = 1;', id-1));
    add (sprintf ('  for (size_t i = 0; i < %d; ++i) if (!isfinite(work.pending[%d+i])) return OB_NONFINITE;', sizes(id), state_offsets(id)));
  endfor
  % The major-step bound of an unprotected transfer counts from the last
  % processed boundary, so Step and input-knot splits do not re-base it.
  major_lines = ob_c_major_step (flat, options, 'ob_time_close', 'major_start');
  major_update = {};
  add ('  double start = work.time;');
  if (! isempty (major_lines))
    add ('  double major_start = start;');
    major_update = {'      major_start = end;'};
  endif
  delay_update = strrep (major_update, '      ', '    ');
  add ('  while (start < next_time) {', '    double end = next_time;');
  for id = explicit
    add (sprintf ('    const double tick%d = ob_tick_time(&work, %d);', id, id-1), ...
         sprintf ('    if (!isfinite(tick%d) || tick%d <= start) return OB_BAD_ARGUMENT;', id, id), ...
         sprintf ('    if (tick%d < end && !ob_time_close(tick%d, next_time, work.start_time)) end = tick%d;', id, id, id));
  endfor
  lines = [lines major_lines];
  if (! isempty (delays))
    % ob_runtime_integrate fixes all boundaries of a scheduled interval at its
    % start, from the delay histories recorded so far; ob_delay_interval
    % integrates and records the whole interval before the accepted hit.
    add ('    if (!isfinite(end) || end <= start) return OB_BAD_ARGUMENT;', ...
         '    status = ob_delay_interval(&work, start, end);', ...
         '    if (status != OB_OK) return status;', ...
         '    const int output = end == next_time;', ...
         '    status = ob_process_hits(&work, end, output, output);', ...
         '    if (status != OB_OK) return status;', delay_update{:}, ...
         '    start = end;', '  }');
  else
    add ('    const double scheduled_end = end;');
    if (! isempty (continuous))
      for id = steps
        event = c_number (flat.blocks(id).value(1));
        add (sprintf ('    if (%s > start && %s < end) end = %s;', event, event, event));
      endfor
      if (split_inputs && ! isempty (inputs))
        add ('    status = ob_next_input_boundary(&work, start, &end);', ...
             '    if (status != OB_OK) return status;');
      endif
      if (! adaptive && isfinite (options.maxstep))
        lines = [lines ob_c_rk4_bound(options.maxstep)];
      endif
      if (adaptive)
        add ('    {', '      size_t points;', '      double accepted;', ...
             '      status = ob_adaptive_step(&work, start, end, work.state, NULL, NULL, 0, &points, &accepted);', ...
             '      if (status != OB_OK) return status;');
        if (build.count_steps), add ('      work.integration_steps += accepted;'); endif
        add ('    }');
      else
        if (isempty (limited))
          add ('    status = ob_integrate(&work, start, end, work.state);');
        else
          add ('    status = ob_integrate(&work, start, end, work.state, NULL);');
        endif
        add ('    if (status != OB_OK) return status;');
        if (build.count_steps), add ('    work.integration_steps += 1.0;'); endif
      endif
    endif
    add ('    if (!isfinite(end) || end <= start) return OB_BAD_ARGUMENT;', ...
         '    const int output = end == next_time;', ...
         '    if (end == scheduled_end) {', ...
         '      status = ob_process_hits(&work, end, output, output);', ...
         '      if (status != OB_OK) return status;', major_update{:}, '    } else { work.time = end; }', ...
         '    start = end;', '  }');
  endif
  runner_model = '  static ob_model model;';
  if (large)
    body = in_place (lines(mark+1:end));
    lines(mark+1:end) = [];
    add ('static int ob_step_work(ob_model *work, double next_time, double dt) {', '  (void)dt;', ...
         body{:}, '  return OB_OK;', '}', step_head{:}, alloc{:}, '  *work = *model;', ...
         '  int status = ob_step_work(work, next_time, dt);', commit{:});
  elseif (isempty (delays))
    add ('  *model = work;', '  return OB_OK;', '}');
  else
    % The step body works on the caller's context in place; ob_delay_finish
    % commits it or restores the state saved by ob_delay_begin.
    body = in_place (lines(mark+1:end));
    lines(mark+1:end) = [];
    add ('static int ob_delay_step(ob_model *work, double next_time, double dt) {', '  (void)dt;', ...
         body{:}, '  return OB_OK;', '}', step_head{:}, ...
         '  ob_delay_undo undo;', '  ob_delay_begin(model, &undo);', ...
         '  const int status = ob_delay_step(model, next_time, dt);', ...
         '  ob_delay_finish(model, &undo, status);', '  return status;', '}');
  endif
  if (build.standalone)
    lines = [lines ob_c_csv_runner(number_list(times), runner_model, true)];
  endif
  text = [strjoin(lines, char(10)) char(10)];
  text = ob_c_apply_prefix (text, build.symbol_prefix);
  temporary = [tempname(folder) '.c']; fid = -1;
  unwind_protect
    fid = fopen (temporary, 'wb');
    if (fid < 0), error ('ob_codegen:WriteFailed', 'ob_codegen: cannot write the output directory'); endif
    written = fwrite (fid, text, 'char'); status = fclose (fid); fid = -1;
    if (written != numel (text) || status != 0), error ('ob_codegen:WriteFailed', 'ob_codegen: source write failed'); endif
    [ok, message] = ob_store_file (temporary, file);
    if (! ok), error ('ob_codegen:WriteFailed', 'ob_codegen: %s', message); endif
  unwind_protect_cleanup
    if (fid >= 0), fclose (fid); endif
    if (exist (temporary, 'file')), unlink (temporary); endif
  end_unwind_protect
  % Match the typed exporter: clocks describe blocks, including equal rates.
  clock_unit = struct ('flat',flat,'n',n,'paths',{paths},'children',{cell(1,n)});
  [unused_clock_unit, clocks] = ob_c_clock_inventory (clock_unit);
  info = struct ('source', file, 'paths', {paths}, 'shapes', {shapes}, ...
                 'offsets', offsets, 'value_count', sum(sizes), 'state_count', state_size, ...
                   'signal_map', {signal_map}, 'solver', options.solver, 'link_flags', {libraries}, ...
                 'input_shapes', {cellfun(@(signal) signal.shape, inputs, 'uniformoutput', false)}, ...
                 'input_offsets', input_offsets, 'input_value_count', sum(input_sizes), ...
                 'sample_times', rates, ...
                 'continuous_state_count', sum(sizes(continuous)), ...
                 'clock_count', numel(clocks), 'clocks', {clocks}, ...
                 'typed_conditional', false, 'zero_crossings', false, 'event_guard_count', 0);
  if (! isempty (build.function_translations)), info.translated_functions = translated.ids; endif
  if (! strcmp (build.symbol_prefix, 'ob_')), info.symbol_prefix = build.symbol_prefix; endif
  if (build.command_mesh && adaptive && ! isempty (continuous))
    info.mesh_jump_count = numel (mesh_jumps);
  endif

  function add (varargin)
    lines = [lines varargin];
  endfunction
endfunction

function text = c_number (value)
  text = ob_c_number_list (value);
endfunction

function text = number_list (values)
  text = ob_c_number_list (values);
endfunction

function text = integer_list (values)
  text = sprintf ('%d,', values); text(end) = [];
endfunction

function text = input_expression (offset, shape, output_shape)
  if (isequal (shape, output_shape))
    text = sprintf ('v[%d + i]', offset);
  elseif (prod (shape) == 1)
    text = sprintf ('v[%d]', offset);
  else
    row = '0'; column = '0';
    if (shape(1) != 1), row = sprintf ('(i %% %d)', output_shape(1)); endif
    if (shape(2) != 1), column = sprintf ('(i / %d)', output_shape(1)); endif
    text = sprintf ('v[%d + %s + %s * %d]', offset, row, column, shape(1));
  endif
endfunction

function build = build_options (build, config)
  if (! isstruct (build) || ! isscalar (build))
    error ('ob_codegen:InvalidOption', 'ob_codegen: build options must be a scalar struct');
  endif
  defaults = struct ('record_times', [], 'standalone', true, 'ode45_observer', [], 'ode23_observer', [], ...
                     'count_steps', false, 'capacity_scale', 1, ...
                     'external_shapes', [], 'event_inventory', false, 'function_translations', [], ...
                     'command_mesh', false, 'ida_mesh', false, 'symbol_prefix', 'ob_');
  for name = fieldnames (build)'
    if (! isfield (defaults, name{1}))
      error ('ob_codegen:InvalidOption', 'ob_codegen: unknown build option ''%s''', name{1});
    endif
    defaults.(name{1}) = build.(name{1});
  endfor
  build = defaults;
  if (isempty (build.record_times))
    build.record_times = ob_time_grid (config(1), config(2), config(3));
  endif
  if (! isnumeric (build.record_times) || ! isreal (build.record_times) ...
      || any (! isfinite (build.record_times(:))))
    error ('ob_codegen:InvalidOption', 'ob_codegen: record_times must be finite real times');
  endif
  build.standalone = logical (build.standalone);
  if (isempty (build.ode45_observer))
    build.ode45_observer = build.standalone;
  elseif (! islogical (build.ode45_observer) || ! isscalar (build.ode45_observer))
    error ('ob_codegen:InvalidOption', 'ob_codegen: ode45_observer must be a logical scalar');
  endif
  if (isempty (build.ode23_observer))
    build.ode23_observer = build.ode45_observer;
  elseif (! islogical (build.ode23_observer) || ! isscalar (build.ode23_observer))
    error ('ob_codegen:InvalidOption', 'ob_codegen: ode23_observer must be a logical scalar');
  endif
  build.count_steps = logical (build.count_steps);
  scale = build.capacity_scale;
  if (! isnumeric (scale) || ! isscalar (scale) || ! isreal (scale) || ! (scale >= 1) ...
      || ! isfinite (scale) || 2^round (log2 (scale)) != scale)
    error ('ob_codegen:InvalidOption', 'ob_codegen: capacity_scale must be a power of two, at least 1');
  endif
  build.capacity_scale = double (scale);
endfunction

function lines = in_place (lines)
  % Turn lines written against a local 'ob_model work' into lines against
  % an 'ob_model *work' parameter (delay exports roll back in place).
  lines = strrep (strrep (lines, '&work', 'work'), 'work.', 'work->');
endfunction

function reject_typed (model, options)
  % The typed conditional/event exporter does not implement Transport Delay
  % or Limited Integrator; report that before it sees an unknown block.
  if (isstruct (model) && isscalar (model) && isfield (model, 'blocks') ...
      && isstruct (model.blocks) && isfield (model.blocks, 'type'))
    ob_require_runtime_support (model, options, 'ob_codegen_conditional');
  endif
endfunction

function external = build_externals (shapes, flat, types)
  % Function blocks without a C mapping that the caller (ob_accelerate)
  % implements through ob_external_call: a map from flat block id to the
  % output shape learned from an initialized interpreted run.  Standalone
  % exports pass none and keep rejecting such blocks in ob_c_shapes.
  external = struct ('ids', zeros (1, 0), 'shapes', {{}});
  if (isempty (shapes)), return; endif
  if (! isstruct (shapes) || ! all (isfield (shapes, {'id', 'shape'})))
    error ('ob_codegen:InvalidOption', 'ob_codegen: external_shapes must be a struct array with id and shape');
  endif
  for item = reshape (shapes, 1, [])
    if (! isscalar (item.id) || item.id < 1 || item.id > numel (types) || item.id != fix (item.id) ...
        || ! strcmp (types{item.id}, 'Function'))
      error ('ob_codegen:InvalidOption', 'ob_codegen: external_shapes entries must name Function blocks');
    endif
    external.ids(end+1) = item.id;
    external.shapes{end+1} = double (item.shape);
  endfor
endfunction

function translated = split_translations (translations, external, shapes, sources)
  % Blocks of build.function_translations whose inputs and output are all
  % 1x1 in this export are computed in C (translated); any other block
  % keeps calling the host, silently.  Translated blocks stay in the
  % ob_external_call list (external, whose order is the host's call
  % order): the host evaluates them when their C value is not finite.
  translated = struct ('ids', zeros (1, 0), 'expressions', {{}}, 'notes', {{}});
  if (isempty (translations)), return; endif
  if (! isstruct (translations) || ! all (isfield (translations, {'id', 'expression', 'inputs', 'note'})))
    error ('ob_codegen:InvalidOption', 'ob_codegen: function_translations must be a struct array with id, expression, inputs and note');
  endif
  for item = reshape (translations, 1, [])
    host = [];
    if (isnumeric (item.id) && isscalar (item.id)), host = find (external.ids == item.id, 1); endif
    if (isempty (host) || any (translated.ids == item.id) ...
        || ! isnumeric (item.inputs) || ! isscalar (item.inputs) || item.inputs < 1 ...
        || item.inputs != numel (sources{item.id}) ...
        || ! ischar (item.expression) || rows (item.expression) != 1 || isempty (item.expression) ...
        || any (item.expression < 32) ...
        || ! ischar (item.note) || rows (item.note) != 1 || any (item.note < 32) ...
        || ! isempty (strfind (item.note, '*/')))
      error ('ob_codegen:InvalidOption', ['ob_codegen: function_translations entries must name ' ...
             'external_shapes blocks once, with their input count, a C expression and a comment']);
    endif
    if (! isequal (external.shapes{host}, [1 1]) ...
        || ! all (cellfun (@(shape) isequal (shape, [1 1]), shapes(sources{item.id}))))
      continue;
    endif
    translated.ids(end+1) = item.id;
    translated.expressions{end+1} = item.expression;
    translated.notes{end+1} = item.note;
  endfor
endfunction

function lines = translation_helpers (expressions)
  % The helpers that translated expressions use (ob_function_translate):
  % NaN for any NaN operand, so that the export hands a C domain error
  % (where Octave's value is complex) to the Octave function instead of
  % turning it into a finite value.  ob_tr_pow is also NaN for a negative
  % base with an exponent that Octave's xisint does not accept (not an
  % integer, or outside the int range), where Octave's power is complex.
  % For other operands they are pow, Octave's two-argument min and max
  % (a tie gives the first operand) and hypot.  Only the helpers used are
  % defined.
  text = strjoin (expressions, ' ');
  helpers = { ...
    'ob_tr_pow', {'static double ob_tr_pow(double a, double b) {', ...
                  '  if (isnan(a) || isnan(b)) return NAN;', ...
                  '  if (a < 0.0 && !(b > -2147483648.0 && b < 2147483647.0 && b == floor(b))) return NAN;', ...
                  '  return pow(a, b);', '}'}; ...
    'ob_tr_min', {'static double ob_tr_min(double a, double b) { return (isnan(a) || isnan(b)) ? NAN : (b < a ? b : a); }'}; ...
    'ob_tr_max', {'static double ob_tr_max(double a, double b) { return (isnan(a) || isnan(b)) ? NAN : (b > a ? b : a); }'}; ...
    'ob_tr_hypot', {'static double ob_tr_hypot(double a, double b) { return (isnan(a) || isnan(b)) ? NAN : hypot(a, b); }'}};
  lines = {};
  for k = 1:rows (helpers)
    if (! isempty (strfind (text, [helpers{k, 1} '('])))
      lines = [lines helpers{k, 2}];
    endif
  endfor
  if (! isempty (lines))
    lines = [{'/* Helpers of the user Functions translated to C (translate_functions): NaN', ...
              '   for a NaN operand, so that the Octave function decides such an evaluation. */'} lines];
  endif
endfunction

function d = delay_info (delays, parameters, shapes, sources, offsets, flat, ...
                         record_times, periods, steps, inputs, continuous, count_steps, scale)
  % Static description of every Transport Delay for ob_c_delay_lines.
  count = numel (delays);
  d = struct ('ids', delays, 'delay', zeros (1, count), 'width', zeros (1, count), ...
              'input_width', zeros (1, count), 'source_offset', zeros (1, count), ...
              'capacity', zeros (1, count), 'initial', {cell(1, count)}, ...
              'steps', zeros (1, 0), 'inputs', {inputs}, ...
              'continuous', continuous, 'count_steps', count_steps);
  d.ode4 = (isfield (flat, 'simulink_ode4') && flat.simulink_ode4) || isfield (flat, 'simulink_major_delay');
  for k = 1:count
    id = delays(k); params = parameters{id}; source = sources{id}(1);
    d.delay(k) = params.delay;
    d.width(k) = prod (shapes{id});
    d.input_width(k) = prod (shapes{source});
    d.source_offset(k) = offsets(source);
    if (isscalar (params.initial))
      d.initial{k} = repmat (params.initial, d.width(k), 1);
    else
      d.initial{k} = params.initial(:);
    endif
  endfor
  for id = steps
    d.steps(end+1) = flat.blocks(id).value(1);
  endfor
  d.capacity = scale * ob_c_delay_capacity (d.delay, record_times, periods, numel (steps), inputs);
  % Samples (time, values, side flag) plus the per-interval jump list.
  bytes = sum (d.capacity .* (8 * d.width + 9) + 8 * (floor (d.capacity / 2) + 1));
  if (bytes > 2^28)
    error ('ob_codegen:CapacityExceeded', 'ob_codegen: Transport Delay histories need %.0f MB for this output grid; use a coarser grid or interpreted simulation', ...
           bytes / 2^20);
  endif
endfunction

function text = limit_list (bound, initial)
  values = bound .* ones (size (initial));
  parts = cell (1, numel (values));
  for k = 1:numel (values)
    if (values(k) == Inf), parts{k} = 'HUGE_VAL';
    elseif (values(k) == -Inf), parts{k} = '-HUGE_VAL';
    else parts{k} = ob_c_number_list (values(k)); endif
  endfor
  text = strjoin (parts, ',');
endfunction

function lines = reset_lines (resettable, parameters, sources, offsets, state_offsets, sizes, labels, fixed_step)
  % Limited Integrator resets sampled at accepted hits, as ob_runtime_engine's
  % apply_integrator_resets: one side-effect-free probe supplies every reset
  % signal, a triggered state returns to its initial value before the
  % committed evaluation, and fixed-step 'level' also fires when the signal
  % has just returned to zero (with ode45 it fires only while the signal is
  % nonzero, as in ob_runtime_engine apply_integrator_resets).
  lines = {};
  if (isempty (resettable)), return; endif
  lines = {'  {', ...
           '    double reset_probe[OB_VALUE_COUNT], reset_scratch[OB_STATE_STORAGE];', ...
           '    const int reset_status = ob_eval(model, time, model->state, reset_probe, 0, hit, reset_scratch);', ...
           '    if (reset_status != OB_OK) return reset_status;'};
  for j = 1:numel (resettable)
    id = resettable(j); params = parameters{id}; source = sources{id}(2);
    k = j - 1;
    lines = [lines {sprintf('    { /* Limited Integrator %s: %s reset */', strrep (labels{id}, ' ', '/'), params.reset), ...
                    sprintf('      const double signal = reset_probe[%d];', offsets(source))}];
    switch (params.reset)
      case 'level'
        fire = 'signal != 0.0';
        if (fixed_step)
          fire = sprintf ('signal != 0.0 || (model->reset_valid[%d] && model->reset_memory[%d] != 0.0)', k, k);
        endif
      case 'level hold'
        fire = 'signal != 0.0';
      otherwise
        rising = sprintf ('(model->reset_memory[%d] < 0.0 && signal >= 0.0) || (model->reset_memory[%d] == 0.0 && signal > 0.0)', k, k);
        falling = sprintf ('(model->reset_memory[%d] > 0.0 && signal <= 0.0) || (model->reset_memory[%d] == 0.0 && signal < 0.0)', k, k);
        switch (params.reset)
          case 'rising', edge = rising;
          case 'falling', edge = falling;
          otherwise, edge = [rising ' || ' falling];
        endswitch
        fire = sprintf ('model->reset_valid[%d] && (%s)', k, edge);
    endswitch
    lines = [lines {sprintf('      if (%s)', fire), ...
                    sprintf('        memcpy(model->state + %d, p%d, %d*sizeof(double));', state_offsets(id), id, sizes(id)), ...
                    sprintf('      model->reset_memory[%d] = signal;', k), ...
                    sprintf('      model->reset_valid[%d] = 1;', k), '    }'}];
  endfor
  lines{end+1} = '  }';
endfunction

function lines = delay_record_lines (delays)
  % Accepted hits record the right limit of each delayed input.
  lines = {};
  if (isempty (delays)), return; endif
  lines = {'  {', ...
           '    const int delay_status = ob_delay_record_all(model, time, model->value, 0);', ...
           '    if (delay_status != OB_OK) return delay_status;', '  }'};
endfunction

function lines = limited_integrate_lines (continuous, limited, parameters, sources, offsets, state_offsets, sizes, types, ode4, period, solver = 'rk4')
  % Fixed-step integration with Limited Integrator saturation decided from
  % the step's initial state (ob_runtime_integrate saturation_at): a saturated
  % component stops integrating outward, a nonzero level reset holds the whole
  % state, and the result is clamped.  ob_integrate accepts the values already
  % evaluated at the step start, as the Transport Delay segment loop does.
  lines = {'static void ob_derivatives(const double *v, const unsigned char *saturated, double *dy) {', ...
           '  (void)saturated;', '  memset(dy, 0, OB_STATE_STORAGE * sizeof(double));'};
  for id = continuous
    source = sources{id};
    if (strcmp (types{id}, 'Integrator'))
      lines{end+1} = sprintf ('  memcpy(dy + %d, v + %d, %d * sizeof(double));', state_offsets(id), offsets(source), sizes(id));
      continue;
    endif
    o = state_offsets(id);
    if (ode4)
      gate = sprintf ('    dy[%d + i] = (v[%d + i] >= hi%d[i] && rate > 0.0) || (v[%d + i] <= lo%d[i] && rate < 0.0) ? 0.0 : rate;', o, offsets(id), id, offsets(id), id);
    else
      gate = sprintf('    dy[%d + i] = ((saturated[%d + i] & 1u) && rate > 0.0) || ((saturated[%d + i] & 2u) && rate < 0.0) ? 0.0 : rate;', o, o, o);
    endif
    lines = [lines {sprintf('  for (size_t i = 0; i < %d; ++i) {', sizes(id)), ...
                    sprintf('    const double rate = v[%d + i];', offsets(source(1))), ...
                    gate, ...
                    '  }'}];
    if (any (strcmp (parameters{id}.reset, {'level', 'level hold'})))
      lines = [lines {sprintf('  if (v[%d] != 0.0)', offsets(source(2))), ...
                      sprintf('    for (size_t i = 0; i < %d; ++i) dy[%d + i] = 0.0;', sizes(id), o)}];
    endif
  endfor
  lines = [lines {'}', ...
    'static int ob_rhs(const ob_model *model, double time, const double *state, double *dy, int left, const unsigned char *saturated) {', ...
    '  double v[OB_VALUE_COUNT];', '  int status = ob_eval(model, time, state, v, left ? 1 : -1, NULL, NULL);', ...
    '  if (status != OB_OK) return status;', '  ob_derivatives(v, saturated, dy);', '  return OB_OK;', '}'}];
  if (strcmp (solver, 'rk4'))
    lines = [lines { ...
      'static int ob_integrate(const ob_model *model, double start, double end, double *state, const double *initial) {', ...
      '  double k1[OB_STATE_STORAGE], k2[OB_STATE_STORAGE], k3[OB_STATE_STORAGE], k4[OB_STATE_STORAGE];', ...
      '  double stage[OB_STATE_STORAGE];', '  unsigned char saturated[OB_STATE_STORAGE];', ...
      '  memset(saturated, 0, sizeof(saturated));'}];
  else
    lines = [lines { ...
      'static int ob_integrate(const ob_model *model, double start, double end, double *state, const double *initial) {', ...
      '  unsigned char saturated[OB_STATE_STORAGE];', ...
      '  memset(saturated, 0, sizeof(saturated));'}];
  endif
  for id = limited
    o = state_offsets(id);
    lines = [lines {sprintf('  for (size_t i = 0; i < %d; ++i)', sizes(id)), ...
                    sprintf('    saturated[%d + i] = (unsigned char)((state[%d + i] >= hi%d[i] ? 1u : 0u) | (state[%d + i] <= lo%d[i] ? 2u : 0u));', o, o, id, o, id)}];
  endfor
  h = '  const double h = end - start;';
  if (! isempty (period))
    h = sprintf ('  const double period = %.17g, h = fabs((end-start)-period) <= 8.0*DBL_EPSILON*fmax(fabs(start),fabs(end)) ? period : end-start;', period);
  endif
  lines = [lines {h, '  int status = OB_OK;'}];
  if (strcmp (solver, 'rk4'))
    lines = [lines { ...
      '  if (initial) ob_derivatives(initial, saturated, k1);', ...
      '  else { status = ob_rhs(model, start, state, k1, 0, saturated); if (status != OB_OK) return status; }', ...
      '  for (size_t i = 0; i < OB_STATE_COUNT; ++i) stage[i] = state[i] + h/2.0*k1[i];', ...
      '  status = ob_rhs(model, start + h/2.0, stage, k2, 0, saturated); if (status != OB_OK) return status;', ...
      '  for (size_t i = 0; i < OB_STATE_COUNT; ++i) stage[i] = state[i] + h/2.0*k2[i];', ...
      '  status = ob_rhs(model, start + h/2.0, stage, k3, 0, saturated); if (status != OB_OK) return status;', ...
      '  for (size_t i = 0; i < OB_STATE_COUNT; ++i) stage[i] = state[i] + h*k3[i];', ...
      '  status = ob_rhs(model, end, stage, k4, 1, saturated); if (status != OB_OK) return status;', ...
      '  for (size_t i = 0; i < OB_STATE_COUNT; ++i) state[i] += h/6.0*(k1[i] + 2.0*k2[i] + 2.0*k3[i] + k4[i]);'}];
  else
    lines = [lines ob_c_fixed_step(solver, 'limited')];
  endif
  for id = limited
    o = state_offsets(id);
    lines = [lines {sprintf('  for (size_t i = 0; i < %d; ++i) {', sizes(id)), ...
                    sprintf('    const double clipped = state[%d + i] >= lo%d[i] ? state[%d + i] : lo%d[i];', o, id, o, id), ...
                    sprintf('    state[%d + i] = clipped <= hi%d[i] ? clipped : hi%d[i];', o, id, id), '  }'}];
  endfor
  lines = [lines {'  return OB_OK;', '}'}];
endfunction

function lines = external_declarations (external, flat, shapes, sources)
  % Tables and prototype of the host hook for Function blocks without a C
  % mapping.  Row 0 of ob_external_rows/cols is the output shape, rows
  % 1..arity the input shapes.
  count = numel (external.ids);
  arity = cellfun (@numel, sources(external.ids));
  width = max (arity) + 1;
  rows = cols = zeros (count, width);
  names = cell (1, count);
  for k = 1:count
    id = external.ids(k);
    name = flat.blocks(id).name;
    if (! ischar (name) || ! isvarname (name))
      error ('ob_codegen:InvalidBlock', 'ob_codegen: Function block %d needs a function name', id);
    endif
    names{k} = ['"' name '"'];
    rows(k, 1) = external.shapes{k}(1); cols(k, 1) = external.shapes{k}(2);
    for j = 1:arity(k)
      shape = shapes{sources{id}(j)};
      rows(k, j+1) = shape(1); cols(k, j+1) = shape(2);
    endfor
  endfor
  table = @(m) strjoin (arrayfun (@(k) ['{' integer_list(m(k, :)) '}'], 1:count, 'uniformoutput', false), ',');
  lines = {'/* Function blocks without a C mapping, evaluated by the host (ob_accelerate''s', ...
           '   MEX gateway calls the Octave function): ob_external_call fills output from', ...
           '   the inputs, or returns OB_EXTERNAL_ERROR (the function failed),', ...
           '   OB_EXTERNAL_SHAPE (its result is not a real double matrix of the compiled', ...
           '   shape) or OB_EXTERNAL_NONFINITE (its result has a NaN or Inf element).', ...
           '   Not available in standalone exports. */', ...
           sprintf(['enum { OB_EXTERNAL_COUNT = %d, OB_EXTERNAL_WIDTH = %d, OB_EXTERNAL_ERROR = 8, ' ...
                    'OB_EXTERNAL_SHAPE = 9, OB_EXTERNAL_NONFINITE = 10 };'], count, width), ...
           ['static const char *const ob_external_name[OB_EXTERNAL_COUNT] = {' strjoin(names, ',') '};'], ...
           ['static const size_t ob_external_arity[OB_EXTERNAL_COUNT] = {' integer_list(arity) '};'], ...
           ['static const size_t ob_external_rows[OB_EXTERNAL_COUNT][OB_EXTERNAL_WIDTH] = {' table(rows) '};'], ...
           ['static const size_t ob_external_cols[OB_EXTERNAL_COUNT][OB_EXTERNAL_WIDTH] = {' table(cols) '};'], ...
           'static int ob_external_call(size_t index, const double *const *inputs, double *output);'};
endfunction

function o = adaptive_info (continuous, types, parameters, sources, offsets, state_offsets, sizes, ...
                         options, delays, count_steps, points)
  % Continuous states and settings shared by the two adaptive solvers.
  entries = struct ('id', {}, 'state', {}, 'size', {}, 'source', {}, 'output', {}, ...
                    'limited', {}, 'level', {}, 'reset', {});
  for id = continuous
    limited = strcmp (types{id}, 'Limited Integrator');
    level = false; reset = 0;
    if (limited)
      level = any (strcmp (parameters{id}.reset, {'level', 'level hold'}));
      if (level), reset = offsets(sources{id}(2)); endif
    endif
    entries(end+1) = struct ('id', id, 'state', state_offsets(id), 'size', sizes(id), ...
                             'source', offsets(sources{id}(1)), 'output', offsets(id), ...
                             'limited', limited, 'level', level, 'reset', reset);
  endfor
  o = struct ('solver', options.solver, 'count', sum (sizes(continuous)), 'entries', entries, 'reltol', options.reltol, ...
              'abstol', options.abstol, 'maxstep', options.maxstep, 'delays', delays, ...
              'count_steps', count_steps, 'points', points);
endfunction
