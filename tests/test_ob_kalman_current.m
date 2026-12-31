function test_ob_kalman_current ()
  if (! exist ('kalman', 'file')), pkg load control; endif
  noise = struct ('Q', .875, 'R', 1, 'type', 'current');
  [obs, L, P, Mx] = ob_luenberger_observer (.5, .2, 1, .5, noise, 2, [.1 .05]);
  assert ([L P Mx], [.25 1 .5], 1e-12);
  % The first hit corrects x0. The change at .08 waits for the .15 hit.
  obs.inputs = {ob_input_signal([0 .08], [1 2; 1 3], [2 1])};
  t = [0 .04 .05 .08 .14 .15 .25];
  expected = [2 2 1.75 1.75 1.75 1.7875 1.796875];
  check_output (obs, t, expected, struct ());

  % Two sensors with different variances and independent state dynamics.
  multi = struct ('Q', diag([.875 .8125]), 'R', diag([1 3]), 'type', 'current');
  [obs, ~, ~, Mx] = ob_luenberger_observer (.5*eye(2), [1;0], eye(2), ...
                                           zeros(2,1), multi, [], [.1 0], 'split');
  assert (Mx, diag ([.5 .25]), 1e-12);
  obs.inputs = {ob_input_signal(0, 0), ob_input_signal(0, [2 4], [2 1])};
  r = ob_run (obs, [0 .05 .1]);
  a = ob_accelerate (obs, [0 .05 .1]);
  assert ([r.values{:,end}], [1 1 1.25;1 1 1.375], 1e-10);
  assert ([a.values{:,end}], [1 1 1.25;1 1 1.375], 1e-10);

  % Off-grid command change, sampled output and continuous forced response.
  A = log(.5)/.1;
  obs = ob_luenberger_observer (A, -A, 1, 0, noise, [], [.1 0], 'split', 'track-input');
  obs.inputs = {ob_input_signal([0 .05], [0;1]), ob_input_signal(0, 1)};
  prior = .25 + 1 - sqrt (.5);
  for solver = {'rk4', 'ode45'}
    opts = struct ('solver', solver{1}, 'maxstep', .002);
    check_output (obs, [0 .05 .1 .17], [.5 .5 (1+prior)/2 (1+prior)/2], opts);
  endfor

  % MATLAB R2026b calculation from the discrete Riccati reference in
  % test_ob_kalman_design: P*C'/(C*P*C'+.864), including H and N.
  d = struct ('Q', .6, 'R', .8, 'G', [.3;.7], 'H', .2, 'N', .1, 'type', 'current');
  [~, ~, ~, Mx] = ob_luenberger_observer ([.8 .1;0 .7], [1;0], [1 -.5], 0, d, [], [.1 0]);
  assert (Mx, [.094501164639987534; .054185700919234928], 1e-11);
  fail ("ob_luenberger_observer(-1,1,1,0,noise)", 'positive sample period');
  noise.type = 'invalid';
  fail ("ob_luenberger_observer(.5,.2,1,0,noise,[],[.1 0])", 'current or delayed');
  noise.type = 'delayed';
  [old, ~, ~, Mx] = ob_luenberger_observer (.5, .2, 1, 0, noise, [], [.1 0]);
  assert (isempty (Mx));
  assert (isequaln (old, ob_luenberger_observer (.5, .2, 1, 0, rmfield(noise,'type'), [], [.1 0])));
  disp ('Current Kalman estimates passed for sampled and tracked inputs');
endfunction

function check_output (model, t, expected, opts)
  r = ob_run (model, t, opts);
  a = ob_accelerate (model, t, opts);
  assert (cell2mat (r.values(:,end))', expected, 1e-8);
  assert (cell2mat (a.values(:,end))', expected, 1e-8);
endfunction
