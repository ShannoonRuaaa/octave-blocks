function test_ob_observer_timing ()
  % The actuator changes at .03, .10, .17, ...; the observer runs at
  % 0, .2, .4, ... . Exact estimates coincide with the plant at each hit.
  obs = ob_luenberger_observer (-1, 1, 1, 0, .3, [], [.2 0], 'split', 'track-input');
  loop = ob_hybrid_loop (ob_rc (1, 1), 2, [.2 0; .07 .03], 1, 0, obs);
  t = [0 .05 .2 .25 .4 .45 .6 .65 .8];
  expected = zeros (size (t));
  x = 0; u = 0;
  for k = 1:2:numel(t)-2
    first = .03 + .07 * ceil ((t(k) - .03)/.07 - 1e-12);
    before = u + (x-u)*exp (t(k)-first);
    u = 2*(1-x);
    x = u + (before-u)*exp (first-t(k+2));
    expected(k+2) = x;
    if (k+3 <= numel (t)), expected(k+3) = x; endif
  endfor
  for solver = {'rk4', 'ode45'}
    opts = struct ('solver', solver{1}, 'maxstep', .005);
    r = ob_run (loop, t, opts);
    assert (ob_scope_data (r, 12)(:)', expected, 1e-8);
    a = ob_accelerate (loop, t, opts);
    assert (ob_scope_data (a, 12)(:)', expected, 1e-8);
  endfor
  % Integrating plant, nonzero initial estimate, delayed first hit, D != 0.
  % With u = 1, -2, 3 over the first .25 s the forced response is
  % .08 - 2*.08 + 3*.09 = .19. Corrections at .05 and .25 use only
  % the measurements at those instants, including the feedthrough term.
  obs = ob_luenberger_observer (0, 1, 1, .5, .25, 2, [.2 .05], 'stacked', 'track-input');
  obs.inputs = {ob_input_signal([0 .08 .16 .27], [1 4; -2 9; 3 5; 0 0], [2 1])};
  t = [0 .04 .05 .21 .25 .33 .45];
  first = 2 + .05;
  second = 2 + .19 + .25*(4-first-.5);
  third = second + .06 + .25*(5-second-1.5);
  expected = [2 2 first first second second third];
  for solver = {'rk4', 'ode45'}
    opts = struct ('solver', solver{1}, 'maxstep', .005);
    r = ob_run (obs, t, opts);
    assert (cell2mat (r.values(:,end))', expected, 1e-8);
    a = ob_accelerate (obs, t, opts);
    assert (cell2mat (a.values(:,end))', expected, 1e-8);
  endfor
  % Two coupled states. The second innovation corrects the estimate at .2.
  A = [-2 -1; 1 0];
  obs = ob_luenberger_observer (A, [1;0], [0 1], 0, [.1;.2], [], [.1 0], 'split', 'track-input');
  obs.inputs = {ob_input_signal([0 .03], [0; 1]), ob_input_signal(0, 0)};
  t = [0 .07 .1 .13 .2];
  M = [A [1;0]; 0 0 0];
  z = expm (.07*M)(1:2,3);
  last = expm (.17*M)(1:2,3) - [.1;.2]*z(2);
  expected = [zeros(2,2), z, z, last];
  for solver = {'rk4', 'ode45'}
    opts = struct ('solver', solver{1}, 'maxstep', .005);
    r = ob_run (obs, t, opts);
    a = ob_accelerate (obs, t, opts);
    assert ([r.values{:,end}], expected, 1e-8);
    assert ([a.values{:,end}], expected, 1e-8);
  endfor
  fail ("ob_luenberger_observer(0,1,1,0,.1,[],[0 0],'split','track-input')", 'positive period');
  fail ("ob_luenberger_observer(0,1,1,0,.1,[],[.1 0],'split','other')", 'prediction');
  disp ('Observer tracking passed for asynchronous actuator updates');
endfunction
