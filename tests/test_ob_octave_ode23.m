function test_ob_octave_ode23 ()
  cleanup = ob_test_setup ();
  block = @(type, value, name) struct ('type', type, 'value', value, ...
                                       'name', name, 'x', 0, 'y', 0);
  decay.blocks = [block('Integrator', 1, 'state') block('Gain', -2, 'rate')];
  decay.edges = [1 2; 2 1];
  delayed.blocks = [block('Step', [0.25 0 1], 'step') ...
                    block('Transport Delay', [0.3 0], 'delay') ...
                    block('Integrator', 0, 'state')];
  delayed.edges = [1 2; 2 3];
  leaf = ob_subsystem_template ();
  leaf.blocks(2).type = 'Integrator';
  leaf.blocks(2).value = 0;
  parent = ob_subsystem_template ();
  parent.blocks(2).type = 'Subsystem';
  parent.blocks(2).value = leaf;
  nested = delayed;
  nested.blocks(3) = block ('Subsystem', parent, 'outer');
  nested.blocks(4) = block ('Scope', [], 'out');
  nested.edges(end+1, :) = [3 4];
  t = [0 0.11 0.4 0.55 0.73 1];
  for model = {decay, delayed, nested}
    for method = {'ode23', 'ode45', 'ode23'}
      opts = struct ('solver', method{1}, 'maxstep', 0.04, 'reltol', 1e-7, 'abstol', 1e-9);
      ref = ob_run (model{1}, t, opts);
      opts.accelerate = 'octave';
      [run, info] = ob_run (model{1}, t, opts);
      assert (strcmp (info.mode, 'octave'), info.reason);
      run.solver_options.accelerate = false;
      assert (isequaln (run, ref));
      if (numel (model{1}.blocks) == 2)
        assert (run.values{end, 1}, exp (-2), 1e-6);
      else
        assert (run.values{end, end}, 0.45, 1e-8);
      endif
    endfor
  endfor
  % The command API carries the step controller across output requests.
  delayed.simulink_delay45 = 0.02;
  [run, info] = ob_run (delayed, t, opts);
  assert (strcmp (info.mode, 'interpreted'));
  opts.accelerate = false;
  run.solver_options.accelerate = false;
  assert (isequaln (run, ob_run (delayed, t, opts)));
endfunction
