function test_ob_solvers ()
  test_path_cleanup = ob_test_setup ();
  tight = struct ("solver", "ode45", "reltol", 1e-9, "abstol", 1e-11, "maxstep", 0.2);
  times = [0 0.5 4 10];
  result = ob_run (ob_oscillator (), times, tight);
  actual = cell2mat (result.values(:, 4));
  assert (max (abs (actual - cos (times(:)))) < 1e-7);
  assert (isequal (result.t, times(:)));
  assert (result.integration_steps > numel (times) - 1);
  assert (strcmp (result.solver, "ode45"));

  stiff = ob_example ();
  stiff.blocks(1).type = "Integrator"; stiff.blocks(1).value = 1;
  stiff.blocks(2).value = -1000;
  stiff.edges = [1 2; 2 1; 1 3];
  if (! ob_ode15s_available ())
    % Octave without SUNDIALS IDA: ode15s cases cannot run, and ob_run must
    % say why by identifier rather than with __ode15__'s raw error.
    try
      ob_run (stiff, [0 0.1], struct ("solver", "ode15s"));
      error ("test_ob_solvers: ode15s ran although SUNDIALS IDA is unavailable");
    catch err
      assert (strcmp (err.identifier, "ob_run:ode15sUnavailable"), err.message);
    end_try_catch
  endif
  result = ob_run (stiff, [0 0.01 0.1], struct ("solver", "ode15s"));
  assert (abs (result.values{2, 3} - exp (-10)) < 1e-8);
  assert (abs (result.values{end, 3}) < 1e-8);

  % Adaptive ode23 (Bogacki-Shampine 2(3)) accuracy and zero crossings.
  tight23 = struct ("solver", "ode23", "reltol", 1e-8, "abstol", 1e-10, "maxstep", 0.2);
  res23 = ob_run (ob_oscillator (), times, tight23);
  actual23 = cell2mat (res23.values(:, 4));
  assert (max (abs (actual23 - cos (times(:)))) < 1e-6);
  assert (isequal (res23.t, times(:)));
  assert (res23.integration_steps > numel (times) - 1);
  assert (strcmp (res23.solver, "ode23"));
  zc23 = ob_run (ob_zero_crossing_example (), 0:0.5:2, struct ("solver", "ode23", "zero_crossings", true));
  assert (! isempty (zc23.events));
  assert (abs (zc23.events(1).time - 0.35) < 1e-9);
  assert (abs (ob_scope_data (zc23, 6)(end) - 4.25) < 1e-9);

  for solver = {"ode45", "ode23", "ode15s"}
    options = struct ("solver", solver{1});
    matrix = ob_example ();
    matrix.blocks(1).type = "Constant"; matrix.blocks(1).value = [1 2; 3 4];
    matrix.blocks(2).type = "Integrator"; matrix.blocks(2).value = zeros (2);
    result = ob_run (matrix, [0 1], options);
    assert (isequal (size (result.values{end, 3}), [2 2]));
    assert (max (abs (result.values{end, 3}(:) - [1; 3; 2; 4])) < 1e-6);

    step = ob_example ();
    step.blocks(1).type = "Step"; step.blocks(1).value = [0.35 0 1];
    step.blocks(2).type = "Integrator"; step.blocks(2).value = 0;
    result = ob_run (step, [0 0.3 0.6 1], options);
    assert (max (abs (cell2mat (result.values(:, 3))' - [0 0 0.25 0.65])) < 1e-6);
    step.blocks(1).value = [1 0 1];
    result = ob_run (step, 0:2, options);
    assert (max (abs (cell2mat (result.values(:, 3))' - [0 0 1])) < 1e-6);

    % Unit Delay updates at output ticks, never at adaptive internal stages.
    mixed = ob_oscillator ();
    mixed.blocks(1).type = "Constant"; mixed.blocks(1).value = 1;
    mixed.blocks(2).type = "Unit Delay"; mixed.blocks(2).value = 0;
    mixed.blocks(3).type = "Integrator"; mixed.blocks(3).value = 0;
    mixed.edges = [1 2; 2 3; 3 4];
    result = ob_run (mixed, 0:3, options);
    assert (max (abs (cell2mat (result.values(:, 4))' - [0 0 1 2])) < 1e-6);
  endfor

  % Fixed-step ode1 (Euler), ode2 (Heun), ode3 (Bogacki-Shampine), rk4, and ode5.
  decay = ob_example ();
  decay.blocks(1).type = "Integrator"; decay.blocks(1).value = 1;
  decay.blocks(2).value = -1;
  decay.edges = [1 2; 2 1; 1 3];
  h = 0.2;
  exact_single = struct ("ode1", 1 - h, ...
                         "ode2", 1 - h + h^2 / 2, ...
                         "ode3", 1 - h + h^2 / 2 - h^3 / 6, ...
                         "rk4",  1 - h + h^2 / 2 - h^3 / 6 + h^4 / 24, ...
                         "ode5", 1 - h + h^2 / 2 - h^3 / 6 + h^4 / 24 - h^5 / 120 + h^6 / 600);
  expected_order = struct ("ode1", 1, "ode2", 2, "ode3", 3, "rk4", 4, "ode5", 5);
  for solver = {"ode1", "ode2", "ode3", "rk4", "ode5"}
    name = solver{1};
    opt = struct ("solver", name);
    one = ob_run (decay, [0 h], opt);
    assert (strcmp (one.solver, name));
    assert (one.integration_steps == 1);
    assert (abs (one.values{end, 3} - exact_single.(name)) < 1e-14);

    % Empirical convergence order on y' = -y over [0, 2].
    r1 = ob_run (decay, 0:0.1:2, opt);
    r2 = ob_run (decay, 0:0.05:2, opt);
    e1 = abs (r1.values{end, 3} - exp (-2));
    e2 = abs (r2.values{end, 3} - exp (-2));
    order = log2 (e1 / e2);
    p = expected_order.(name);
    assert (order > p - 0.15 && order < p + 0.15, ...
            sprintf ("%s convergence order %.3f outside [%.2f, %.2f]", name, order, p - 0.15, p + 0.15));

    % Finite maxstep splits fixed-step intervals identically to a finer grid.
    sub = ob_run (decay, [0 0.2], struct ("solver", name, "maxstep", 0.05));
    fine = ob_run (decay, 0:0.05:0.2, opt);
    assert (sub.integration_steps == 4);
    assert (abs (sub.values{end, 3} - fine.values{end, 3}) < 1e-14);

    % Matrix states, Step discontinuity boundaries, and Unit Delay multirate.
    matrix = ob_example ();
    matrix.blocks(1).type = "Constant"; matrix.blocks(1).value = [1 2; 3 4];
    matrix.blocks(2).type = "Integrator"; matrix.blocks(2).value = zeros (2);
    result = ob_run (matrix, [0 1], opt);
    assert (isequal (size (result.values{end, 3}), [2 2]));
    assert (max (abs (result.values{end, 3}(:) - [1; 3; 2; 4])) < 1e-14);

    step = ob_example ();
    step.blocks(1).type = "Step"; step.blocks(1).value = [0.35 0 1];
    step.blocks(2).type = "Integrator"; step.blocks(2).value = 0;
    result = ob_run (step, [0 0.3 0.6 1], opt);
    assert (max (abs (cell2mat (result.values(:, 3))' - [0 0 0.25 0.65])) < 1e-14);

    mixed = ob_oscillator ();
    mixed.blocks(1).type = "Constant"; mixed.blocks(1).value = 1;
    mixed.blocks(2).type = "Unit Delay"; mixed.blocks(2).value = 0;
    mixed.blocks(3).type = "Integrator"; mixed.blocks(3).value = 0;
    mixed.edges = [1 2; 2 3; 3 4];
    result = ob_run (mixed, 0:3, opt);
    assert (max (abs (cell2mat (result.values(:, 4))' - [0 0 1 2])) < 1e-14);

    % Zero-crossing localization on fixed-step flow segments.
    zc = ob_run (ob_zero_crossing_example (), 0:0.5:2, struct ("solver", name, "zero_crossings", true));
    assert (! isempty (zc.events));
    assert (abs (zc.events(1).time - 0.35) < 1e-9);
    assert (abs (ob_scope_data (zc, 6)(end) - 4.25) < 1e-9);
  endfor

  invalid = ob_example ();
  invalid.blocks(1).type = "Constant"; invalid.blocks(1).value = [1; 2];
  invalid.blocks(2).type = "Integrator"; invalid.blocks(2).value = 0;
  assert_error (@() ob_run (invalid, 0:1, tight), "match its state shape");
  assert_error (@() ob_solver_options (struct ("solver", "unknown")), "solver must be");
  assert_error (@() ob_solver_options (struct ("reltol", 0)), "reltol must be");
  assert_error (@() ob_solver_options (struct ("maxstep", NaN)), "maxstep must be");
  assert_error (@() ob_solver_options (struct ("abstol", [1 2])), "abstol must be");
  assert_error (@() ob_solver_options (struct ("typo", 1)), "unknown option");
  disp ("Octave Blocks adaptive solver tests passed");
endfunction

function assert_error (callback, fragment)
  caught = false;
  try
    callback ();
  catch err
    caught = ! isempty (strfind (err.message, fragment));
  end_try_catch
  assert (caught);
endfunction
