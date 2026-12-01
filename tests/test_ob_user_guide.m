function test_ob_user_guide ()
  % The tutorials of doc/USER_GUIDE.md run and produce the documented result.
  test_path_cleanup = ob_test_setup ();
  % First model from a script: the first-order lag of ob_tutorial,
  % x(t) = 1 - exp(-t / tau) under RK4.
  [model, result] = ob_tutorial ();
  ob_validate_model (model, true);
  x = ob_scope_data (result, 6);
  assert (isequal (result.t(:)', 0:0.05:3));
  assert (max (abs (x - (1 - exp (-result.t / 0.5)))) < 1e-6);
  [unused, result] = ob_tutorial (2, 0:0.1:10);
  assert (max (abs (ob_scope_data (result, 6) - (1 - exp (-result.t / 2)))) < 1e-6);

  % The same model with the Simulink-style commands.
  here = fileparts (mfilename ('fullpath'));
  addpath (fullfile (fileparts (here), 'inst', 'simulink'));
  ob_simulink ('bdclose', 'all');
  unwind_protect
    new_system ('lag');
    add_block ('simulink/Sources/Step', 'lag/Input', 'Time', '0');
    add_block ('simulink/Math Operations/Sum', 'lag/Error', 'Inputs', '+-');
    add_block ('simulink/Math Operations/Gain', 'lag/K', 'Gain', '2');
    add_block ('simulink/Continuous/Integrator', 'lag/State');
    add_block ('simulink/Sinks/Out1', 'lag/Out1');
    add_line ('lag', 'Input/1', 'Error/1');  add_line ('lag', 'State/1', 'Error/2');
    add_line ('lag', 'Error/1', 'K/1');      add_line ('lag', 'K/1', 'State/1');
    add_line ('lag', 'State/1', 'Out1/1');
    out = sim ('lag', 'StopTime', '3', 'FixedStep', '0.05');
    assert (max (abs (out.yout - (1 - exp (-out.tout / 0.5)))) < 1e-6);
  unwind_protect_cleanup
    ob_simulink ('bdclose', 'all');
  end_unwind_protect
  disp ('Octave Blocks user guide tutorials passed');
endfunction
