function test_ob_kalman_design ()
  if (! exist ('kalman', 'file')), pkg load control; endif
  % Independent MATLAB R2026b references, no Control System Toolbox.
  % W=G*Q*G', V=R+H*Q*H'+H*N+N'*H', S=G*(Q*H'+N).
  % Continuous: integrate P'=A*P+P*A'+W-(P*C'+S)*(C*P+S')/V
  % from P=0 to 50 with ode45 (RelTol 1e-12, AbsTol 1e-14).
  % Discrete: 500 iterations from P=0 of P=A*P*A'+W-L*(C*P*C'+V)*L'
  % with L=(A*P*C'+S)/(C*P*C'+V).
  noise = struct ('Q', .6, 'R', .8, 'G', [.3;.7], 'H', .2, 'N', .1);
  B = [1;0]; C = [1 -.5];
  [~, L, P] = ob_luenberger_observer ([-1 .1;0 -.7], B, C, 0, noise);
  assert (L, [.0682415479040972; .15833921789347377], 1e-11);
  assert (P, [.032995094868125373 .080068794957970771; ...
              .080068794957970771 .19452742139601883], 1e-11);
  [~, L, P] = ob_luenberger_observer ([.8 .1;0 .7], B, C, 0, noise, [], [.1 0]);
  assert (L, [.1522591444706908; .2041558235326115], 1e-11);
  assert (P, [.23784000571259967 .30057871577684686; ...
              .30057871577684686 .50075669604193918], 1e-11);

  % Two independent measured states. Each scalar Riccati solution is one.
  [~, L, P] = ob_luenberger_observer (diag([-1 -2]), B, eye(2), zeros(2,1), ...
                                     struct ('Q', diag([3 5]), 'R', eye(2)));
  assert (P, eye (2), 1e-12);
  assert (L, eye (2), 1e-12);
  [obs, L, P] = ob_luenberger_observer (-1, 1, 1, .5, struct ('Q',3,'R',1), ...
                                        [], [0 0], 'split');
  obs.inputs = {ob_input_signal(0,2), ob_input_signal(0,3)};
  t = [0 .1 .2 .5 1];
  for solver = {'rk4', 'ode45'}
    opts = struct ('solver', solver{1}, 'maxstep', .005);
    r = ob_run (obs, t, opts);
    a = ob_accelerate (obs, t, opts);
    assert (cell2mat (r.values(:,end))', 2*(1-exp(-2*t)), 1e-8);
    assert (cell2mat (a.values(:,end))', 2*(1-exp(-2*t)), 1e-8);
  endfor

  % A=.5, P=1, predictor gain=.25 (current-state gain would be .5).
  noise = struct ('Q', .875, 'R', 1);
  [pred, L, P] = ob_luenberger_observer (.5, .2, 1, 0, noise, [], [.1 0]);
  assert (L, .25, 1e-12);
  assert (P, 1, 1e-12);
  pred.inputs = {ob_input_signal(0, [1 1], [2 1])};
  r = ob_run (pred, [0 .1 .2]);
  a = ob_accelerate (pred, [0 .1 .2]);
  assert (cell2mat (r.values(:,end)), [0; .45; .5625], 1e-12);
  assert (cell2mat (a.values(:,end)), [0; .45; .5625], 1e-12);
  [~, L, P] = ob_luenberger_observer (log(.5)/.1, 1, 1, 0, noise, [], ...
                                      [.1 0], 'split', 'track-input');
  assert (L, .25, 1e-12);
  assert (P, 1, 1e-12);
  [~, ~, P] = ob_luenberger_observer (-1, 1, 1, 0, 2);
  assert (isempty (P));
  build = @(d) ob_luenberger_observer (-1, 1, 1, 0, d);
  fail ("build(struct('Q',1,'R',1,'N',2))", 'semidefinite');
  fail ("build(struct('Q',1,'R',0))", 'positive definite');
  fail ("build(struct('Q',1,'R',1,'G',[1;2]))");
  fail ("build(struct('Q',1,'R',1,'other',1))", 'optional');
  disp ('Steady-state Kalman design and compiled observer responses passed');
endfunction
