function report = benchmark_ob_rk4 (repeats = 5)
  % Time warm public API runs with a logged output and an analytic reference.
  % From the repository root: ob_setup ('tests'); benchmark_ob_rk4 ();
  t = 0:0.01:20;
  block = @(kind, value, name) struct ('type', kind, 'value', value, ...
                                      'name', name, 'x', 0, 'y', 0);
  lag.blocks = [block('Constant', 1, 'Input'), block('Sum', [], 'Sum'), ...
                block('Integrator', 0, 'State'), block('Gain', -1, 'Feedback'), ...
                block('Scope', [], 'Scope')];
  lag.edges = [1 2; 4 2; 2 3; 3 4; 3 5];
  models = {ob_oscillator(), lag};
  names = {'oscillator', 'first_order'};
  expected = {cos(t(:)), 1 - exp(-t(:))};
  modes = {'interpreted', 'octave', 'c'};
  acceleration = {false, 'octave', true};
  report = struct ([]);
  for j = 1:numel (models)
    model = models{j};
    for k = 1:numel (modes)
      opts = struct ('solver', 'rk4', 'accelerate', acceleration{k});
      [warm, info] = ob_run (model, t, opts);
      assert (strcmp (info.mode, modes{k}));
      seconds = zeros (1, repeats);
      worst = 0;
      for i = 1:repeats
        timer = tic ();
        result = ob_run (model, t, opts);
        x = cell2mat (result.values(:, end));
        seconds(i) = toc (timer);
        assert (isequal (result.t, t(:)) && isequal (size (x), size (t(:))));
        err = abs (x - expected{j});
        assert (all (err < 1e-7));
        worst = max (worst, max (err));
      endfor
      report(end+1) = struct ('model', names{j}, 'mode', modes{k}, ...
                              'seconds', seconds, 'median', median (seconds), ...
                              'max_error', worst);
      printf ('%s %s median %.6fs max error %.3g\n', names{j}, modes{k}, median (seconds), worst);
      fflush (stdout);
    endfor
  endfor
endfunction
