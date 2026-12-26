function test_ob_event_mesh_accelerator ()
  % Verify compiled adaptive ode45 and ode15s (SUNDIALS IDA) step logging
  % with zero_crossings=true: continuous enable/trigger controls, feedback
  % across crossings, and explicit clocks (including offset rounding).
  [m, opts] = ob_continuous_control_example ();
  for solver = {'ode45', 'ode15s'}
    o = opts;
    o.solver = solver{1};
    o.maxstep = 0.3;
    o.reltol = 1e-8;
    o.abstol = 1e-10;
    [r, info] = ob_accelerate (m, [0 1], o, 8, true);
    assert (r.accelerated && strcmp (r.compiled_mesh, solver{1}));
    assert (strcmp (info.exporter, 'typed'));
    assert (all (diff (r.t) > 0) && r.t(1) == 0 && r.t(end) == 1);
    assert (numel ([r.events.time]) == 2 && max (abs ([r.events.time] - [0.2 0.7])) < 1e-9);
    assert (min (abs (r.t - 0.2)) < 1e-9 && min (abs (r.t - 0.7)) < 1e-9);
    y = ob_scope_data (r, 6);
    expected = min (0.5, max (0, r.t - 0.2));
    assert (max (abs (y - expected)) < 1e-6);
    assert (numel (r.t) > 5);
    if (strcmp (solver{1}, 'ode45'))
      ref = ob_run (m, [0 0.2 0.7 1], o);
      assert (max (abs ([ref.events.time] - [r.events.time])) < 1e-9);
      assert (abs (y(end) - ob_scope_data (ref, 6)(end)) < 1e-9);
    endif
  endfor

  % Continuous rising trigger with feedback: x' = 1 before 0.375, x' = 2 after.
  check_trigger_feedback ('ode45');
  check_trigger_feedback ('ode15s');

  % Continuous enable control combined with an explicit offset discrete hold.
  check_enable_with_offset_clock ('ode45');
  check_enable_with_offset_clock ('ode15s');

  % Strict C99 standalone compilation check for adaptive event logging.
  tmp = [tempname(), '.c'];
  bin = [tempname(), '.bin'];
  cleanup = onCleanup (@() remove_files ({tmp, bin}));
  o = opts; o.solver = 'ode45'; o.maxstep = 0.3;
  ob_codegen (m, tmp, [0 1 0.25], o, struct ('standalone', true, 'count_steps', true, 'command_mesh', true));
  [status, out] = system (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE "%s" -lm -o "%s"', tmp, bin));
  assert (status == 0, sprintf ('strict C99 compile failed: %s', out));
  [status, csv] = system (sprintf ('"%s"', bin));
  assert (status == 0 && ! isempty (csv));

  disp ('Compiled adaptive event logging (ode45 & ode15s) passed');
endfunction

function check_trigger_feedback (solver)
  sub = struct ('blocks', struct ( ...
    'type', {'Inport', 'Outport'}, ...
    'value', {1, 1}, 'name', {'In1', 'Out1'}, ...
    'x', {0.2, 0.8}, 'y', {0.5, 0.5}), ...
    'edges', [1 1 2 1], ...
    'execution', struct ('mode', 'rising', 'states', 'held', 'outputs', 'held', ...
                         'initial_outputs', {{0}}, 'initial_control', 0, ...
                         'control', 'continuous'));
  m = struct ('blocks', struct ( ...
    'type', {'Constant', 'Integrator', 'Sum', 'Subsystem', 'Scope'}, ...
    'value', {1, -0.375, 1, sub, 0}, ...
    'name', {'One', 'X', 'Speed', 'Trig', 'Out'}, ...
    'x', {0.1, 0.4, 0.25, 0.6, 0.9}, 'y', {0.3, 0.3, 0.3, 0.5, 0.3}), ...
    'edges', [1 1 3 1; 4 1 3 2; 3 1 2 1; 1 1 4 1; 2 1 4 2; 2 1 5 1]);
  opts = struct ('solver', solver, 'zero_crossings', true, 'maxstep', 0.2, ...
                 'reltol', 1e-8, 'abstol', 1e-10);
  r = ob_accelerate (m, [0 1], opts, 8, true);
  assert (r.accelerated && strcmp (r.compiled_mesh, solver));
  assert (all (diff (r.t) > 0) && r.t(1) == 0 && r.t(end) == 1);
  assert (isscalar (r.events) && abs (r.events(1).time - 0.375) < 1e-9);
  x = ob_scope_data (r, 5);
  expected = -0.375 + r.t + max (0, r.t - 0.375);
  assert (max (abs (x - expected)) < 1e-6);
  if (strcmp (solver, 'ode45'))
    ref = ob_run (m, [0 0.375 1], opts);
    assert (abs (x(end) - ob_scope_data (ref, 5)(end)) < 1e-9);
  endif
endfunction

function check_enable_with_offset_clock (solver)
  sub = struct ('blocks', struct ( ...
    'type', {'Inport', 'Integrator', 'Outport'}, ...
    'value', {1, 0, 1}, 'name', {'In1', 'Int', 'Out1'}, ...
    'x', {0.2, 0.5, 0.8}, 'y', {0.5, 0.5, 0.5}), ...
    'edges', [1 1 2 1; 2 1 3 1], ...
    'execution', struct ('mode', 'enabled', 'states', 'held', 'outputs', 'held', ...
                         'initial_outputs', {{0}}, 'initial_control', 0, ...
                         'control', 'continuous'));
  % Enable signal is t - 0.25 (positive after 0.25). Hold samples at 0.1, 0.4, 0.7, 1.0.
  m = struct ('blocks', struct ( ...
    'type', {'Time', 'Constant', 'Sum', 'Rate Transition', 'Subsystem', 'Scope'}, ...
    'value', {0, -0.25, 1, 0, sub, 0}, ...
    'name', {'T', 'Bias', 'Gate', 'Hold', 'En', 'Out'}, ...
    'x', {0.1, 0.1, 0.3, 0.5, 0.6, 0.9}, 'y', {0.2, 0.5, 0.3, 0.7, 0.4, 0.4}), ...
    'edges', [1 1 3 1; 2 1 3 2; 1 1 4 1; 4 1 5 1; 3 1 5 2; 5 1 6 1], ...
    'sample_times', [0 0; 0 0; 0 0; 0.3 0.1; 0 0; 0 0]);
  opts = struct ('solver', solver, 'zero_crossings', true, 'maxstep', 0.2, ...
                 'reltol', 1e-8, 'abstol', 1e-10);
  r = ob_accelerate (m, [0 1], opts, 8, true);
  assert (r.accelerated && strcmp (r.compiled_mesh, solver));
  assert (r.t(end) == 1 && nnz (abs (r.t - 1) < 1e-14) == 1);
  assert (all (diff (r.t) > 0));
  assert (isscalar (r.events) && abs (r.events(1).time - 0.25) < 1e-9);
  % Hold is 0.1 on [0.25,0.4), 0.4 on [0.4,0.7), 0.7 on [0.7,1.0).
  y = ob_scope_data (r, 6);
  expected = 0.1 * max (0, min (r.t, 0.4) - 0.25) ...
           + 0.4 * max (0, min (r.t, 0.7) - 0.4) ...
           + 0.7 * max (0, min (r.t, 1.0) - 0.7);
  assert (max (abs (y - expected)) < 1e-6);
endfunction

function remove_files (paths)
  for p = paths
    if (exist (p{1}, 'file')), unlink (p{1}); endif
  endfor
endfunction
