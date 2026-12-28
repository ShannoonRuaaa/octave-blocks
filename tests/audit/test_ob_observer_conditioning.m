function test_ob_observer_conditioning ()
  % Unstable plant, stable sampled error pole. The uncorrected forced
  % response exceeds 1e17 even though the estimate stays below one.
  T = .2;
  obs = ob_luenberger_observer (2, 1, 1, 0, exp(2*T)-.5, [], ...
                                 [T 0], 'stacked', 'track-input');
  obs.inputs = {ob_input_signal(0, [1 0], [2 1])};
  t = (0:100)*T;
  expected = expm1 (2*T) * (1 - .5.^(0:100));
  for solver = {'rk4', 'ode45'}
    opts = struct ('solver', solver{1}, 'maxstep', .01);
    r = ob_run (obs, t, opts);
    a = ob_accelerate (obs, t, opts);
    assert (cell2mat (r.values(:,end))', expected, 1e-8);
    assert (cell2mat (a.values(:,end))', expected, 1e-8);
  endfor

  % At one revolution per sample a constant forcing integrates to zero.
  % A half-period pulse still produces a nonzero sampled response.
  A = [0 -2*pi; 2*pi 0];
  obs = ob_luenberger_observer (A, [1;0], eye(2), zeros(2,1), .5*eye(2), ...
                                 [], [1 0], 'split', 'track-input');
  obs.inputs = {ob_input_signal([0 .5], [1;0]), ob_input_signal(0, [0 0], [2 1])};
  opts = struct ('solver', 'ode45', 'maxstep', .01);
  r = ob_run (obs, [0 1 2], opts);
  a = ob_accelerate (obs, [0 1 2], opts);
  expected = [0 0 0; 0 -1/pi -.5/pi];
  assert ([r.values{:,end}], expected, 1e-8);
  assert ([a.values{:,end}], expected, 1e-8);
  disp ('Bounded observer response and resonant sampling passed');
endfunction
