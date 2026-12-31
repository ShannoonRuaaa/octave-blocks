function test_ob_adaptive_arrays ()
  cleanup = ob_test_setup ();
  block = @(type, value, name) struct ('type', type, 'value', value, ...
                                       'name', name, 'x', 0, 'y', 0);
  t = [0 0.08 0.21 0.63 1];
  for solver = {'ode23', 'ode45'}
    opts = struct ('solver', solver{1}, 'maxstep', 0.07, 'reltol', 1e-7, 'abstol', 1e-9);
    for initial = {[1 -2 3], [1; -2; 3], [1 -2 3; 4 5 -6]}
      x = initial{1};
      model.blocks = [block('Integrator', 2, 'scalar') block('Gain', -1, 'decay') ...
                      block('Integrator', x, 'array') block('Gain', -2, 'rate') ...
                      block('Integrator', zeros (size (x)), 'area')];
      model.edges = [1 2; 2 1; 3 4; 4 3; 3 5];
      out = compare (model, t, opts);
      assert (out.values{end, 1}, 2 * exp (-1), 1e-6);
      assert (out.values{end, 3}, x * exp (-2), 1e-6);
      assert (out.values{end, 5}, x * (1 - exp (-2)) / 2, 1e-6);
    endfor

    % A transpose preserves the element count but breaks the state contract.
    bad.blocks = [block('Constant', x.', 'rate') block('Integrator', x, 'state')];
    bad.edges = [1 2];
    for mode = {false, 'octave'}
      invalid = opts;
      invalid.accelerate = mode{1};
      fail ('ob_run (bad, t, invalid)', 'Integrator block 2 derivative must .*match its state shape');
    endfor

    child = ob_subsystem_template ();
    child.blocks(2).type = 'Integrator';
    child.blocks(2).value = zeros (size (x));
    nested.blocks = [block('Constant', single (x), 'input') ...
                     block('Subsystem', child, 'inner') block('Scope', [], 'output')];
    nested.edges = [1 2; 2 3];
    out = compare (nested, t, opts);
    assert (out.values{end, 3}, x, 1e-10);
  endfor
endfunction

function out = compare (model, t, opts)
  ref = ob_run (model, t, opts);
  opts.accelerate = 'octave';
  [out, info] = ob_run (model, t, opts);
  assert (strcmp (info.mode, 'octave'), info.reason);
  out.solver_options.accelerate = false;
  assert (isequaln (out, ref));
endfunction
