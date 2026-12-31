function test_ob_continuous_observer ()
  % MATLAB R2026b ode45, RelTol 1e-12 and AbsTol 1e-14. Integrate
  % [x;P(:)] using L=(P*C'+S)/V and P'=A*P+P*A'+W-L*V*L'.
  % The reference uses the full quadratic product at every stage.
  t = [0 .07 .2 .55 1 2];
  expected = [
    1 -.5 2 .4 .4 1
    1.179260244306066 -.4008495626780919 1.500060472491416 .3408793167878862 .3408793167878862 .846582145708635
    1.333955330903194 -.2524040979076344 .96690221838153 .2612649240175867 .2612649240175867 .6389720988547268
    1.366507815249448 .02807866649453687 .4017931795500214 .1465843137282104 .1465843137282104 .3354401322133766
    1.227944387014051 .2790749012081856 .1829035630975965 .08476605482031492 .08476605482031492 .1672882903547356
    .9843523498088642 .6594631341106475 .08036814304686124 .04189138522362189 .04189138522362189 .04816112147592007];
  d = struct ('P0', [2 .4;.4 1], 'Q', .6, 'R', [1 .3;.3 .7], ...
              'G', [.5;.2], 'H', [.1;-.2], 'N', [.1 -.03]);
  A = [-.9 .1;0 -.7]; C = [1 .2;-.3 1];
  [m, L, P, Mx] = ob_luenberger_observer (A, [.1;.3], C, [.2;-.1], d, [1;-.5]);
  assert (P, d.P0);
  assert (isempty (Mx));
  V = d.R + d.H*d.Q*d.H' + d.H*d.N + d.N'*d.H';
  assert (L*V, P*C'+d.G*(d.Q*d.H'+d.N), 1e-12);
  m.inputs = {ob_input_signal(0, [2 3 -1], [3 1])};
  ob_check_diagram (m);
  cov = find (strcmp ({m.blocks.name}, 'Error covariance'));
  for solver = {'rk4','ode45'}
    opts = struct ('solver', solver{1}, 'maxstep', .005);
    for run = {@ob_run, @ob_accelerate}
      r = run{1} (m, t, opts);
      for k = 1:numel (t)
        assert ([r.values{k,end}; r.values{k,cov}(:)], expected(k,:)', 1e-8);
      endfor
    endfor
  endfor
  % For P'=1-P^2, x'=P*(1-x), both initial conditions zero.
  m = ob_luenberger_observer (0, 1, 1, 0, struct ('P0',0,'Q',1,'R',1), [], [0 0], 'split');
  m.inputs = {ob_input_signal(0,0), ob_input_signal(0,1)};
  for run = {@ob_run, @ob_accelerate}
    r = run{1} (m, t, struct ('solver','ode45','maxstep',.02));
    assert (cell2mat (r.values(:,end))', 1-sech(t), 1e-9);
  endfor
  disp ('Continuous observer state and covariance passed');
endfunction
