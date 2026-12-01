function test_ob_ode45_agreement ()
  % Interpreted, exported C and accelerated ode45 agree on this Octave
  % version. The interpreter always runs ob_dormand_prince (Octave 11.3's
  % ode45 algorithm), so this holds whatever ode45 the installed Octave has;
  % doc/VALIDATION.md lists the versions it passed on. Needs only octave-cli,
  % mkoctfile and its C compiler, so it also runs on Octave builds without
  % SUNDIALS (no ode15s) and outside the PowerShell gate. Set
  % OB_SKIP_ACCELERATOR to skip the accelerated comparison.
  test_path_cleanup = ob_test_setup ();
  tolerance = 1e-9;   % the documented ode45 export tolerance (CODEGEN.md)
  compiler = strtrim (mkoctfile ('-p', 'CC'));
  folder = tempname (); mkdir (folder);
  accelerate = isempty (getenv ('OB_SKIP_ACCELERATOR'));
  worst = struct ('c', 0, 'accelerated', 0);
  unwind_protect
    for item = cases ()
      t = ob_time_grid (item.config(1), item.config(2), item.config(3));
      interpreted = ob_run (item.model, t, item.options);
      % Strict C99 standalone export, compiled and run.
      source = fullfile (folder, [item.name '.c']);
      binary = fullfile (folder, item.name);
      info = ob_codegen (item.model, source, item.config, item.options);
      [status, output] = system (sprintf ('"%s" -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE "%s" -lm -o "%s"', ...
                                          compiler, source, binary));
      assert (status == 0, '%s: C compilation failed:\n%s', item.name, output);
      csv = [binary '.csv'];
      [status, output] = system (sprintf ('"%s" > "%s"', binary, csv));
      assert (status == 0, '%s: compiled model failed:\n%s', item.name, output);
      actual = dlmread (csv, ',', 1, 0);
      expected = flat_table (interpreted, info);
      assert (isequal (size (actual), size (expected)), '%s: CSV shape mismatch', item.name);
      error_c = scaled (actual, expected);
      assert (error_c < tolerance, '%s: C/interpreted ode45 mismatch %.3g', item.name, error_c);
      worst.c = max (worst.c, error_c);
      if (accelerate)
        accelerated = ob_run (item.model, t, setfield (item.options, 'accelerate', true));
        error_a = scaled (flat_table (accelerated, info), expected);
        assert (error_a < tolerance, '%s: accelerated/interpreted ode45 mismatch %.3g', item.name, error_a);
        worst.accelerated = max (worst.accelerated, error_a);
      endif
    endfor
  unwind_protect_cleanup
    confirm = confirm_recursive_rmdir (false);
    rmdir (folder, 's');
    confirm_recursive_rmdir (confirm);
  end_unwind_protect
  if (accelerate), detail = sprintf ('accelerated %.3g', worst.accelerated);
  else detail = 'accelerated skipped (OB_SKIP_ACCELERATOR)'; endif
  printf ('ode45 agreement on Octave %s: %d models, worst scaled error C %.3g, %s\n', ...
          OCTAVE_VERSION, numel (cases ()), worst.c, detail);
endfunction

function table = flat_table (result, info)
  % Time, then every block's output elements in the generated CSV's order.
  table = result.t(:);
  for block = 1:numel (result.compiled_model.blocks)
    count = prod (info.shapes{block});
    if (count == 0), continue; endif
    traces = zeros (numel (result.t), count);
    for sample = 1:numel (result.t)
      traces(sample, :) = reshape (result.flat_values{sample, block}, 1, []);
    endfor
    table = [table traces];
  endfor
endfunction

function value = scaled (actual, expected)
  value = max (abs (actual(:) - expected(:)) ./ max (1, abs (expected(:))));
endfunction

function list = cases ()
  % Flat ode45 models: plain and with MaxStep, a Step between outputs,
  % explicit clocks, ten states, a Transport Delay and a Limited Integrator.
  B = @(type, value, name) struct ('type', type, 'value', value, 'name', name, 'x', 0, 'y', 0);
  tight = struct ('solver', 'ode45', 'reltol', 1e-10, 'abstol', 1e-12);
  list = struct ('name', {}, 'model', {}, 'config', {}, 'options', {});
  list(end+1) = struct ('name', 'oscillator', 'model', ob_oscillator (), 'config', [0 20 0.1], ...
                        'options', struct ('solver', 'ode45', 'reltol', 1e-8, 'abstol', 1e-10));
  list(end+1) = struct ('name', 'oscillator_maxstep', 'model', ob_oscillator (), 'config', [0 5 0.25], ...
                        'options', setfield (tight, 'maxstep', 0.05));
  step = ob_example ();
  step.blocks(1).type = 'Step'; step.blocks(1).value = [0.35 0 1];
  step.blocks(2).type = 'Integrator'; step.blocks(2).value = 0;
  list(end+1) = struct ('name', 'step_unaligned', 'model', step, 'config', [0 1 0.3], 'options', tight);
  list(end+1) = struct ('name', 'multirate', 'model', ob_multirate_example (), 'config', [0 3 0.1], ...
                        'options', tight);
  n = 10;
  A = -eye (n) + diag (0.5 * ones (n-1, 1), 1);
  linear.blocks = [B('Step', [1 0 1], 'Step') ...
                   B('Subsystem', ob_state_space (A, ones (n, 1), ones (1, n), 0, zeros (n, 1)), 'Plant') ...
                   B('Scope', [], 'Scope')];
  linear.edges = [1 2; 2 3];
  list(end+1) = struct ('name', 'linear10', 'model', linear, 'config', [0 10 0.1], 'options', tight);
  dde.blocks = [B('Integrator', 1, 'x') B('Transport Delay', [1 1], 'Delay') ...
                B('Gain', -1, 'Gain') B('Scope', [], 'Scope')];
  dde.edges = [1 2; 2 3; 3 1; 1 4];
  list(end+1) = struct ('name', 'dde', 'model', dde, 'config', [0 6 0.1], 'options', tight);
  gate.blocks = [B('Constant', 1, 'One') ...
                 B('Limited Integrator', struct ('initial', 0.25, 'lower', 0, 'upper', 0.9, 'reset', 'level'), 'Limited') ...
                 B('Step', [1.05 0 1], 'Open') B('Step', [2.05 0 -1], 'Close') ...
                 B('Scope', [], 'Scope') B('Sum', [], 'Gate')];
  gate.edges = [1 1 2 1; 3 1 6 1; 4 1 6 2; 6 1 2 2; 2 1 5 1];
  list(end+1) = struct ('name', 'limited_level', 'model', gate, 'config', [0 3 0.1], 'options', tight);
endfunction
