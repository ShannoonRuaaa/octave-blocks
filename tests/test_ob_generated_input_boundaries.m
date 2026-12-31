function test_ob_generated_input_boundaries ()
  cleanup = ob_test_setup ();
  model = ob_input_example ();
  t = [0 0.1 0.3 0.65 0.9 1];
  for solver = {'rk4', 'ode23', 'ode45'}
    opts = struct ('solver', solver{1});
    periodic = ob_input_signal ([0 0.1 0.2], [2; 4; 8]);
    periodic.repeat_step = 0.1;
    model.inputs = {periodic};
    out = compare (model, t, opts);
    assert (ob_scope_data(out, 1)', [2 4 2 2 2 4]);
    assert (ob_scope_data(out, 3)', [0 0.2 1.4 2.9 4.2 4.4], 1e-9);

    % Offset repeating clock with a second input that switches to zero.
    mixed = model;
    mixed.blocks(4) = mixed.blocks(1);
    mixed.blocks(4).name = 'Pulse';
    mixed.blocks(4).value = 2;
    mixed.blocks(5) = mixed.blocks(2);
    mixed.blocks(5).type = 'Sum';
    mixed.blocks(5).name = 'Total';
    mixed.blocks(5).value = [];
    mixed.edges = [1 5; 4 5; 5 2; 2 3];
    mixed.inputs{1}.t += 0.05;
    mixed.inputs{2} = ob_input_signal ([0 0.35], [1; 3], [1 1], 'linear', true);
    out = compare (mixed, [0 0.35 0.95], opts);
    assert (out.values{end, 3}, 5, 1e-9);

    for method = {'linear', 'zoh'}
      model.inputs = {ob_input_signal([0 0.3], [2; 4], [1 1], method{1}, true)};
      out = compare (model, t, opts);
      assert (ob_scope_data(out, 1)(3:end)', [4 0 0 0]);
      area = 0.6 + 0.3 * strcmp (method{1}, 'linear');
      assert (ob_scope_data(out, 3)(3:end)', area * ones (1, 4), 1e-9);
      out = compare (model, [0 1], opts);
      assert (out.values{end, 3}, area, 1e-9);
    endfor
  endfor

  model.inputs = {periodic};
  opts.accelerate = 'octave';
  fail ('ob_run (model, [0 200000], opts)', 'repeating input exceeds clock precision');
endfunction

function out = compare (model, t, opts)
  ref = ob_run (model, t, opts);
  opts.accelerate = 'octave';
  [out, info] = ob_run (model, t, opts);
  assert (strcmp (info.mode, 'octave'), info.reason);
  out.solver_options.accelerate = false;
  assert (isequaln (out, ref));
endfunction
