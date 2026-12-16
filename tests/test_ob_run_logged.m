function test_ob_run_logged ()
  cleanup = ob_test_setup ();
  m = ob_oscillator ();
  t = [0 .01 .1 .14 .2 .35 .5 .9];
  reference = ob_run (m, t);
  ids = [4 1 2 4];
  for engine = {'interpreted', 'native'}
    for stride = [1 3 20]
      r = ob_run_logged (m, t', ids', engine{1}, stride);
      assert (isequal (r.ids, ids));
      assert (isequal (r.t, t(1:stride:end)'));
      assert (isequal (r.values, cell2mat (reference.values(1:stride:end, ids))));
      assert (! isfield (r, 'flat_values'));
    endfor
    assert (ob_run_logged (m, 0, 1, engine{1}).values, 1);
  endfor
  [unused, info] = ob_run_logged (m, t, 1, 'native');
  assert (info.plan_reused && info.build_time == 0);
  changed = m;
  changed.blocks(1).value = 2;
  [r, info] = ob_run_logged (changed, t, 4, 'native');
  assert (! info.plan_reused && r.values(1) == 2);

  % A nonautonomous derivative and an explicit input port permutation.
  B = @(type, v, name) struct ('type', type, 'value', v, 'name', name, 'x', 0, 'y', 0);
  p.blocks = [B('Time', [], 'Time') B('Constant', 2, 'Two') B('Product', [], 'Product') ...
              B('Sum', [], 'Sum') B('Integrator', 0, 'State') B('Scope', [], 'Scope')];
  p.edges = [2 1 3 2; 1 1 3 1; 3 1 4 2; 2 1 4 1; 4 1 5 1; 5 1 6 1];
  r = ob_run_logged (p, t, [6 4], 'native');
  assert (r.values, [t(:).^2 + 2*t(:), 2*t(:) + 2], 1e-14);
  assert (isequal (r, ob_run_logged (p, t, [6 4])));
  [nonautonomous, detail] = ob_run_logged (p, t, [6 4], 'native', 1, struct ('solver', 'ode45'));
  assert (nonautonomous.values, r.values, 1e-12);
  assert (detail.integration_steps > numel (t) - 1);
  check_hierarchy (t);
  check_adaptive ();
  p.blocks = p.blocks(1:4);
  p.edges = p.edges(1:4, :);
  assert (isequal (ob_run_logged (p, t, 4, 'native'), ob_run_logged (p, t, 4)));

  % Interpreter selection preserves discrete state updates between samples.
  d = ob_multirate_example ();
  ref = ob_run (d, t);
  r = ob_run_logged (d, t, 4, 'interpreted', 3);
  assert (isequal (r.values, cell2mat (ref.values(1:3:end, 4))));
  check_clocks (d);
  rejected (@() ob_run_logged (ob_conditional_example (), t, 4, 'native'), 'Unsupported');
  changed.blocks(1).value = single (2);
  rejected (@() ob_run_logged (changed, t, 1, 'native'), 'Unsupported');
  changed.blocks(1).value = [1 2];
  rejected (@() ob_run_logged (changed, t, 1, 'native'), 'Unsupported');
  rejected (@() ob_run_logged (m, t, 1, 'other'), 'InvalidEngine');
  for bad = {[], 0, 1.5, 5, Inf, NaN, 1i}
    rejected (@() ob_run_logged (m, t, bad{1}), 'InvalidSelection');
  endfor
  for bad = {0, -1, Inf, NaN, 1.5, [1 2]}
    rejected (@() ob_run_logged (m, t, 1, 'native', bad{1}), 'InvalidStride');
  endfor
  for bad = {[], [1 1], [0 -1], [0 Inf], [0 NaN]}
    rejected (@() ob_run_logged (m, bad{1}, 1), 'InvalidTime');
  endfor
  % The compiled boundary independently checks indices and dependencies.
  rejected (@() __ob_rk4_native__ (t, 1, 2, 0, 0, 1, 2), 'InvalidPlan');
  rejected (@() __ob_rk4_native__ (t, 3, 2, 1, 0, 1, 1), 'InvalidPlan');
  rejected (@() __ob_rk4_native__ (t, 1, 2, 0, 0, NaN, 1), 'InvalidPlan');
  disp ('Selective logging and native RK4/ode45 tests passed');
endfunction

function check_clocks (d)
  % Explicit hits between retained rows must still advance continuous state.
  grid = [0 .1 .35 .7 1 1.5];
  for solver = {'rk4', 'ode45'}
    opts = struct ('solver', solver{1});
    ref = ob_run (d, grid, opts);
    [r, info] = ob_run_logged (d, grid, 1:4, 'native', 2, opts);
    assert (r.values, cell2mat (ref.values(1:2:end, :)), 1e-12);
    assert (info.integration_steps, ref.integration_steps);
    assert (r.values(end, 4), 0.375, 1e-12);
  endfor
  m = ob_oscillator ();
  m.blocks(1).type = m.blocks(2).type = 'Unit Delay';
  m.blocks(2).value = 2;
  m.edges = [2 1; 1 2; 1 3; 2 4];
  m.sample_times = [.5 0; 1 0; 0 0; 0 0];
  r = ob_run_logged (m, 0:.5:2, [1 2], 'native');
  assert (r.values, [1 2; 2 2; 2 1; 1 1; 1 2]);
  m.blocks(1).type = 'Discrete Integrator';
  m.sample_times = [.3 .1; 0 0; 0 0; 0 0];
  grid = [10 10.1 10.15 10.4 10.6 10.7 11];
  r = ob_run_logged (m, grid, 1:4, 'native');
  assert (r.values, cell2mat (ob_run (m, grid).values), 1e-12);
  d.blocks(2).type = 'Unit Delay';
  d.sample_times(2, :) = [.1 0];
  r = ob_run_logged (d, [0 100], 2, 'native');
  assert (r.values(end), 99.9, 1e-12);
  rejected (@() ob_run_logged (d, [1e16 1e16+2], 2, 'native'), 'InvalidClock');
  rejected (@() __ob_rk4_native__ (grid, 8, 0, 1, 0, 1, 1, 1, [], [1 1]), 'InvalidPlan');
endfunction

function check_adaptive ()
  m = ob_oscillator ();
  t = [0 .5 4 10];
  bound = struct ('maxstep', 0.1);
  [bounded, counts] = ob_run_logged (m, [0 1], [1 2], 'native', 1, bound);
  expected = ob_run_logged (m, [0 1], [1 2], 'interpreted', 1, bound);
  assert (counts.integration_steps, 10);
  assert (bounded.values, expected.values, 1e-14);
  opts = struct ('solver', 'ode45', 'reltol', 1e-9, 'abstol', 1e-11, 'maxstep', 0.2);
  [tight, info] = ob_run_logged (m, t, [1 2], 'native', 1, opts);
  [ref, other] = ob_run_logged (m, t, [1 2], 'interpreted', 1, opts);
  assert (tight.values, ref.values, 1e-10);
  assert (tight.values, [cos(t(:)), -sin(t(:))], 1e-7);
  assert (info.integration_steps, other.integration_steps);
  [reduced, sampled] = ob_run_logged (m, t, [2 1], 'native', 2, opts);
  assert (isequal (reduced.values, tight.values(1:2:end, [2 1])));
  assert (sampled.integration_steps == info.integration_steps && sampled.plan_reused);
  [unused, loose] = ob_run_logged (m, t, 1, 'native', 1, struct ('solver', 'ode45'));
  assert (loose.integration_steps < info.integration_steps);
  opts.maxstep = 0.01;
  [unused, capped] = ob_run_logged (m, t, 1, 'native', 1, opts);
  assert (capped.integration_steps >= 1000);
  [unused, empty] = ob_run_logged (ob_example (), t, 1, 'native', 1, opts);
  assert (empty.integration_steps == 0);
  [unused, initial] = ob_run_logged (m, 0, 1, 'native', 1, opts);
  assert (initial.integration_steps == 0);

  % Changing the state dimension must not require another native build.
  many = m;
  for j = 1:3
    offset = numel (many.blocks);
    many.blocks = [many.blocks m.blocks];
    many.edges = [many.edges; m.edges + offset];
  endfor
  opts.maxstep = Inf;
  [r, details] = ob_run_logged (many, t, [1 6 9 14], 'native', 1, opts);
  assert (details.build_time == 0 && ! details.plan_reused);
  assert (r.values, repmat ([cos(t(:)), -sin(t(:))], 1, 2), 1e-7);
  rejected (@() ob_run_logged (m, t, 1, 'native', 1, struct ('zero_crossings', true)), 'Unsupported');
  opts.maxstep = realmin ();
  rejected (@() ob_run_logged (m, [1 2], 1, 'native', 1, opts), 'StepFailed');
  opts.maxstep = Inf;
  [again, fresh] = ob_run_logged (m, t, [1 2], 'native', 1, opts);
  assert (fresh.plan_reused && isequal (again.values, tight.values));
  opts.maxstep = single (0.1);
  rejected (@() ob_run_logged (m, t, 1, 'native', 1, opts), 'Unsupported');
  for bad = {[1 1], [0 1 1], [1 Inf 1], [1 1 NaN], [1 1 -1]}
    rejected (@() __ob_rk4_native__ (t, 1, 2, 0, 0, 1, 1, 1, bad{1}), 'InvalidPlan');
  endfor
endfunction

function check_hierarchy (t)
  m = ob_subsystem_example ();
  wrapper = ob_subsystem_template ();
  wrapper.blocks(2) = m.blocks(1);
  m.blocks(1).value = wrapper;
  ids = struct ('path', {[1 2 2], 4, [2 2], 1}, 'port', {1, 1, 1, 1});
  base = ob_run (m, t);
  expected = [ob_scope_data(base, [1 2 2]), ob_scope_data(base, 4), ...
              ob_scope_data(base, [2 2]), ob_scope_data(base, 1)];
  for engine = {'interpreted', 'native'}
    r = ob_run_logged (m, t, ids, engine{1}, 2);
    assert (isequal (r.values, expected(1:2:end, :)));
    r = ob_run_logged (m, t, [4 2 1], engine{1});
    assert (isequal (r.values, expected(:, [2 3 4])));
  endfor
  for solver = {'ode45', 'ode15s'}
    if (strcmp (solver{1}, 'ode15s') && ! ob_ode15s_available ()), continue; endif
    opts = struct ('solver', solver{1}, 'reltol', 1e-8, 'abstol', 1e-10, 'maxstep', 0.05);
    ref = ob_run (m, t, opts);
    r = ob_run_logged (m, t, ids, 'interpreted', 3, opts);
    assert (isequal (r.values(:, 1), ob_scope_data(ref, [1 2 2])(1:3:end)));
    assert (isequal (r.values(:, 3), ob_scope_data(ref, [2 2])(1:3:end)));
    assert (max (abs (r.values(:, 1) - cos (r.t))) < 1e-6);
    if (strcmp (solver{1}, 'ode45'))
      [native, info] = ob_run_logged (m, t, ids, 'native', 3, opts);
      assert (native.values, r.values, 1e-10);
      assert (info.integration_steps, ref.integration_steps);
    else
      rejected (@() ob_run_logged (m, t, ids, 'native', 1, opts), 'Unsupported');
    endif
    printf ('Selective logging matched nested %s outputs\n', solver{1});
  endfor
  child = ob_subsystem_template ();
  child.blocks(2).value = 2;
  child.blocks(4) = child.blocks(3);
  child.blocks(4).value = 2;
  child.blocks(4).name = 'Second';
  child.edges = [1 2; 2 3; 1 4];
  multi = ob_example ();
  multi.blocks(2).type = 'Subsystem';
  multi.blocks(2).value = child;
  multi.blocks(4) = multi.blocks(3);
  multi.edges = [1 1 2 1; 2 2 4 1; 2 1 3 1];
  ids = struct ('path', {2, 2, [2 2]}, 'port', {2, 1, 1});
  for engine = {'interpreted', 'native'}
    r = ob_run_logged (multi, t, ids, engine{1});
    assert (r.values, [t(:), 2*t(:), 2*t(:)]);
    for bad = {struct('path', 2, 'port', 3), struct('path', [2 8], 'port', 1), ...
               struct('path', 2, 'port', 0), struct('path', [], 'port', 1)}
      rejected (@() ob_run_logged (multi, t, bad{1}, engine{1}), 'InvalidSelection');
    endfor
  endfor
  rejected (@() ob_run_logged (m, t, 1, 'interpreted', 1, struct ('accelerate', true)), 'InvalidEngine');
endfunction

function rejected (call, suffix)
  try
    call ();
  catch err
    assert (strcmp (err.identifier, ['ob_native:' suffix]), err.message);
    return;
  end_try_catch
  error ('Expected rejection: %s', suffix);
endfunction
