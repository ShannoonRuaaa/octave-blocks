function test_ob_recursive_observer ()
  % MATLAB R2026b batch update (ordinary matrix operations, no toolbox).
  % Z=C*P*C'+V, M=P*C'/Z, L=(A*P*C'+S)/Z, v=y-C*x-D*u.
  % Columns: prior x and x+M*v. Advance with x=A*x+B*u+L*v and
  % P=A*P*A'+G*Q*G'-L*Z*L', S=G*(Q*H'+N), V=[H I]*[Q N;N' R]*[H I]'.
  reference = [
    1 -.5 2.123316248168946 -.2477919380334828
    2.134565543557821 .4458896889802092 2.328139265308122 .3842445389853562
    2.425790506376627 .9057874627700616 2.494262895626724 .8459943112555155
    2.65078441668173 1.240735369675711 2.665286331053131 1.197600445630294
    2.855148776469335 1.492972725524601 2.83103660922401 1.457392280532859
    3.035373076772014 1.676854956539849 2.977901754672641 1.640979393725383];
  A = [.9 .1;0 .7]; B = [.1;.3]; C = [1 .2;-.3 1]; D = [.2;-.1];
  noise = struct ('P0', [2 .4;.4 1], 'Q', .6, 'R', [1 .3;.3 .7], ...
                  'G', [.5;.2], 'H', [.1;-.2], 'N', [.1 -.03]);
  x0 = [1;-.5];
  t = [0 .03 .08 .13 .23 .33 .43 .53];
  for current = 0:1
    if (current), noise.type = 'current'; endif
    [model, L, P, Mx] = ob_luenberger_observer (A, B, C, D, noise, x0, [.1 .03], 'split');
    assert (P, noise.P0);
    innovation = [3;-1] - C*x0 - D*2;
    assert (A*x0 + B*2 + L*innovation, reference(2,1:2)', 1e-12);
    if (current)
      assert (x0 + Mx*innovation, reference(1,3:4)', 1e-12);
    else
      assert (isempty (Mx));
    endif
    model.inputs = {ob_input_signal(0, 2), ob_input_signal(0, [3 -1], [2 1])};
    ob_check_diagram (model);
    expected = [x0 reference([1 1 2:6],(1:2)+2*current)'];
    check_runs (model, t, struct (), expected);
  endfor
  % Integrator driven by a pulse starting halfway through the first
  % interval. First innovation gain is zero, then 1/2 and 3/5.
  d = struct ('P0', 0, 'Q', 1, 'R', 1, 'type', 'current');
  model = ob_luenberger_observer (0, 1, 1, 0, d, [], [.2 0], 'stacked', 'track-input');
  model.inputs = {ob_input_signal([0 .1 .2], [0 1; 2 1; 0 1], [2 1])};
  for solver = {'rk4', 'ode45'}
    opts = struct ('solver', solver{1}, 'maxstep', .005);
    check_runs (model, [0 .15 .2 .35 .4], opts, [0 0 .6 .6 .84]);
  endfor
  fail ("ob_luenberger_observer(0,1,1,0,d)", 'positive sample period');
  d.P0 = -1;
  fail ("ob_luenberger_observer(0,1,1,0,d,[],[.1 0])", 'semidefinite');
  disp ('Recursive Kalman covariance and sampled state estimates passed');
endfunction

function check_runs (model, t, opts, expected)
  r = ob_run (model, t, opts);
  a = ob_accelerate (model, t, opts);
  assert ([r.values{:,end}], expected, 1e-9);
  assert ([a.values{:,end}], expected, 1e-9);
endfunction
