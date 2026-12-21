function test_ob_ode45_agreement (solver = 'ode45')
  % Pass 'ode15s' for the stiff suite, which also needs SUNDIALS development files.
  % Without them it prints a SKIPPED line and returns, or fails when the
  % environment variable OB_REQUIRE_IDA is set to anything but 0.
  % Interpreted, exported C and accelerated ode45 agree on this Octave
  % version. The interpreter always runs ob_dormand_prince (Octave 11.3's
  % ode45 algorithm), so this holds whatever ode45 the installed Octave has;
  % doc/VALIDATION.md lists the versions it passed on. Needs only octave-cli,
  % mkoctfile and its C compiler, so it also runs on Octave builds without
  % SUNDIALS (no ode15s) and outside the PowerShell gate. Set
  % OB_SKIP_ACCELERATOR to skip the accelerated comparison.
  test_path_cleanup = ob_test_setup ();
  models = cases ();
  if (strcmp (solver, 'ode15s'))
    reason = '';
    if (! ob_ode15s_available ())
      reason = 'this Octave lacks SUNDIALS IDA';
    elseif (! ispc ())
      % Distribution builds may have the runtime library without development headers.
      cc = strtrim (mkoctfile ('-p', 'CC'));
      command = sprintf ('"%s" %s -E -x c -include ida/ida.h - </dev/null >/dev/null 2>&1', cc, host_flags ().cflags);
      if (system (command) != 0), reason = 'the SUNDIALS IDA headers are unavailable'; endif
    endif
    if (! isempty (reason))
      % A gate sets OB_REQUIRE_IDA (tests/Run-Tests.ps1), so this cannot pass silently.
      if (! any (strcmp (getenv ('OB_REQUIRE_IDA'), {'', '0'})))
        error ('test_ob_ode45_agreement:NoIDA', ...
               'test_ob_ode45_agreement: OB_REQUIRE_IDA is set, but the ode15s agreement cannot run: %s', reason);
      endif
      printf ('SKIPPED: ode15s agreement did not run (%s); set OB_REQUIRE_IDA=1 to make this an error\n', reason);
      return;
    endif
    for k = 1:numel (models)
      models(k).options.solver = solver;
      models(k).options.reltol = 1e-6;
      models(k).options.abstol = 1e-9;
    endfor
    near = ob_example ();
    near.blocks(1).type = 'Step'; near.blocks(1).value = [.3 0 1];
    near.blocks(2).type = 'Integrator'; near.blocks(2).value = 0;
    models(end+1) = struct ('name', 'near_knot', 'model', near, 'config', [0 1 .1], 'options', models(1).options);
    enabled = ob_enabled_continuous_example ();
    options = models(1).options;
    options.maxstep = 0.1;
    models(end+1) = struct ('name', 'enabled', 'model', enabled, 'config', [0 4 0.5], 'options', options);
    reset = enabled;
    reset.blocks(3).value.execution = struct ('mode', 'reset_rising');
    models(end+1) = struct ('name', 'reset', 'model', reset, 'config', [0 3 0.5], 'options', options);
    % When child 3 pauses, child 5 must move into the first active slot.
    pair = enabled;
    pair.blocks(5:6) = pair.blocks(3:4);
    pair.blocks(5).name = 'Always enabled';
    pair.blocks(6).name = 'Second output';
    pair.edges(end+1:end+3,:) = [1 1 5 1; 1 1 5 2; 5 1 6 1];
    pair.sample_times(5:6,:) = pair.sample_times(3:4,:);
    models(end+1) = struct ('name', 'siblings', 'model', pair, 'config', [0 4 0.5], 'options', options);
    models(end+1) = struct ('name', 'sampled', 'model', ob_conditional_example (), ...
                            'config', [0 6 1], 'options', options);
    models(end+1) = struct ('name', 'multiple', 'model', ob_multioutput_example (), ...
                            'config', [0 3 1], 'options', options);
    options.zero_crossings = true;
    options.maxstep = 0.2;
    models(end+1) = struct ('name', 'double_hit', 'model', ob_adaptive_crossing_case (), ...
                            'config', [0 1 1], 'options', options);
    models(end+1) = struct ('name', 'continuous_gate', 'model', ob_continuous_control_example (), ...
                            'config', [0 1 1], 'options', options);
    % Independent reference for two decay rates separated by three decades.
    model = ob_linear_system_example ();
    model.blocks(1).type = 'Constant';
    model.blocks(1).value = 0;
    model.blocks(2).value = ob_state_space (diag ([-1 -1000]), zeros (2,1), eye (2), zeros (2,1), [1;1]);
    options = models(1).options;
    t = 0:0.001:0.02;
    result = ob_run (model, t, options);
    assert (ob_scope_data (result, 3), exp (-t(:) * [1 1000]), 3e-6);
    models(end+1) = struct ('name', 'stiff_decay', 'model', model, 'config', [0 0.02 0.001], 'options', options);
  endif
  assert (! isempty (models), 'No solver cases selected');
  tolerance = 1e-9;   % the documented ode45 export tolerance (CODEGEN.md)
  compiler = strtrim (mkoctfile ('-p', 'CC'));
  folder = tempname (); mkdir (folder);
  accelerate = isempty (getenv ('OB_SKIP_ACCELERATOR'));
  worst = struct ('c', 0, 'accelerated', 0);
  unwind_protect
    if (strcmp (solver, 'ode15s')), check_retry (folder, compiler, options); endif
    for item = models
      t = ob_time_grid (item.config(1), item.config(2), item.config(3));
      interpreted = ob_run (item.model, t, item.options);
      % Strict C99 standalone export, compiled and run.
      source = fullfile (folder, [item.name '.c']);
      binary = fullfile (folder, item.name);
      info = ob_codegen (item.model, source, item.config, item.options);
      if (strcmp (solver, 'ode15s'))
        assert (! isempty (info.link_flags), info.continuous_state_count > 0);
      endif
      compile_model (compiler, source, binary, info.link_flags, '-DOB_STANDALONE');
      csv = [binary '.csv'];
      [status, output] = system (sprintf ('"%s" > "%s"', binary, csv));
      assert (status == 0, '%s: compiled model failed:\n%s', item.name, output);
      actual = dlmread (csv, ',', 1, 0);
      expected = flat_table (interpreted, info);
      assert (isequal (size (actual), size (expected)), '%s: CSV shape mismatch', item.name);
      error_c = scaled (actual, expected);
      assert (error_c < tolerance, '%s: C/interpreted mismatch %.3g', item.name, error_c);
      worst.c = max (worst.c, error_c);
      if (accelerate)
        accelerated = ob_run (item.model, t, setfield (item.options, 'accelerate', true));
        assert (accelerated.accelerated);
        if (strcmp (solver, 'ode15s'))
          assert (accelerated.integration_steps, interpreted.integration_steps);
          assert (isequal (accelerated.events, interpreted.events));
          if (strcmp (item.name, 'double_hit'))
            assert ([accelerated.events.time], [0.25 0.75], 1e-8);
            assert ([accelerated.events.direction], [-1 1]);
          endif
        endif
        error_a = scaled (flat_table (accelerated, info), expected);
        assert (error_a < tolerance, '%s: accelerated/interpreted mismatch %.3g', item.name, error_a);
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
  printf ('%s agreement on Octave %s: %d models, worst scaled error C %.3g, %s\n', ...
          solver, OCTAVE_VERSION, numel (models), worst.c, detail);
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
  assert (isequal (size (actual), size (expected)) && all (isfinite ([actual(:); expected(:)])));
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

function compile_model (compiler, source, binary, libraries, mode)
  host = host_flags ();
  build = @(flags) sprintf ('"%s" -std=c99 -O2 -Wall -Wextra -Werror %s %s "%s" %s %s -lm -o "%s"', ...
                            compiler, host.cflags, mode, source, strjoin (flags), host.libs, binary);
  flags = libraries;
  [status, output] = system (build (flags));
  if (status && any (strcmp (flags, '-lsundials_core')))
    [status, output] = system (build (flags(! strcmp (flags, '-lsundials_core'))));
  endif
  assert (status == 0, '%s: C compilation failed:\n%s', source, output);
endfunction

% Host flags for standalone SUNDIALS builds (doc/CODEGEN.md, "Stiff ode15s
% export"). Ubuntu's SUNDIALS is built with MPI: its headers include
% <mpi.h> and the objects need the MPI library, so add the flags of the MPI
% compiler wrapper. The accelerator links into Octave, which already has them.
function host = host_flags ()
  host = struct ('cflags', '', 'libs', '');
  if (ispc ()), return; endif
  host.cflags = strtrim (mkoctfile ('-p', 'CPPFLAGS'));
  cc = strtrim (mkoctfile ('-p', 'CC'));
  [~, defines] = system (sprintf ('"%s" %s -dM -E -x c -include sundials/sundials_config.h - </dev/null 2>/dev/null', cc, host.cflags));
  if (isempty (regexp (defines, '#define SUNDIALS_MPI_ENABLED 1', 'once'))), return; endif
  [status, cflags] = system ('mpicc --showme:compile 2>/dev/null');
  [status_libs, libs] = system ('mpicc --showme:link 2>/dev/null');
  if (status || status_libs)
    error ('test_ob_ode45_agreement: SUNDIALS is built with MPI, but mpicc --showme cannot give its flags');
  endif
  host.cflags = strtrim ([host.cflags ' ' strtrim(cflags)]);
  host.libs = strtrim (libs);
endfunction

function check_retry (folder, compiler, options)
  model = ob_example ();
  model.blocks(1).type = 'Inport';
  model.blocks(1).value = 1;
  model.blocks(2).type = 'Integrator';
  model.blocks(2).value = 0;
  model.inputs = {ob_input_signal([0; 1], [1; 1], [1 1], 'linear')};
  info = ob_codegen (model, fullfile (folder, 'input.c'), [0 1 0.1], options);
  source = fullfile (folder, 'retry.c');
  binary = fullfile (folder, 'retry');
  lines = {'#include <assert.h>', '#include "input.c"', ...
           'static int input(double t, int left, double *out, size_t n, void *user) {', ...
           '  (void)left; assert(n == 1);', ...
           '  out[0] = (*(int *)user && t > 0.5) ? NAN : 1.0; return OB_OK;', ...
           '}', 'int main(void) {', '  ob_model m, saved; int fail = 1;', ...
           '  assert(ob_model_init_inputs(&m, 0, input, NULL, &fail) == OB_OK);', ...
           '  assert(ob_model_step(&m, 0.25) == OB_OK);', ...
           '  memcpy(&saved, &m, sizeof(m));', ...
           '  assert(ob_model_step(&m, 1) == OB_NONFINITE);', ...
           '  assert(memcmp(&m, &saved, sizeof(m)) == 0);', ...
           '  fail = 0; assert(ob_model_step(&m, 1) == OB_OK);', ...
           '  assert(fabs(m.value[ob_block_offset[1]] - 1) < 1e-8); return 0;', '}'};
  fid = fopen (source, 'w');
  fprintf (fid, '%s\n', lines{:});
  fclose (fid);
  compile_model (compiler, source, binary, info.link_flags, '');
  [status, output] = system (sprintf ('"%s" 2>&1', binary));
  assert (status == 0, 'ode15s retry failed: %s', output);
endfunction
