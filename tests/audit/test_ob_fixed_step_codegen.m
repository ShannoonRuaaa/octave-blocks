function test_ob_fixed_step_codegen ()
  % Verify strict C99 codegen and MEX acceleration for ode1, ode2, ode3,
  % and ode5 across flat oscillators, Limited Integrators, Transport Delays,
  % enabled conditional subsystems, and continuous control events.
  solvers = {'ode1', 'ode2', 'ode3', 'ode5'};
  dir = tempname ();
  mkdir (dir);
  cleanup = onCleanup (@() remove_dir (dir));

  osc = ob_oscillator ();
  t = 0:0.1:1;
  cond = ob_enabled_continuous_example ();
  [ev, ev_opts] = ob_continuous_control_example ();

  % Flat Limited Integrator + Transport Delay model.
  lim = struct ('blocks', struct ( ...
    'type', {'Constant', 'Limited Integrator', 'Transport Delay', 'Scope'}, ...
    'value', {2, struct('initial', 0, 'lower', -1, 'upper', 1, 'reset', 'none'), [0.2 0], 0}, ...
    'name', {'U', 'Lim', 'TD', 'Out'}, ...
    'x', {0.1, 0.35, 0.6, 0.85}, 'y', {0.5, 0.5, 0.5, 0.5}), ...
    'edges', [1 1 2 1; 2 1 3 1; 3 1 4 1]);

  for k = 1:numel (solvers)
    s = solvers{k};
    opt = struct ('solver', s, 'fixed_step_codegen', true);

    % 1. Flat oscillator: strict C99 standalone + MEX vs ob_run.
    ref = ob_run (osc, t, opt);
    acc = ob_accelerate (osc, t, opt);
    assert (acc.accelerated && strcmp (acc.solver, s));
    assert (max (abs (ob_scope_data (acc, 3) - ob_scope_data (ref, 3))) < 1e-12);
    cfile = fullfile (dir, [s '_osc.c']);
    bin   = fullfile (dir, [s '_osc.bin']);
    oinfo = ob_codegen (osc, cfile, [0 1 0.1], opt, struct ('standalone', true));
    run_cmd (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE "%s" -lm -o "%s"', cfile, bin));
    out_csv = run_cmd (sprintf ('"%s"', bin));
    csv_lines = strsplit (strtrim (out_csv), char (10));
    csv = cell2mat (cellfun (@(ln) str2double (strsplit (ln, ',')), csv_lines(2:end)', 'uniformoutput', false));
    assert (max (abs (csv(:, 2 + oinfo.offsets(3)) - ob_scope_data (ref, 3))) < 1e-12);

    % 2. Limited Integrator + Transport Delay: MEX vs ob_run.
    lref = ob_run (lim, 0:0.1:1, opt);
    lacc = ob_accelerate (lim, 0:0.1:1, opt);
    assert (lacc.accelerated && strcmp (lacc.solver, s));
    assert (max (abs (ob_scope_data (lacc, 4) - ob_scope_data (lref, 4))) < 1e-12);

    % 3. Enabled continuous subsystem: strict C99 + MEX vs ob_run.
    cref = ob_run (cond, 0:0.5:3, opt);
    cacc = ob_accelerate (cond, 0:0.5:3, opt);
    assert (cacc.accelerated && strcmp (cacc.solver, s));
    assert (max (abs (ob_scope_data (cacc, 4) - ob_scope_data (cref, 4))) < 1e-12);
    cfile = fullfile (dir, [s '_cond.c']);
    bin   = fullfile (dir, [s '_cond.bin']);
    cinfo = ob_codegen (cond, cfile, [0 3 0.5], opt, struct ('standalone', true));
    run_cmd (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE "%s" -lm -o "%s"', cfile, bin));
    out_csv = run_cmd (sprintf ('"%s"', bin));
    csv_lines = strsplit (strtrim (out_csv), char (10));
    csv = cell2mat (cellfun (@(ln) str2double (strsplit (ln, ',')), csv_lines(2:end)', 'uniformoutput', false));
    assert (max (abs (csv(:, 2 + cinfo.offsets(4)) - ob_scope_data (cref, 4))) < 1e-12);

    % 4. Continuous control event model: strict C99 + MEX vs ob_run.
    eopt = ev_opts; eopt.fixed_step_codegen = true; eopt.solver = s; eopt.maxstep = 0.25;
    eref = ob_run (ev, [0 1], eopt);
    eacc = ob_accelerate (ev, [0 1], eopt);
    assert (eacc.accelerated && strcmp (eacc.solver, s));
    assert (max (abs (ob_scope_data (eacc, 6) - ob_scope_data (eref, 6))) < 1e-12);
    assert (max (abs ([eacc.events.time] - [eref.events.time])) < 1e-10);
  endfor
  check_command_solvers ();
  disp ('Fixed-step C99 codegen and acceleration (ode1, ode2, ode3, ode5) passed');
endfunction

function check_command_solvers ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  name = 'ob_fixed_decay';
  unwind_protect
    new_system (name);
    add_block ('simulink/Continuous/Integrator',[name '/X'],'InitialCondition','1');
    add_block ('simulink/Math Operations/Gain',[name '/Decay'],'Gain','-1');
    add_block ('simulink/Sinks/Out1',[name '/Y']);
    add_line (name,'X/1','Decay/1');
    add_line (name,'Decay/1','X/1');
    add_line (name,'X/1','Y/1');
    set_param (name,'StopTime','1','FixedStep','.2','SaveFormat','Array');
    % Recorded Simulink R2026b decay values from test_ob_solver_dispatch.
    expected = [.32768000000000003 .37073984319999986 .36773548430569447 ...
                .36787948667802495 .36773548430569447];
    methods = {'ode1','ode2','ode3','ode5','FixedStepAuto'};
    for k = 1:numel (methods)
      set_param (name,'Solver',methods{k});
      normal = sim (name);
      assert (abs (normal.yout(end)-expected(k)) < 1e-14);
      for mode = {'accelerator','rapid-accelerator'}
        fast = sim (name,'SimulationMode',mode{1});
        assert (fast.SimulationMetadata.Accelerated);
        assert (strcmp (fast.SimulationMetadata.ModelInfo.SolverInfo.Type,'Fixed-Step'));
        assert (isequal (fast.tout,normal.tout) && max (abs (fast.yout-normal.yout)) < 1e-13);
      endfor
    endfor
  unwind_protect_cleanup
    close_system (name,0);
    ob_simulink ('compatibility',previous);
  end_unwind_protect
endfunction

function out = run_cmd (cmd)
  [status, out] = system (cmd);
  assert (status == 0, sprintf ('command failed (%d): %s\n%s', status, cmd, out));
endfunction

function remove_dir (d)
  if (exist (d, 'dir'))
    confirm = confirm_recursive_rmdir (false);
    rmdir (d, 's');
    confirm_recursive_rmdir (confirm);
  endif
endfunction
