function test_ob_observer_design ()
  % Verify the gains independently of the place implementation.
  if (! exist ('place', 'file')), pkg load control; endif
  A = [0 1; 0 0]; B = [0; 1]; C = [1 0]; D = .25;
  design = struct ('poles', [-2+1i -2-1i]);
  [obs, L] = ob_luenberger_observer (A, B, C, D, design, [1; 0], [0 0], 'split');
  assert (L, [4; 5], 1e-12);
  [manual, gain] = ob_luenberger_observer (A, B, C, D, L, [1; 0], [0 0], 'split');
  assert (gain, L);
  assert (isequaln (obs, manual));
  obs.inputs = {ob_input_signal(0, 2), ob_input_signal(0, 1)};
  t = [0 .07 .23 .5 1];
  M = [-4 1 2; -5 0 4.5; 0 0 0];
  expected = arrayfun (@(s) (expm(M*s)*[1;0;1])(1:2), t, 'uniformoutput', false);
  for solver = {'rk4', 'ode45'}
    opts = struct ('solver', solver{1}, 'maxstep', .005);
    r = ob_run (obs, t, opts);
    a = ob_accelerate (obs, t, opts);
    for k = 1:numel (t)
      assert (r.values{k,end}, expected{k}, 1e-8);
      assert (a.values{k,end}, expected{k}, 1e-8);
    endfor
  endfor
  [pred, L] = ob_luenberger_observer (.8, .2, 1, 0, struct ('poles', .3), [], [.1 0]);
  assert (L, .5, 1e-12);
  pred.inputs = {ob_input_signal(0, [1 1], [2 1])};
  r = ob_run (pred, [0 .1 .2 .3]);
  assert (cell2mat (r.values(:,end)), [0; .7; .91; .973], 1e-12);
  a = ob_accelerate (pred, [0 .1 .2 .3]);
  assert (cell2mat (a.values(:,end)), [0; .7; .91; .973], 1e-12);
  [~, L] = ob_luenberger_observer (A, B, eye(2), zeros(2,1), struct ('poles', [-3 -1]));
  assert (sort (eig (A-L)), [-3; -1], 1e-10);
  fail ("ob_luenberger_observer(A,B,C,D,struct('poles',[1i 2]))", 'conjugate');
  fail ("ob_luenberger_observer(A,B,C,D,struct('poles',1))");
  fail ("ob_luenberger_observer(eye(2),B,C,D,design)");
  disp ('Observer pole placement passed for continuous, discrete and multi-output systems');
endfunction
