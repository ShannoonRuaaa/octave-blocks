function test_ob_motor_load ()
  % Piecewise exact response with an off-grid load reversal and nonzero x0.
  t = [0 .07 .25 .5 1];
  x0 = [.2; -.3];
  args = {2, .5, .02, .08, .04, .03, x0};
  A = [-4 -.06; 2 -4];
  loaded = [A [6; -1]; 0 0 0];
  assisted = [A [6; .5]; 0 0 0];
  at_jump = expm (loaded * .17) * [x0; 1];
  expected = arrayfun (@(s) (expm (loaded*s)*[x0;1])(2), t);
  for k = find (t > .17)
    expected(k) = (expm (assisted*(t(k)-.17))*at_jump)(2);
  endfor
  for mode = {'split', 'stacked'}
    m = ob_dc_motor (args{:}, mode{1});
    if (strcmp (mode{1}, 'split'))
      m.inputs = {ob_input_signal(0, 3), ob_input_signal([0 .17], [.02; -.01])};
    else
      m.inputs = {ob_input_signal([0 .17], [3 .02; 3 -.01], [2 1])};
    endif
    ob_check_diagram (m);
    for solver = {'rk4', 'ode45'}
      opts = struct ('solver', solver{1}, 'maxstep', .004);
      r = ob_run (m, t, opts);
      assert (cell2mat (r.values(:,end))', expected, 1e-8);
      a = ob_accelerate (m, t, opts);
      assert (cell2mat (a.values(:,end))', expected, 1e-8);
    endfor
  endfor
  assert (isequaln (ob_dc_motor (args{:}), ob_dc_motor (args{:}, 'voltage')));
  fail ("ob_dc_motor (args{:}, 'invalid')", 'Choose voltage');
  m.inputs = {ob_input_signal(0, 3)};
  fail ("ob_check_diagram (m)", 'shape|size|width|dimension');
  disp ('DC motor load reversal passed with RK4, ode45 and compiled C');
endfunction
