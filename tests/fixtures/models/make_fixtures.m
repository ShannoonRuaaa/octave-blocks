function make_fixtures (outdir, release, with_command_api, with_targets = false)
  % Save fixture models with THIS release's code and record its outputs.
  % Run in a fresh Octave with only the release on the path, from a folder
  % without ob_setup.m (tests/fixtures/models/README.md).
  %
  % WITH_COMMAND_API adds the 0.3.0 command-API lag saved with save_system.
  % WITH_TARGETS (1.0.0 and later) adds the 1.x reference cases that
  % doc/ROADMAP.md ("Versioned model files") asks for:
  %   input_signal             root input table (ob_input_example)
  %   ode15s_oscillator        ode15s; needs an Octave with SUNDIALS IDA
  %   command_api_discrete     discrete-only Zero-Order Hold, Memory, Delay
  %   command_api_substituted  the lag with Solver ode23, which runs as ode45
  %   external_input           sim's LoadExternalInput/ExternalInput table
  %   from_workspace_sampled   From Workspace with SampleTime [T offset]
  %   library_insert           Sum '+-', PID Controller and Transfer Fcn
  %                            built as the editor's Library... action does
  %   moving_average           ob_moving_average (a Discrete FIR)
  %   command_api_backlash     per-channel BacklashWidth, inherited and sampled
  %   resettable               reset subsystem around a sampled enabled child
  % command_api_* files are written by save_system; the rest, including the
  % command-API models that need workspace data, by ob_save_model.
  if (! exist (outdir, 'dir')), mkdir (outdir); endif
  rk4 = struct ('solver', 'rk4');
  adaptive = struct ('solver', 'ode45', 'reltol', 1e-8, 'abstol', 1e-10);
  cases = {'editor_example',    ob_example(),             [0 10 0.1], rk4;
           'editor_oscillator', ob_oscillator(),          [0 10 0.1], rk4;
           'conditional',       ob_conditional_example(), [0 6 0.25], rk4;
           'multirate',         ob_multirate_example(),   [0 1 0.1],  rk4;
           'ode45_oscillator',  ob_oscillator(),          [0 10 0.5], adaptive};
  % Releases before 0.3.0 have no ob_simulink; the default call needs none.
  uses_api = with_command_api || with_targets;
  if (uses_api), ob_simulink ('bdclose', 'all'); endif
  if (with_command_api)
    cases(end+1,:) = save_lag (outdir, 'lag', 'command_api_lag', 'ode45');
  endif
  if (with_targets)
    stiff = struct ('solver', 'ode15s', 'reltol', 1e-6, 'abstol', 1e-9);
    cases(end+1,:) = {'input_signal', ob_input_example(), [0 2 0.1], rk4};
    cases(end+1,:) = {'ode15s_oscillator', ob_oscillator(), [0 10 0.5], stiff};
    cases(end+1,:) = save_discrete (outdir);
    % Simulink's ode23 has no implementation here; the settings run as ode45
    % (sim warns ob_simulink:SolverSubstituted), and save_system stores the
    % ode45 that the run uses.
    cases(end+1,:) = save_lag (outdir, 'substituted', 'command_api_substituted', 'ode23');
    cases(end+1,:) = external_input ();
    cases(end+1,:) = from_workspace ();
    cases(end+1,:) = {'library_insert', library_insert(), [0 10 0.1], rk4};
    average.blocks = struct ('type', {'Time', 'Subsystem', 'Scope'}, ...
                             'value', {[], ob_moving_average(4, 0.5), []}, ...
                             'name', {'t', 'Average', 'y'}, ...
                             'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
    average.edges = [1 1 2 1; 2 1 3 1];
    cases(end+1,:) = {'moving_average', average, [0 5 0.25], rk4};
    cases(end+1,:) = save_backlash (outdir);
    cases(end+1,:) = {'resettable', resettable(), [0 8 1], rk4};
  endif
  if (uses_api), ob_simulink ('bdclose', 'all'); endif
  for k = 1:rows (cases)
    [name, model, config, options] = cases{k,:};
    options = ob_solver_options (options);
    t = ob_time_grid (config(1), config(2), config(3));
    result = ob_run (model, t, options);
    scopes = ob_scope_paths (model);
    traces = cell (1, numel (scopes));
    for s = 1:numel (scopes)
      traces{s} = ob_scope_data (result, scopes{s});
    endfor
    file = fullfile (outdir, [name '.mat']);
    if (! strncmp (name, 'command_api_', 12))   % those were saved by save_system
      ob_save_model (file, model, config, options);
    endif
    expected = struct ('release', release, 'octave', OCTAVE_VERSION, 't', t(:), ...
                       'scopes', {scopes}, 'traces', {traces}, 'solver', options.solver, ...
                       'reltol', options.reltol);
    save ('-mat7-binary', fullfile (outdir, [name '.expected.mat']), 'expected');
    printf ('%s %s: %d samples, %d scope(s)\n', release, name, numel (t), numel (scopes));
  endfor
endfunction

function row = save_lag (outdir, system, name, solver)
  % The 0.3.0 command-API first-order lag, saved with save_system as NAME.
  ob_simulink ('new_system', system);
  ob_simulink ('add_block', 'simulink/Sources/Step', [system '/Input'], 'Time', '0.5');
  ob_simulink ('add_block', 'simulink/Math Operations/Sum', [system '/Error'], 'Inputs', '+-');
  ob_simulink ('add_block', 'simulink/Math Operations/Gain', [system '/K'], 'Gain', '2');
  ob_simulink ('add_block', 'simulink/Continuous/Integrator', [system '/State']);
  ob_simulink ('add_block', 'simulink/Sinks/Scope', [system '/Scope']);
  ob_simulink ('add_line', system, 'Input/1', 'Error/1');
  ob_simulink ('add_line', system, 'State/1', 'Error/2');
  ob_simulink ('add_line', system, 'Error/1', 'K/1');
  ob_simulink ('add_line', system, 'K/1', 'State/1');
  ob_simulink ('add_line', system, 'State/1', 'Scope/1');
  ob_simulink ('set_param', system, 'Solver', solver, 'StopTime', '3', 'FixedStep', '0.1', ...
               'RelTol', '1e-8', 'AbsTol', '1e-10');
  ob_simulink ('save_system', system, fullfile (outdir, [name '.mat']));
  [model, config, options] = ob_simulink ('get_model', system);
  row = {name, model, config, options};
endfunction

function row = save_discrete (outdir)
  % Clock -> Zero-Order Hold (0.2) -> Memory -> Delay (3 samples), with no
  % continuous states (test_ob_discrete_blocks checks each block alone).
  s = 'discrete';
  ob_simulink ('new_system', s);
  ob_simulink ('add_block', 'simulink/Sources/Clock', [s '/t']);
  ob_simulink ('add_block', 'simulink/Discrete/Zero-Order Hold', [s '/Hold'], 'SampleTime', '0.2');
  ob_simulink ('add_block', 'simulink/Discrete/Memory', [s '/Memory'], 'InitialCondition', '-2');
  ob_simulink ('add_block', 'simulink/Discrete/Delay', [s '/Delay'], 'DelayLength', '3', ...
               'InitialCondition', '-1', 'SampleTime', '0.2');
  ob_simulink ('add_block', 'simulink/Sinks/Scope', [s '/Held']);
  ob_simulink ('add_block', 'simulink/Sinks/Scope', [s '/Delayed']);
  ob_simulink ('add_line', s, 't/1', 'Hold/1');
  ob_simulink ('add_line', s, 'Hold/1', 'Memory/1');
  ob_simulink ('add_line', s, 'Hold/1', 'Held/1');
  ob_simulink ('add_line', s, 'Memory/1', 'Delay/1');
  ob_simulink ('add_line', s, 'Delay/1', 'Delayed/1');
  ob_simulink ('set_param', s, 'Solver', 'ode4', 'FixedStep', '0.2', 'StopTime', '3');
  ob_simulink ('save_system', s, fullfile (outdir, 'command_api_discrete.mat'));
  [model, config, options] = ob_simulink ('get_model', s);
  row = {'command_api_discrete', model, config, options};
endfunction

function row = external_input ()
  % A root In1 fed by ExternalInput (linear interpolation) into an
  % integrator. save_system does not keep the input data, so the model that
  % get_model returns, with its input table, is saved instead.
  s = 'inputs';
  ob_simulink ('new_system', s);
  ob_simulink ('add_block', 'simulink/Sources/In1', [s '/u']);
  ob_simulink ('add_block', 'simulink/Math Operations/Gain', [s '/K'], 'Gain', '2');
  ob_simulink ('add_block', 'simulink/Continuous/Integrator', [s '/State']);
  ob_simulink ('add_block', 'simulink/Sinks/Scope', [s '/Scope']);
  ob_simulink ('add_line', s, 'u/1', 'K/1');
  ob_simulink ('add_line', s, 'K/1', 'State/1');
  ob_simulink ('add_line', s, 'State/1', 'Scope/1');
  ob_simulink ('set_param', s, 'Solver', 'ode4', 'FixedStep', '0.1', 'StopTime', '2', ...
               'LoadExternalInput', 'on', 'ExternalInput', '[0 1; 0.3 -2; 0.7 0.5; 1.2 4; 2 3]');
  [model, config, options] = ob_simulink ('get_model', s);
  row = {'external_input', model, config, options};
endfunction

function row = from_workspace ()
  % From Workspace sampled at [0.5 0.125] with Interpolate off: the held
  % value changes only at source hits. Saved as get_model returns it.
  s = 'sampled';
  ob_simulink ('new_system', s);
  ob_simulink ('add_block', 'simulink/Sources/From Workspace', [s '/F'], ...
               'VariableName', '[0.25 2; 0.75 4; 1.25 6]', 'Interpolate', 'off', ...
               'OutputAfterFinalValue', 'Holding final value', 'SampleTime', '[0.5 0.125]');
  ob_simulink ('add_block', 'simulink/Sinks/Scope', [s '/Scope']);
  ob_simulink ('add_line', s, 'F/1', 'Scope/1');
  ob_simulink ('set_param', s, 'Solver', 'ode4', 'FixedStep', '0.125', 'StopTime', '2');
  [model, config, options] = ob_simulink ('get_model', s);
  row = {'from_workspace_sampled', model, config, options};
endfunction

function model = library_insert ()
  % Setpoint -> Sum '+-' -> PID Controller -> Transfer Fcn -> Scope, with
  % the plant fed back (the loop of test_ob_simulink_api_reference). The
  % library blocks come from ob_simulink ('library_block'), and every block
  % is stored with one struct schema, as the editor's Library... action
  % stores them (octave_blocks.m).
  L = @(varargin) ob_simulink ('library_block', varargin{:});
  parts = {struct('type', 'Constant', 'value', 1, 'name', 'Setpoint'), ...
           L('simulink/Math Operations/Sum', 'Error', 'Inputs', '+-'), ...
           L('simulink/Continuous/PID Controller', 'PID', 'P', '2', 'I', '1'), ...
           L('simulink/Continuous/Transfer Fcn', 'Plant', 'Denominator', '[1 3 2]'), ...
           struct('type', 'Scope', 'value', [], 'name', 'Output')};
  names = {'type'; 'value'; 'name'; 'x'; 'y'};
  for k = 1:numel (parts)
    for field = fieldnames (parts{k})'
      if (! any (strcmp (names, field{1}))), names{end+1, 1} = field{1}; endif
    endfor
  endfor
  for k = 1:numel (parts)
    block = parts{k};
    for field = names'
      if (! isfield (block, field{1})), block.(field{1}) = []; endif
    endfor
    block.x = 0.1 + 0.2 * (k - 1); block.y = 0.5;
    model.blocks(k) = orderfields (block, names);
  endfor
  model.edges = [1 1 2 1; 4 1 2 2; 2 1 3 1; 3 1 4 1; 4 1 5 1];
endfunction

function row = save_backlash (outdir)
  % One sine into two Backlash blocks with widths [0 0.5 1]: inherited with
  % per-channel initial outputs, and sampled at [0.25 0.1] (zero before the
  % first hit).
  s = 'backlash';
  ob_simulink ('new_system', s);
  ob_simulink ('add_block', 'simulink/Sources/Sine Wave', [s '/U'], 'Amplitude', '2');
  ob_simulink ('add_block', 'simulink/Discontinuities/Backlash', [s '/Inherited'], ...
               'BacklashWidth', '[0 0.5 1]', 'InitialOutput', '[0 1 2]');
  ob_simulink ('add_block', 'simulink/Discontinuities/Backlash', [s '/Sampled'], ...
               'BacklashWidth', '[0 0.5 1]', 'InitialOutput', '0.3', 'SampleTime', '[0.25 0.1]');
  ob_simulink ('add_block', 'simulink/Sinks/Scope', [s '/Inherited play']);
  ob_simulink ('add_block', 'simulink/Sinks/Scope', [s '/Sampled play']);
  ob_simulink ('add_line', s, 'U/1', 'Inherited/1');
  ob_simulink ('add_line', s, 'U/1', 'Sampled/1');
  ob_simulink ('add_line', s, 'Inherited/1', 'Inherited play/1');
  ob_simulink ('add_line', s, 'Sampled/1', 'Sampled play/1');
  ob_simulink ('set_param', s, 'Solver', 'ode4', 'FixedStep', '0.05', 'StopTime', '4');
  ob_simulink ('save_system', s, fullfile (outdir, 'command_api_backlash.mat'));
  [model, config, options] = ob_simulink ('get_model', s);
  row = {'command_api_backlash', model, config, options};
endfunction

function model = resettable ()
  % A rising-edge reset subsystem around an enabled child whose Unit Delay
  % runs on its own 2 s clock (nested_slow in test_ob_advanced_simulink,
  % from the Simulink R2026b reference_ob_reset_enabled traces).
  inner = ob_subsystem_template ();
  inner.blocks(2).type = 'Unit Delay'; inner.blocks(2).value = -5;
  inner.execution = struct ('mode', 'enabled', 'states', 'held', 'outputs', 'held', ...
                            'initial_outputs', {{-9}});
  inner.sample_times = [0 0; 2 0; 0 0];
  outer = ob_subsystem_template ();
  outer.execution = struct ('mode', 'reset_rising');
  outer.blocks(2).type = 'Subsystem'; outer.blocks(2).value = inner;
  outer.blocks(2).name = 'Enabled delay';
  outer.blocks(4) = outer.blocks(1); outer.blocks(4).value = 2; outer.blocks(4).name = 'In2';
  outer.edges = [1 1 2 1; 4 1 2 2; 2 1 3 1];
  model.blocks = struct ('type', {'Inport', 'Subsystem', 'Scope', 'Inport', 'Inport'}, ...
                         'value', {1, outer, [], 2, 3}, ...
                         'name', {'u', 'Resettable', 'y', 'Enable', 'Reset'}, ...
                         'x', {0.1, 0.5, 0.9, 0.1, 0.1}, 'y', {0.5, 0.5, 0.5, 0.3, 0.1});
  model.edges = [1 1 2 1; 4 1 2 2; 5 1 2 3; 2 1 3 1];
  model.inputs = {ob_input_signal(0:8, (10:18)'), ob_input_signal([0 3 5], [1; 0; 1]), ...
                  ob_input_signal([0 2], [0; 1])};
endfunction
