function test_ob_accelerator_contracts ()
  % Require a working MEX toolchain. No interpreted fallback is allowed.
  t = 0:0.025:2;
  osc = ob_oscillator ();
  out = compare_paths (osc, t);
  assert (ob_scope_data (out, 4), cos (t(:)), 1e-7);

  matrix = [1 2 3; 4 5 6];
  model.blocks = struct ('type', {'Constant', 'Scope'}, ...
                         'x', {.2, .7}, 'y', {.5, .5}, ...
                         'value', {matrix, []}, 'name', {'Source', 'Monitor'});
  model.edges = [1 2];
  out = compare_paths (model, t);
  assert (ob_scope_data (out, 2), repmat (matrix(:).', numel (t), 1));
  samples = ob_signal_values (out, 2);
  assert (samples{end}, matrix);
  disp ('Accelerated scope contracts passed');
endfunction

function actual = compare_paths (model, t)
  expected = ob_run (model, t, struct ('solver', 'rk4', 'accelerate', false));
  opts = struct ('solver', 'rk4', 'accelerate', true, 'log_signals', 'scopes');
  actual = ob_run (model, t, opts);
  assert (actual.accelerated && isempty (actual.accelerate_fallback));
  assert (actual.t, expected.t);
  for k = 1:numel (model.blocks)
    assert (ob_scope_data (actual, k), ob_scope_data (expected, k), 1e-12);
    a = ob_signal_values (actual, k);
    b = ob_signal_values (expected, k);
    assert (size (a), size (b));
    for i = 1:numel (t)
      assert (a{i}, b{i}, 1e-12);
    endfor
  endfor
endfunction
