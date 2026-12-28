function test_ob_hybrid_inputs ()
  plant = ob_rc (1, 1);
  rates = [.1 0; .2 0];
  d = struct ('P0',1,'Q',1,'R',1,'alternate',struct('Q',1,'R',3));
  obs = ob_luenberger_observer (1, 0, 1, 0, d, 1, [.2 0], 'split');
  target = ob_input_signal ([0 .15 .4], [2;3;4]);
  blend = ob_input_signal ([0 .17], [0;1]);
  m = ob_hybrid_loop (plant, 1, rates, target, 0, obs, blend);
  % The initial command is 1. The RC voltage at .2 is 1-exp(-.2).
  % Predictor gains are 1/2, then 1.5/(1.5+3) at the next hit.
  last = .5 + (1-exp(-.2)-.5)/3;
  t = [0 .18 .2 .39 .4];
  for run = {@ob_run, @ob_accelerate}
    r = run{1} (m, t, struct ('solver','ode45','maxstep',.01));
    assert ([r.values{:,12}], [1 1 .5 .5 last], 1e-9);
    assert ([r.values{:,10}], [1 1 2.5 2.5 4-last], 1e-9);
  endfor
  fixed = ob_hybrid_loop (plant, 1, rates, 2, 0, obs, blend);
  assert (fixed.inputs, {blend});
  r = ob_run (fixed, t, struct ('maxstep',.01));
  assert (r.values{end,12}, last, 1e-9);
  % A two-channel ramp without an observer. At .2 the actuator reads
  % the midpoint and subtracts the response to the initial command.
  pair = ob_state_space (-eye(2), eye(2), eye(2), zeros(2));
  ramp = ob_input_signal ([0 .4], [1 2; 3 0], [2 1], 'linear');
  v = ob_hybrid_loop (pair, eye(2), rates, ramp, [0;0]);
  file = [tempname() '.mat'];
  unwind_protect
    ob_save_model (file, v, [0 .4 .01]);
    restored = ob_load_model (file);
    for run = {@ob_run, @ob_accelerate}
      r = run{1} (restored, [0 .2], struct ('maxstep',.01));
      assert (r.values{end,10}, [2;1]-[1;2]*(1-exp(-.2)), 1e-9);
    endfor
  unwind_protect_cleanup
    if (exist (file, 'file')), unlink (file); endif
  end_unwind_protect
  fail ("ob_hybrid_loop(plant,1,rates,target,0,obs)", 'split observer');
  fail ("ob_hybrid_loop(plant,1,rates,target,0,[],blend)", 'requires');
  row = ob_input_signal (0,[1 2]);
  fail ("ob_hybrid_loop(plant,1,rates,row)", 'columns');
  fail ("ob_hybrid_loop(plant,1,rates,target,0,obs,row)", 'scalar');
  disp ('Hybrid reference and noise inputs passed');
endfunction
