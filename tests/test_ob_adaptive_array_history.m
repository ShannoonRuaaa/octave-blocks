function test_ob_adaptive_array_history ()
  cleanup = ob_test_setup ();
  block = @(type, value, name) struct ('type', type, 'value', value, ...
                                       'name', name, 'x', 0, 'y', 0);
  t = [0 0.13 0.2 0.38 0.4 0.67 1];
  for method = {'ode23', 'ode45'}
    opts = struct ('solver', method{1}, 'maxstep', 0.02, 'reltol', 1e-8, 'abstol', 1e-10);
    for initial = {[1; -2], [1 -2], [1 2; -3 4]}
      x = initial{1};
      history = struct ('delay', 0.2, 'initial', x);
      model.blocks = [block('Integrator', 2, 'scalar') block('Gain', -1, 'rate') ...
                      block('Integrator', x, 'state') block('Transport Delay', history, 'past') ...
                      block('Gain', -1, 'feedback') block('Integrator', zeros (size (x)), 'area')];
      model.edges = [1 2; 2 1; 3 4; 4 5; 5 3; 3 6];
      out = compare (model, t, opts, 'octave');
      % For x' = -x(t-0.2) with constant prehistory, integrating each
      % successive interval adds one shifted power to the exact solution.
      for j = 1:numel (t)
        [state, area] = delayed_decay (t(j));
        past = delayed_decay (t(j) - 0.2);
        assert (out.values{j, 3}, x * state, 1e-6);
        assert (out.values{j, 4}, x * past, 1e-6);
        assert (out.values{j, 6}, x * area, 1e-6);
      endfor
      model.blocks(4).value = [0.2 0];
      compare (model, t, opts, 'interpreted');
    endfor
  endfor
endfunction

function out = compare (model, t, opts, expected)
  ref = ob_run (model, t, opts);
  opts.accelerate = 'octave';
  [out, info] = ob_run (model, t, opts);
  assert (strcmp (info.mode, expected), info.reason);
  out.solver_options.accelerate = false;
  assert (isequaln (out, ref));
endfunction

function [state, area] = delayed_decay (t)
  state = 1;
  area = t;
  for k = 1:ceil (t / 0.2)
    dt = t - (k - 1) * 0.2;
    term = (-dt)^k / factorial (k);
    state += term;
    area += term * dt / (k + 1);
  endfor
endfunction
