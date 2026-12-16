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
  p.blocks = p.blocks(1:4);
  p.edges = p.edges(1:4, :);
  assert (isequal (ob_run_logged (p, t, 4, 'native'), ob_run_logged (p, t, 4)));

  % Interpreter selection preserves discrete state updates between samples.
  d = ob_multirate_example ();
  ref = ob_run (d, t);
  r = ob_run_logged (d, t, 4, 'interpreted', 3);
  assert (isequal (r.values, cell2mat (ref.values(1:3:end, 4))));
  rejected (@() ob_run_logged (d, t, 4, 'native'), 'Unsupported');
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
  disp ('Selective logging and native RK4 tests passed');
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
