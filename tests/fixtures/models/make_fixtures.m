function make_fixtures (outdir, release, with_command_api)
  % Save fixture models with THIS release's code and record its outputs.
  % Run in a fresh Octave with only the release on the path.
  if (! exist (outdir, 'dir')), mkdir (outdir); endif
  rk4 = struct ('solver', 'rk4');
  adaptive = struct ('solver', 'ode45', 'reltol', 1e-8, 'abstol', 1e-10);
  cases = {'editor_example',    ob_example(),             [0 10 0.1], rk4;
           'editor_oscillator', ob_oscillator(),          [0 10 0.1], rk4;
           'conditional',       ob_conditional_example(), [0 6 0.25], rk4;
           'multirate',         ob_multirate_example(),   [0 1 0.1],  rk4;
           'ode45_oscillator',  ob_oscillator(),          [0 10 0.5], adaptive};
  if (with_command_api)
    ob_simulink ('bdclose', 'all');
    ob_simulink ('new_system', 'lag');
    ob_simulink ('add_block', 'simulink/Sources/Step', 'lag/Input', 'Time', '0.5');
    ob_simulink ('add_block', 'simulink/Math Operations/Sum', 'lag/Error', 'Inputs', '+-');
    ob_simulink ('add_block', 'simulink/Math Operations/Gain', 'lag/K', 'Gain', '2');
    ob_simulink ('add_block', 'simulink/Continuous/Integrator', 'lag/State');
    ob_simulink ('add_block', 'simulink/Sinks/Scope', 'lag/Scope');
    ob_simulink ('add_line', 'lag', 'Input/1', 'Error/1');
    ob_simulink ('add_line', 'lag', 'State/1', 'Error/2');
    ob_simulink ('add_line', 'lag', 'Error/1', 'K/1');
    ob_simulink ('add_line', 'lag', 'K/1', 'State/1');
    ob_simulink ('add_line', 'lag', 'State/1', 'Scope/1');
    ob_simulink ('set_param', 'lag', 'Solver', 'ode45', 'StopTime', '3', 'FixedStep', '0.1', ...
                 'RelTol', '1e-8', 'AbsTol', '1e-10');
    ob_simulink ('save_system', 'lag', fullfile (outdir, 'command_api_lag.mat'));
    [model, config, options] = ob_simulink ('get_model', 'lag');
    cases(end+1,:) = {'command_api_lag', model, config, options};
    ob_simulink ('bdclose', 'all');
  endif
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
    if (! strcmp (name, 'command_api_lag'))   % saved by save_system above
      ob_save_model (file, model, config, options);
    endif
    expected = struct ('release', release, 'octave', OCTAVE_VERSION, 't', t(:), ...
                       'scopes', {scopes}, 'traces', {traces}, 'solver', options.solver, ...
                       'reltol', options.reltol);
    save ('-mat7-binary', fullfile (outdir, [name '.expected.mat']), 'expected');
    printf ('%s %s: %d samples, %d scope(s)\n', release, name, numel (t), numel (scopes));
  endfor
endfunction
