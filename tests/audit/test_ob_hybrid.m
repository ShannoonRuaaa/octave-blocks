function test_ob_hybrid ()
  % Check continuous subsystems against independent step responses.
  t = [0 .1 .25 .5 1];
  assert (response (ob_rc (1, 1), 1, t), 1-exp(-t), 1e-9);
  assert (response (ob_rlc (2, 1, 1), 1, t), 1-(1+t).*exp(-t), 1e-9);
  motor = [-2 -.02 2; 1 -10 0; 0 0 0];
  exact = arrayfun (@(s) expm(motor*s)(2,3), t);
  assert (response (ob_dc_motor (), 1, t), exact, 1e-8);

  obs = ob_luenberger_observer (-1, 2, 1, .5, 3);
  assert (response (obs, [2;4], t), 13/4*(1-exp(-4*t)), 1e-8);
  predictor = ob_luenberger_observer (.75, .25, 1, 0, .25, [], [.1 0]);
  assert (response (predictor, [1;1], [0 .09 .1 .2]), [0 0 .5 .75], 1e-12);
  obs.inputs = {ob_input_signal([0 1], [1;1])};
  reject (@() ob_check_diagram (obs), 'octave_blocks:PortShape');
  reject (@() ob_run (obs, t), 'octave_blocks:PortShape');

  % Sensor reads the exact RC solution before the actuator samples it.
  for offset = [0 .05]
    m = ob_hybrid_loop (ob_rc (1, 1), 2, [.1 0; .2 offset]);
    x = y = u = 0;
    expected = zeros (21, 3);
    for k = 0:20
      x = u + (x-u)*exp(-.05);
      if (mod (k, 2) == 0), y = x; endif
      if (mod (k, 4) == round (offset/.05)), u = 2*(1-y); endif
      expected(k+1,:) = [x y u];
    endfor
    for solver = {'rk4', 'ode45'}
      idx = [1 4 6 14 21];
      r = ob_run (m, (idx-1)*.05, struct ('solver', solver{1}, 'maxstep', .01));
      assert (cell2mat (r.values(:,8:10)), expected(idx,:), 1e-8);
    endfor
  endfor

  pid = ob_pid_controller (1, .2, .01, 10, struct ('domain','discrete','Ts',.1));
  m = ob_hybrid_loop (ob_rc (1, 1), pid, [.05 0; .2 .05]);
  r = ob_run (m, [0 .05 .12 .24 .25 .4]);
  assert (r.values{1,10}, 0);
  assert (r.values{2,10} > 0 && r.values{2,10} == r.values{4,10});
  assert (r.values{5,10} != r.values{4,10});
  file = [tempname() '.mat'];
  unwind_protect
    ob_save_model (file, m, [0 .4 .01]);
    restored = ob_load_model (file);
    replay = ob_run (restored, r.t);
    assert (replay.values(:,8:10), r.values(:,8:10));
  unwind_protect_cleanup
    if (exist (file, 'file')), unlink (file); endif
  end_unwind_protect

  plant = ob_state_space (-eye(2), eye(2), eye(2), zeros(2));
  rates = [.1 0; .2 0];
  v = ob_hybrid_loop (plant, eye(2), rates, [1;2], [0;0]);
  r = ob_run (v, [0 .1], struct ('maxstep', .01));
  assert (r.values{end,8}, [1;2]*(1-exp(-.1)), 1e-9);
  v.blocks(4).value = 0;
  reject (@() ob_check_diagram (v), 'ob_codegen:InvalidShape');
  reject (@() ob_hybrid_loop (plant, [1 2], rates), 'octave_blocks:GainShape');
  direct = ob_state_space ([], zeros(0,1), zeros(1,0), 1);
  reject (@() ob_hybrid_loop (direct, 1, rates), 'ob_execution_order:AlgebraicLoop');
  reject (@() ob_hybrid_loop (plant, 1, [.1 .1; .2 0]), 'octave_blocks:InvalidClock');
  disp ('Hybrid feedback and control checks passed');
endfunction

function y = response (model, input, t)
  model.inputs = {ob_input_signal([0 1], repmat (input(:)', 2, 1), size (input))};
  ob_check_diagram (model);
  r = ob_run (model, t, struct ('maxstep', .005));
  y = cell2mat (r.values(:,end))';
endfunction

function reject (fn, id)
  try
    fn ();
  catch err
    assert (err.identifier, id);
    return;
  end_try_catch
  error ('Expected rejection with %s', id);
endfunction
