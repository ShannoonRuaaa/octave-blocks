function test_ob_observer_feedback ()
  % A sensor reports only capacitor voltage. The controller also uses
  % estimated current. Check every hit against exact held-input dynamics.
  A = [-2 -1; 1 0]; B = [1;0]; C = [0 1];
  K = [.5 1]; L = [.1;.2]; target = [0;1];
  x0 = [.1;.2];
  plant = ob_rlc (2, 1, 1, x0);
  [Ad, Bd] = ob_c2d_state_space (A, B, C, 0, .1);
  predictor = ob_luenberger_observer (Ad, Bd, C, 0, L, [], [.1 0], 'split');
  continuous = ob_luenberger_observer (A, B, C, 0, L, [], [0 0], 'split');
  ts = 0:.05:1;
  transition = expm ([A B; zeros(1,3)]*.05);
  propagator = expm ([A-L*C B L; zeros(2,4)]*.05);
  for discrete = [true false]
    if (discrete), obs = predictor; else obs = continuous; endif
    for phase = [0 1]
      model = ob_hybrid_loop (plant, K, [.1 0; .2 .05*phase], target, 0, obs);
      x = x0; z = zeros (2,1); u = 0;
      expected = zeros (numel(ts), 5);
      for k = 0:numel(ts)-1
        if (mod (k,2) == 0)
          y = C*x;
          if (discrete && k > 0), z = next; endif
        endif
        if (mod (k,4) == phase), u = K*(target-z); endif
        expected(k+1,:) = [C*x y u z'];
        if (! discrete)
          z = propagator(1:2,:)*[z;u;y];
        elseif (mod (k,2) == 0)
          next = (transition^2)(1:2,:)*[z;u] + L*(y-C*z);
        endif
        x = transition(1:2,:)*[x;u];
      endfor
      for solver = {'rk4', 'ode45'}
        opts = struct ('solver', solver{1}, 'maxstep', .01);
        if (strcmp (solver{1}, 'rk4')), idx = 1:numel(ts);
        else idx = [1 4 9 14 21]; endif
        a = ob_run (model, ts(idx), opts);
        b = ob_accelerate (model, ts(idx), opts);
        for result = {a, b}
          v = result{1}.values;
          actual = [cell2mat(v(:,8:10)), [v{:,12}]'];
          assert (actual, expected(idx,:), 1e-8);
        endfor
      endfor
    endfor
  endfor
  % Two independent controls, two sensors and nonzero direct feedthrough.
  I = eye (2);
  plant = ob_state_space (-I, I, I, .25*I);
  obs = ob_luenberger_observer (-I, I, I, .25*I, 2*I, [], [0 0], 'split');
  m = ob_hybrid_loop (plant, I, [.1 0; .2 0], [1;2], [0;0], obs);
  r = ob_run (m, [0 .05 .1], struct ('maxstep', .002));
  assert (r.values{1,9}, [.25;.5], 1e-12);
  assert (r.values{end,12}, [1;2]*(1-exp(-.3))/3, 1e-10);
  try
    ob_hybrid_loop (plant, 1, [.1 0; .2 0], 1, 0, obs);
    error ('Accepted incompatible control port');
  catch err
    assert (err.identifier, 'octave_blocks:ObserverPorts');
  end_try_catch
  disp ('Continuous and discrete observer feedback passed in Octave and generated C');
endfunction
