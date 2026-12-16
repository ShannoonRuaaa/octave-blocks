function report = benchmark_ob_native (repeats = 5)
  % Match peers/bench_recheck.m, including its explicit feedback gain.
  % Run ob_setup ('tests') before calling this function.
  t = 0:0.01:20;
  B = @(kind, v, name) struct ('type', kind, 'value', v, 'name', name, 'x', 0, 'y', 0);
  lag.blocks = [B('Constant', 1, 'Input'), B('Sum', [], 'Sum'), ...
                B('Integrator', 0, 'State'), B('Gain', -1, 'Feedback'), B('Scope', [], 'Scope')];
  lag.edges = [1 2; 4 2; 2 3; 3 4; 3 5];
  chain = ob_oscillator ();
  last = 1;
  for k = 1:20
    chain.blocks(end+1) = B ('Gain', 1.01, sprintf ('extra%d', k));
    chain.edges(end+1, :) = [last numel(chain.blocks)];
    last = numel (chain.blocks);
  endfor
  models = {ob_oscillator(), lag, chain};
  names = {'oscillator', 'first_order', 'extra20'};
  scope = [4 5 4];
  reference = {cos(t(:)), 1 - exp(-t(:)), cos(t(:))};
  report = struct ([]);
  for j = 1:3
    m = models{j};
    timer = tic ();
    [warm, info] = ob_run_logged (m, t, scope(j), 'native');
    initial = toc (timer);
    worst = 0;
    seconds = zeros (1, repeats);
    for i = 1:repeats
      timer = tic ();
      r = ob_run_logged (m, t, scope(j), 'native');
      seconds(i) = toc (timer);
      assert (isequal (r.t, t(:)) && isequal (size (r.values), [2001 1]));
      err = abs (r.values - reference{j});
      assert (all (err < 2e-9));
      worst = max (worst, max (err));
    endfor
    all_ids = 1:numel (m.blocks);
    everything = ob_run_logged (m, t, all_ids, 'native');
    assert (isequal (everything.values(:, scope(j)), r.values));
    % Evict the one-entry plan between calls without charging eviction
    % to the timed run. Keep Octave and the native module loaded.
    cold = zeros (1, repeats);
    for i = 1:repeats
      ob_run_logged (models{mod(j, 3)+1}, 0, 1, 'native');
      timer = tic ();
      [fresh, details] = ob_run_logged (m, t, scope(j), 'native');
      cold(i) = toc (timer);
      assert (! details.plan_reused && isequal (fresh, r));
    endfor
    report(j).model = names{j};
    report(j).first = initial;
    report(j).build = info.build_time;
    report(j).seconds = seconds;
    report(j).median = median (seconds);
    report(j).uncached = cold;
    report(j).max_error = worst;
    report(j).signal_bytes = 8 * [numel(r.values), numel(everything.values)];
    printf ('%s warm %.6fs first %.6fs build %.6fs max error %.3g\n', ...
            names{j}, median (seconds), initial, info.build_time, worst);
  endfor
endfunction
