function cases = ob_engine_cases (group = 'all', count = 25, seed = 1)
  % Models for the accelerate = 'engine' suite (test_ob_engine).
  %
  %   cases = ob_engine_cases (group, count, seed)
  %
  % group  'core' (hand-built op-coverage, parity and refusal models and the
  %        accepted benchmarks), 'benchmarks', 'examples', 'fixtures',
  %        'stage2' (clocks, Unit Delay, Discrete Integrator, Rate Transition
  %        and Limited Integrator models of Stage 2, root input tables, and
  %        Transport Delays with their capacity reruns and limits),
  %        'functions' (user Functions of Stage 2 increments D and E, with
  %        their error parity, also translated with translate_functions: the
  %        ob_test_engine_* functions must be on the path),
  %        'random' (count seeded random flat models), 'random3' (count
  %        seeded random models with a Step at an output time beside C
  %        library calls on time: refused, R9), 'probe'
  %        (constant-libm, translated-power and fold patterns) or 'all' (everything but 'random',
  %        'random3' and 'probe')
  %
  %   files = ob_engine_cases ('function_files')
  %
  % returns the texts of the ob_test_engine_* user Functions by name (a
  % struct); test_ob_engine writes them to a temporary folder on the path.
  %
  % Each case has name, model, t, options and expect: 'accept' (the engine
  % runs it, bit-identical to accelerate = true), 'R1'..'R14' (refused by
  % the engine with that reason, see doc/CODEGEN.md; R3, R5, R6 and R7 are
  % retired and no longer occur), 'true' (refused with
  % accelerate = true's own message: the shared front end, ob_accelerate_plan,
  % or a user Function's value: another class at t(1), or another class or
  % shape, or a nonfinite value, later)
  % or 'runtime' (both modes fail at run time with the same message); a
  % saved fixture without a recorded verdict has 'unrecorded' (a failure).
  % Needs ob_setup ('tests') and tests/benchmarks on the path.
  switch (group)
    case 'core', cases = core_cases ();
    case 'benchmarks', cases = benchmark_cases ();
    case 'examples', cases = example_cases ();
    case 'fixtures', cases = fixture_cases ();
    case 'stage2', cases = stage2_cases ();
    case 'functions', cases = function_cases ();
    case 'function_files', cases = function_files ();
    case 'random', cases = random_cases (count, seed);
    case 'random3', cases = step_time_cases (count, seed);
    case 'probe', cases = probe_cases ();
    case 'all', cases = [benchmark_cases() core_cases() stage2_cases() function_cases() example_cases() ...
                         fixture_cases()];
    otherwise, error ('ob_engine_cases: unknown group %s', group);
  endswitch
endfunction

function c = entry (name, model, t, options, expect)
  c = struct ('name', name, 'model', model, 't', t, 'options', options, 'expect', expect);
endfunction

function b = B (type, value, name)
  b = struct ('type', type, 'value', value, 'name', name, 'x', 0, 'y', 0);
endfunction

function cases = benchmark_cases ()
  % ob_benchmark_models with the engine verdicts (Transport Delay accepted
  % from Stage 2 increment C, user Functions from increment D), and the dde
  % and mackey models also with translate_functions = true (accepted from
  % increment E: the mackey term is computed by the expression VM, its
  % constant power pow (0.5, 10) checked as a fold row).
  verdicts = struct ('oscillator_rk4', 'accept', 'oscillator_ode45', 'accept', ...
                     'linear10_rk4', 'accept', 'dde_rk4', 'accept', 'dde_ode45', 'accept', ...
                     'mackey_rk4', 'accept', 'mackey_ode45', 'accept', 'control_zc_ode45', 'R1', ...
                     'conditional_rk4', 'R1');
  cases = struct ('name', {}, 'model', {}, 't', {}, 'options', {}, 'expect', {});
  for c = ob_benchmark_models ()
    cases(end+1) = entry (c.name, c.model, c.t, c.options, verdicts.(c.name));
    if (strncmp (c.name, 'dde_', 4) || strncmp (c.name, 'mackey_', 7))
      % The same model with translate_functions = true (Stage 2 targets).
      options = c.options; options.translate_functions = true;
      verdict = verdicts.(c.name);
      cases(end+1) = entry ([c.name '_translate'], c.model, c.t, options, verdict);
    endif
  endfor
endfunction

function cases = core_cases ()
  cases = struct ('name', {}, 'model', {}, 't', {}, 'options', {}, 'expect', {});
  rk4 = struct ('solver', 'rk4');
  ode45 = struct ('solver', 'ode45');
  tight = struct ('solver', 'ode45', 'reltol', 1e-9, 'abstol', 1e-11);
  loose = struct ('solver', 'ode45', 'reltol', 1e-3, 'abstol', 1e-5, 'maxstep', 0.3);
  bench = ob_benchmark_models ();
  linear = bench(strcmp ({bench.name}, 'linear10_rk4')).model;

  % Spike extras (Stage 0).
  cases(end+1) = entry ('oscillator_ode45_default', ob_oscillator (), 0:0.05:5, ode45, 'accept');
  cases(end+1) = entry ('oscillator_ode45_maxstep', ob_oscillator (), 0:0.5:5, ...
                        struct ('solver', 'ode45', 'maxstep', 0.07), 'accept');
  % 0.3*3 < 1 < 0.3*4: the Step at t = 1 splits an output interval.
  cases(end+1) = entry ('linear10_rk4_split', linear, 0:0.3:3, rk4, 'accept');
  cases(end+1) = entry ('linear10_ode45_split', linear, 0:0.3:3, ode45, 'accept');
  cases(end+1) = entry ('example_rk4', ob_example (), 0:0.1:2, rk4, 'accept');
  cases(end+1) = entry ('example_ode45', ob_example (), 0:0.1:2, ode45, 'accept');
  cases(end+1) = entry ('product_sum_rk4', product_model (), 0:0.05:2, rk4, 'accept');
  cases(end+1) = entry ('product_sum_ode45', product_model (), 0:0.1:2, ...
                        struct ('solver', 'ode45', 'reltol', 1e-8, 'abstol', 1e-10), 'accept');

  % Oscillator driven by Steps: at, between and before output times,
  % duplicated, and at t(1).
  cases(end+1) = entry ('stepped_rk4', stepped_model ([0.55 1 1 -1 0]), 0:0.1:2, rk4, 'accept');
  cases(end+1) = entry ('stepped_ode45', stepped_model ([0.55 1 1 -1 0]), 0:0.1:2, tight, 'accept');
  cases(end+1) = entry ('stepped_loose', stepped_model ([0.55 1 1.3]), 0:0.25:3, loose, 'accept');
  cases(end+1) = entry ('stepped_irregular', stepped_model ([0.3 0.31 2]), ...
                        [-0.5 -0.2 0 0.3 0.31 0.7 1.9 2 2.4], rk4, 'accept');
  endpoint = stepped_model (0.5);
  endpoint.step_endpoint = true;
  cases(end+1) = entry ('stepped_endpoint', endpoint, 0:0.25:1, rk4, 'accept');
  % Time is a run-time operand even at t = 0. Check the origin and the
  % nonzero branch without depending on constant libm folding.
  signed.blocks = [B('Time', [], 't') B('Gain', -1, 'neg') ...
                   B('Function', [], 'ob_simulink_sqrt') B('Function', [], 'ob_simulink_atan2') ...
                   B('Scope', [], 'root') B('Scope', [], 'angle')];
  signed.edges = [1 1 2 1; 1 1 3 1; 1 1 4 1; 2 1 4 2; 3 1 5 1; 4 1 6 1];
  cases(end+1) = entry ('signed_origin', signed, 0:0.25:1, rk4, 'accept');
  signed.blocks(2) = B ('Constant', -0, 'zero');
  signed.edges = [2 1 3 1; 1 1 4 1; 2 1 4 2; 3 1 5 1; 4 1 6 1];
  cases(end+1) = entry ('signed_constant_libm', signed, 0:0.25:1, rk4, 'R9');
  cases(end+1) = entry ('stepped_single', stepped_model (0.5), 0.25, rk4, 'accept');
  cases(end+1) = entry ('stepped_far', stepped_model (1e6 + 0.5), 1e6 + (0:0.25:2), ode45, 'accept');

  % Saturation, Dead Zone and Switch on scalars and matrices.
  cases(end+1) = entry ('limits_rk4', limits_model (), 0:0.1:4, rk4, 'accept');
  cases(end+1) = entry ('limits_ode45', limits_model (), 0:0.1:4, ode45, 'accept');

  % Builtin Functions: every unary and binary C mapping, reductions, vec.
  cases(end+1) = entry ('functions_rk4', functions_model (), 0:0.05:1.5, rk4, 'accept');
  cases(end+1) = entry ('functions_ode45', functions_model (), 0:0.1:1.5, loose, 'accept');
  cases(end+1) = entry ('arrays_rk4', arrays_model (), 0:0.1:2, rk4, 'accept');
  cases(end+1) = entry ('broadcast_rk4', broadcast_model (), 0:0.1:2, rk4, 'accept');
  cases(end+1) = entry ('gains_ode45', gains_model (), 0:0.1:2, tight, 'accept');

  % Virtual subsystems (one and two levels).
  cases(end+1) = entry ('subsystem_rk4', ob_subsystem_example (), 0:0.1:3, rk4, 'accept');
  cases(end+1) = entry ('nested_ode45', nested_model (), 0:0.1:3, ode45, 'accept');

  % Negative zero through Sum, Gain and Switch.
  cases(end+1) = entry ('negative_zero', negative_zero_model (), 0:0.5:2, rk4, 'accept');

  % Failure parity: both modes fail the same way.
  cases(end+1) = entry ('nonfinite_first', log_model (), 0:0.1:1, rk4, 'runtime');
  cases(end+1) = entry ('blowup_rk4', blowup_model (), 0:0.25:3, rk4, 'runtime');
  cases(end+1) = entry ('blowup_ode45', blowup_model (), 0:0.25:3, ode45, 'runtime');

  % Refusals (one per reason the hand-built set can reach).
  cases(end+1) = entry ('refuse_typed', ob_example (), 0:0.1:1, ...
                        struct ('solver', 'rk4', 'zero_crossings', true), 'R1');
  cases(end+1) = entry ('refuse_ode15s', ob_oscillator (), 0:0.1:1, struct ('solver', 'ode15s'), 'R2');
  % A user Function (R3 is retired: Stage 2 increment D).
  user = ob_example ();
  user.blocks(2) = B ('Function', [], 'ob_demo_function');
  cases(end+1) = entry ('user_function', user, 0:0.1:1, rk4, 'accept');
  % A Transport Delay beside the oscillator (Stage 2 increment C; R4 for
  % this block is retired).
  delay = ob_oscillator ();
  delay.blocks(end+1) = B ('Transport Delay', [0.2 0], 'z');
  delay.edges(end+1, :) = [1 5];
  cases(end+1) = entry ('transport_delay', delay, 0:0.1:1, rk4, 'accept');
  % Root input tables and their External Input blocks (Stage 2 B; R5 is
  % retired).
  cases(end+1) = entry ('external_input', ob_input_example (), 0:0.1:1, rk4, 'accept');
  cases(end+1) = entry ('refuse_libm_constant', libm_model ('Constant', 'sin'), 0:0.1:1, rk4, 'R9');
  % Errors that accelerate = true raises in the same words.
  cases(end+1) = entry ('true_algebraic', ob_algebraic_example (), 0:0.1:1, rk4, 'true');
  bad = ob_example ();
  bad.blocks(2) = B ('Function', [], 'sin');
  bad.blocks(end+1) = B ('Time', [], 't2');
  bad.edges = [1 1 2 1; 4 1 2 2; 2 1 3 1];
  cases(end+1) = entry ('true_arity', bad, 0:0.1:1, rk4, 'true');
  cases(end+1) = entry ('true_tolerance', ob_oscillator (), 0:0.1:1, ...
                        struct ('solver', 'ode45', 'reltol', single (1e-6)), 'true');
endfunction

function cases = function_cases ()
  % Stage 2 increment D: user Functions (Function blocks without a C
  % mapping, called through the engine's host on Octave's thread), scalar
  % and matrix, one and two inputs, under rk4 and ode45, inside Transport
  % Delay and Limited Integrator reset models; and the error parity of a
  % Function that fails, changes its class or shape, returns a nonfinite
  % value, or starts with another class.  test_ob_accelerate's models
  % (external_*) are repeated here.
  cases = struct ('name', {}, 'model', {}, 't', {}, 'options', {}, 'expect', {});
  rk4 = struct ('solver', 'rk4');
  ode45 = struct ('solver', 'ode45');
  term.blocks = [B('Integrator', 0.5, 'x') B('Function', [], 'ob_bench_mackey_term') ...
                 B('Gain', -0.1, 'Decay') B('Sum', [], 'Sum') B('Scope', [], 'Scope')];
  term.edges = [1 1 2 1; 1 1 3 1; 2 1 4 1; 3 1 4 2; 4 1 1 1; 1 1 5 1];
  cases(end+1) = entry ('external_scalar', term, 0:0.5:20, rk4, 'accept');
  cases(end+1) = entry ('external_scalar_ode45', term, 0:0.5:20, ode45, 'accept');
  pair.blocks = [B('Time', [], 'T') B('Constant', [1 2; 3 4], 'C') B('Function', [], 'ob_test_engine_affine') ...
                 B('Integrator', zeros (2), 'I') B('Scope', [], 'S')];
  pair.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1; 4 1 5 1];
  cases(end+1) = entry ('external_matrix_pair', pair, 0:0.1:1, rk4, 'accept');
  cases(end+1) = entry ('external_matrix_pair_ode45', pair, 0:0.1:1, ode45, 'accept');
  % A 30x30 signal: the per-model gateway runs this one on its worker
  % thread and posts each call to Octave's thread; the engine runs every
  % program with user Functions on Octave's thread.
  large.blocks = [B('Constant', reshape (1:900, 30, 30) / 900, 'C') B('Function', [], 'ob_test_engine_double') ...
                  B('Integrator', zeros (30), 'I') B('Scope', [], 'S')];
  large.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1];
  cases(end+1) = entry ('external_worker_thread', large, 0:0.25:1, rk4, 'accept');
  % A Function of time into a Transport Delay, and one of the state.
  delayed.blocks = [B('Time', [], 't') B('Function', [], 'ob_test_engine_wave') ...
                    B('Transport Delay', [0.3 0.1], 'z') B('Integrator', 0, 'x') ...
                    B('Function', [], 'ob_test_engine_double') B('Scope', [], 'y') B('Scope', [], 'y2')];
  delayed.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1; 4 1 5 1; 3 1 6 1; 5 1 7 1];
  cases(end+1) = entry ('function_delay_rk4', delayed, 0:0.1:3, rk4, 'accept');
  cases(end+1) = entry ('function_delay_ode45', delayed, 0:0.1:3, ode45, 'accept');
  % A Limited Integrator whose input is a Function of its state and whose
  % reset is a Function of time (ob_demo_function, a damped sine).
  reset.blocks = [B('Limited Integrator', struct ('initial', 0.25, 'lower', 0, 'upper', 0.9, ...
                                                  'reset', 'either'), 'Limited') ...
                  B('Function', [], 'ob_test_engine_decay') B('Time', [], 't') ...
                  B('Function', [], 'ob_demo_function') B('Scope', [], 'Scope')];
  reset.edges = [1 1 2 1; 2 1 1 1; 3 1 4 1; 4 1 1 2; 1 1 5 1];
  cases(end+1) = entry ('function_reset_rk4', reset, 0:0.1:8, rk4, 'accept');
  cases(end+1) = entry ('function_reset_ode45', reset, 0:0.1:8, ode45, 'accept');
  % Error parity (test_ob_accelerate's late Functions of time): an error
  % in the function is a run-time error; another class or shape, or a
  % nonfinite value, later is unsupported, and another class at t(1) is
  % refused before the run, in both modes with the same message.
  late = ob_example ();
  late.blocks(2) = B ('Function', [], 'ob_test_engine_fail');
  cases(end+1) = entry ('function_fail_rk4', late, 0:0.25:1, rk4, 'runtime');
  cases(end+1) = entry ('function_fail_ode45', late, 0:0.25:1, ode45, 'runtime');
  for name = {'grow', 'complex', 'nan', 'single'}
    late.blocks(2).name = ['ob_test_engine_' name{1}];
    cases(end+1) = entry (['function_' name{1}], late, 0:0.25:1, rk4, 'true');
  endfor
  % Stage 2 E: translate_functions (the engine's expression VM, with the
  % host call for a NaN or Inf value).  Every VM op and C call on dynamic
  % values; NaN-domain fallbacks to Octave (sqrt of a negative number made
  % real by abs, a NaN literal that Octave's max ignores); min and max ties
  % and signed zeros; translated Functions in the delay, Limited
  % Integrator reset and mackey-term models; a translated Function whose
  % input is not 1x1 (it keeps the host call); and log of 0 (-Inf: the
  % host call returns -Inf, unsupported in both modes).
  translate = @(o) setfield (o, 'translate_functions', true);
  % {name, gain, bias}: u = gain * t + bias on t = 0:0.01:1 (powers on a
  % dense grid of 2001 samples, where an expansion of pow by GCC that the
  % library does not match would show), with bases >= 0 for the
  % non-integer powers and away from 0 for the negative ones.
  dense = linspace (0, 1, 2001);
  specs = {{'arith', 4, -2}, {'trig', 4, -2}, {'logs', 4, -2}, {'round', 4, -2}, {'sqrt', 4, -2}, ...
          {'nanmax', 4, -2}, {'pair', 4, -2}, {'hypotneg', 4, -2}, {'cosneg', 4, -2}, {'negsin', 4, -2}, ...
          {'p3', 40, -20}, {'p10', 8, -4}, {'phalf', 7, 0}, {'p15', 7, 0}, {'pm2', 4, 0.25}, ...
          {'pm3', -4, -0.25}, {'2u', 40, -20}, {'halfu', 40, -20}, {'neg4', 8, -4}};
  for k = 1:numel (specs)
    r = specs{k};
    t = 0:0.01:1;
    if (any (strcmp (r{1}, {'p3', 'p10', 'phalf', 'p15', 'pm2', 'pm3', '2u', 'halfu', 'neg4'}))), t = dense; endif
    cases(end+1) = entry (['translated_' r{1}], translated_model (['ob_test_engine_tr_' r{1}], r{2}, r{3}), ...
                          t, translate (rk4), 'accept');
  endfor
  cases(end+1) = entry ('translated_trig_ode45', ...
                        translated_model ('ob_test_engine_tr_trig', 1, -0.5, true), 0:0.1:2, translate (ode45), 'accept');
  cases(end+1) = entry ('translated_ties_rk4', ties_model (), 0:0.25:3, translate (rk4), 'accept');
  cases(end+1) = entry ('translated_scalar', term, 0:0.5:20, translate (rk4), 'accept');
  cases(end+1) = entry ('translated_scalar_ode45', term, 0:0.5:20, translate (ode45), 'accept');
  cases(end+1) = entry ('translated_delay_rk4', delayed, 0:0.1:3, translate (rk4), 'accept');
  cases(end+1) = entry ('translated_delay_ode45', delayed, 0:0.1:3, translate (ode45), 'accept');
  cases(end+1) = entry ('translated_reset_rk4', reset, 0:0.1:8, translate (rk4), 'accept');
  cases(end+1) = entry ('translated_reset_ode45', reset, 0:0.1:8, translate (ode45), 'accept');
  cases(end+1) = entry ('translated_example_rk4', ob_function_example (), 0:0.05:5, translate (rk4), 'accept');
  cases(end+1) = entry ('translated_example_ode45', ob_function_example (), 0:0.05:5, translate (ode45), 'accept');
  wide.blocks = [B('Time', [], 'T') B('Constant', [1; -2], 'C') B('Product', [], 'P') ...
                 B('Function', [], 'ob_test_engine_double') B('Function', [], 'ob_test_engine_tr_arith') ...
                 B('Scope', [], 'S') B('Scope', [], 'S2')];
  wide.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1; 4 1 6 1; 1 1 5 1; 5 1 7 1];
  cases(end+1) = entry ('translated_not_scalar', wide, 0:0.1:1, translate (rk4), 'accept');
  cases(end+1) = entry ('translated_log_zero', translated_model ('ob_test_engine_tr_log', 1, 0), 0:0.25:1, ...
                        translate (rk4), 'true');
  % A Function with an empty output (and the blocks it feeds) is refused
  % before the engine is used (R14); one with 65 inputs runs (the engine
  % sizes its call scratch from the widest Function).
  empty.blocks = [B('Time', [], 't') B('Function', [], 'ob_test_engine_empty') B('Scope', [], 'e') ...
                  B('Integrator', 0, 'x') B('Scope', [], 'y')];
  empty.edges = [1 1 2 1; 2 1 3 1; 1 1 4 1; 4 1 5 1];
  cases(end+1) = entry ('function_empty', empty, 0:0.25:1, rk4, 'R14');
  summed.blocks = [B('Time', [], 't') B('Function', [], 'ob_test_engine_empty') B('Function', [], 'sum') ...
                   B('Scope', [], 'e') B('Integrator', 0, 'x') B('Scope', [], 'y')];
  summed.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1; 1 1 5 1; 5 1 6 1];
  cases(end+1) = entry ('function_empty_sum_ode45', summed, 0:0.25:1, ode45, 'R14');
  many.blocks = [B('Time', [], 't') B('Function', [], 'ob_test_engine_many') B('Integrator', 0, 'x') ...
                 B('Scope', [], 'y')];
  many.edges = [ones(65, 1) ones(65, 1) 2 * ones(65, 1) (1:65)'; 2 1 3 1; 3 1 4 1];
  cases(end+1) = entry ('function_many_inputs', many, 0:0.1:1, rk4, 'accept');
  cases(end+1) = entry ('function_many_inputs_ode45', many, 0:0.1:1, ode45, 'accept');
endfunction

function model = translated_model (name, gain, bias, state = false)
  % u = gain * t + bias (dynamic on every path; with state, plus an
  % Integrator of cos (t) started at 0.25, which is constant on the
  % initialization path, so only the sum is dynamic) -> name -> Scope; a
  % two-input name gets (u, cos (t)).
  model.blocks = [B('Time', [], 't') B('Gain', gain, 'g') B('Constant', bias, 'c') B('Sum', [], 'u') ...
                  B('Function', [], 'cos') B('Function', [], name) B('Scope', [], 'y')];
  model.edges = [1 1 2 1; 2 1 4 1; 3 1 4 2; 1 1 5 1; 4 1 6 1; 6 1 7 1];
  if (any (strcmp (name, {'ob_test_engine_tr_pair', 'ob_test_engine_tr_hypotneg'})))
    model.edges(end+1, :) = [5 1 6 2];
  endif
  if (state)
    model.blocks(end+1:end+2) = [B('Integrator', 0.25, 'x') B('Sum', [], 'u + x')];
    model.edges(model.edges(:, 1) == 4 & model.edges(:, 3) == 6, :) = [];
    model.edges(end+1:end+4, :) = [5 1 8 1; 4 1 9 1; 8 1 9 2; 9 1 6 1];
  endif
endfunction

function model = ties_model ()
  % Translated min and max on ties and signed zeros: z = 0 * t (+0), nz =
  % -z (-0), floor (t) and round (t) (equal at integer times and between
  % them up to t + 0.5).
  model.blocks = [B('Time', [], 't') B('Gain', 0, 'z') B('Gain', -1, 'nz') B('Function', [], 'floor') ...
                  B('Function', [], 'round') B('Function', [], 'ob_test_engine_tr_min') ...
                  B('Function', [], 'ob_test_engine_tr_max') B('Function', [], 'ob_test_engine_tr_min') ...
                  B('Function', [], 'ob_test_engine_tr_max') B('Scope', [], 'a') B('Scope', [], 'b') ...
                  B('Scope', [], 'c') B('Scope', [], 'd')];
  model.edges = [1 1 2 1; 2 1 3 1; 1 1 4 1; 1 1 5 1; 2 1 6 1; 3 1 6 2; 3 1 7 1; 2 1 7 2; ...
                 4 1 8 1; 5 1 8 2; 5 1 9 1; 4 1 9 2; 6 1 10 1; 7 1 11 1; 8 1 12 1; 9 1 13 1];
endfunction

function files = function_files ()
  % The user Functions of function_cases and test_ob_engine's checks.
  files = struct ( ...
    'ob_test_engine_double', 'y = 2 * u;', ...
    'ob_test_engine_affine', 'y = a .* b + [1 2; 3 4];', ...
    'ob_test_engine_wave', 'y = sin (3 * u) + u / 4;', ...
    'ob_test_engine_decay', 'y = 1 - 2 * u;', ...
    'ob_test_engine_fail', ['if (u > 0.5), error (''ob_test_engine_fail: input %g is too large'', u); endif' ...
                            "\n  y = 2 * u;"], ...
    'ob_test_engine_grow', 'if (u > 0.5), y = [u u]; else y = u; endif', ...
    'ob_test_engine_complex', 'y = sqrt (0.5 - u);', ...
    'ob_test_engine_single', 'y = single (u);', ...
    'ob_test_engine_nan', 'y = u; if (u > 0.5), y = NaN; endif', ...
    'ob_test_engine_keep', ["persistent kept\n  if (nargin == 0), y = kept; kept = {}; return; endif\n" ...
                            "  kept{end+1} = {a, b};\n  y = a .* b;"], ...
    'ob_test_engine_log', ["persistent calls\n  if (nargin == 0), y = calls; calls = zeros (0, 1); return; endif\n" ...
                           "  calls(end+1, 1) = u;\n  y = u - u ^ 3 / 3;"], ...
    ... % Stage 2 E: translate_functions computes these in C (the engine's VM).
    'ob_test_engine_tr_arith', 'y = (u + 2) * (u - 0.5) / 3 - -u;', ...
    'ob_test_engine_tr_trig', 'y = sin (u) + cos (u) + tan (u) + atan (u) + sinh (u) + cosh (u) + tanh (u) + exp (u);', ...
    'ob_test_engine_tr_logs', 'y = asin (u / 4) + acos (u / 4) + log (u + 3) + log10 (u + 3) + sqrt (u + 3);', ...
    'ob_test_engine_tr_round', 'y = abs (u) + floor (u) + ceil (u) + round (u) + sign (u);', ...
    'ob_test_engine_tr_pair', 'y = min (a, b) + max (a, b) + hypot (a, b) + atan2 (a, b) + a ^ 3;', ...
    'ob_test_engine_tr_min', 'y = min (a, b);', ...
    'ob_test_engine_tr_max', 'y = max (a, b);', ...
    'ob_test_engine_tr_sqrt', 'y = abs (sqrt (u));', ...
    'ob_test_engine_tr_nanmax', 'y = max (u, 0 / 0);', ...
    'ob_test_engine_tr_log', 'y = log (u);', ...
    'ob_test_engine_tr_p2', 'y = u ^ 2;', ...
    'ob_test_engine_tr_pm1', 'y = u ^ -1;', ...
    'ob_test_engine_tr_p0', 'y = u ^ 0;', ...
    'ob_test_engine_tr_p1', 'y = u ^ 1;', ...
    'ob_test_engine_tr_base1', 'y = 1 ^ u;', ...
    'ob_test_engine_tr_p3', 'y = u ^ 3;', ...
    'ob_test_engine_tr_p10', 'y = u ^ 10;', ...
    'ob_test_engine_tr_phalf', 'y = u ^ 0.5;', ...
    'ob_test_engine_tr_p15', 'y = u ^ 1.5;', ...
    'ob_test_engine_tr_pm2', 'y = u ^ -2;', ...
    'ob_test_engine_tr_pm3', 'y = u ^ -3;', ...
    'ob_test_engine_tr_2u', 'y = 2 ^ u;', ...
    'ob_test_engine_tr_halfu', 'y = 0.5 ^ u;', ...
    'ob_test_engine_tr_sinlit', 'y = u + sin (2);', ...
    'ob_test_engine_tr_hypot0', 'y = hypot (u, 0);', ...
    'ob_test_engine_tr_cosneg', 'y = cos (-u);', ...
    'ob_test_engine_tr_negsin', 'y = -sin (u * 2);', ...
    'ob_test_engine_tr_hypotneg', 'y = hypot (-a, b);', ...
    'ob_test_engine_tr_neg4', 'y = (-u) ^ 4;', ...
    ... % Fixes: an empty output (refused, R14), 65 inputs (no arity limit) and a
    ... % pass-through (a user Function output is dynamic on every path).
    'ob_test_engine_empty', 'y = zeros (0, 1) * u;', ...
    'ob_test_engine_many', 'y = varargin{1} + 2 * varargin{end} + numel (varargin);', ...
    'ob_test_engine_pass', 'y = u;');
  pairs = {'ob_test_engine_affine', 'ob_test_engine_keep', 'ob_test_engine_tr_pair', 'ob_test_engine_tr_min', ...
           'ob_test_engine_tr_max', 'ob_test_engine_tr_hypotneg'};
  for name = fieldnames (files)'
    inputs = 'u';
    if (any (strcmp (name{1}, pairs))), inputs = 'a, b'; endif
    if (strcmp (name{1}, 'ob_test_engine_many')), inputs = 'varargin'; endif
    files.(name{1}) = sprintf ("function y = %s (%s)\n  %s\nendfunction\n", name{1}, inputs, files.(name{1}));
  endfor
endfunction

function cases = stage2_cases ()
  % Stage 2 increment A: explicit and inherited clocks (offsets, multirate
  % coincidences, tick counters), Unit Delay, Discrete Integrator (scalar
  % and matrix), Rate Transition (explicit, inherited output-rate holds and
  % major-step holds), Limited Integrator (every reset mode, infinite,
  % equal and signed-zero bounds, clipped initial conditions) under rk4 and
  % ode45; increment B root input tables; increment C Transport Delays.
  cases = struct ('name', {}, 'model', {}, 't', {}, 'options', {}, 'expect', {});
  rk4 = struct ('solver', 'rk4');
  ode45 = struct ('solver', 'ode45');
  tight = struct ('solver', 'ode45', 'reltol', 1e-9, 'abstol', 1e-11);
  irregular = [-0.3 -0.05 0 0.12 0.4 0.41 0.9 1.5 1.55 2.2];

  % test_ob_accelerate sample models: a decimal clock origin, and ticks
  % 3*0.1 and 0.3 an ulp apart processed together.
  clocked = ob_example ();
  clocked.blocks(1).type = 'Constant'; clocked.blocks(1).value = 1;
  clocked.blocks(2).type = 'Discrete Integrator'; clocked.blocks(2).value = 0;
  clocked.sample_times = [0 0; 0.1 0.07; 0 0];
  cases(end+1) = entry ('clock_decimal_origin', clocked, 1000:0.17:1002, rk4, 'accept');
  cases(end+1) = entry ('clock_decimal_origin_ode45', clocked, 1000:0.17:1002, ode45, 'accept');
  delays.blocks = [B('Constant', 1, 'One') B('Unit Delay', 0, 'Fast') B('Unit Delay', 0, 'Slow') ...
                   B('Scope', [], 'Fast scope') B('Scope', [], 'Slow scope')];
  delays.edges = [1 1 2 1; 1 1 3 1; 2 1 4 1; 3 1 5 1];
  delays.sample_times = [0 0; 0.1 0; 0.3 0; 0 0; 0 0];
  cases(end+1) = entry ('clock_coincidence', delays, 0:1:2, rk4, 'accept');
  cases(end+1) = entry ('clock_coincidence_fine', delays, 0:0.05:1, ode45, 'accept');
  cases(end+1) = entry ('multirate_irregular', ob_multirate_example (), irregular, rk4, 'accept');
  cases(end+1) = entry ('multirate_irregular_ode45', ob_multirate_example (), irregular, tight, 'accept');

  % Unit Delays and Discrete Integrators: explicit with offsets, inherited,
  % a matrix Discrete Integrator, feeding an Integrator.
  cases(end+1) = entry ('discrete_rk4', discrete_model (), irregular, rk4, 'accept');
  cases(end+1) = entry ('discrete_ode45', discrete_model (), 0:0.1:2, tight, 'accept');
  cases(end+1) = entry ('discrete_offset_start', discrete_model (), 7.3 + (0:0.13:1.5), ode45, 'accept');
  cases(end+1) = entry ('discrete_single', discrete_model (), 0.25, rk4, 'accept');

  % Rate Transitions: explicit (with an offset), inherited (output-rate
  % holds), a row signal and a Rate Transition feeding another.
  cases(end+1) = entry ('rate_rk4', rate_model (), 0:0.1:2, rk4, 'accept');
  cases(end+1) = entry ('rate_ode45', rate_model (), irregular, ode45, 'accept');
  cases(end+1) = entry ('rate_sparse', rate_model (), [0 0.35 2], tight, 'accept');

  % Major-step holds (an unprotected continuous transfer, built as the
  % make_fixtures command_api_unprotected_rate recipe): ode45 with a finite
  % maxstep bounds every interval; rk4 and an infinite maxstep do not.
  unprotected = unprotected_rate_model ();
  cases(end+1) = entry ('major_hold_ode45', unprotected, 0:0.1:2, ...
                        struct ('solver', 'ode45', 'maxstep', 0.07), 'accept');
  cases(end+1) = entry ('major_hold_ode45_coarse', unprotected, [0 0.3 1 2], ...
                        struct ('solver', 'ode45', 'maxstep', 0.11, 'reltol', 1e-8, 'abstol', 1e-10), 'accept');
  cases(end+1) = entry ('major_hold_ode45_inf', unprotected, 0:0.1:2, ode45, 'accept');
  cases(end+1) = entry ('major_hold_rk4', unprotected, 0:0.05:2, rk4, 'accept');

  % Limited Integrators: every reset mode under both solvers.
  modes = {'none', 'rising', 'falling', 'either', 'level', 'level hold'};
  for k = 1:numel (modes)
    name = strrep (modes{k}, ' ', '_');
    model = limited_model (struct ('initial', 0.25, 'lower', 0, 'upper', 0.9, 'reset', modes{k}));
    cases(end+1) = entry (['limited_' name '_rk4'], model, 0:0.1:3, rk4, 'accept');
    cases(end+1) = entry (['limited_' name '_ode45'], model, 0:0.25:3, ode45, 'accept');
  endfor
  % Bounds: infinite, equal, signed zero, clipped initial conditions, a
  % matrix state with per-element bounds.
  cases(end+1) = entry ('limited_infinite_rk4', limited_model (struct ('initial', 0.5, 'lower', -Inf, ...
                        'upper', Inf, 'reset', 'either')), 0:0.1:3, rk4, 'accept');
  cases(end+1) = entry ('limited_equal_ode45', limited_model (struct ('initial', 0.5, 'lower', 0.3, ...
                        'upper', 0.3, 'reset', 'rising')), 0:0.2:3, ode45, 'accept');
  cases(end+1) = entry ('limited_signed_zero_rk4', limited_model (struct ('initial', -1, 'lower', -0, ...
                        'upper', 0.4, 'reset', 'level')), 0:0.1:3, rk4, 'accept');
  cases(end+1) = entry ('limited_clipped_ode45', limited_model (struct ('initial', 2, 'lower', -Inf, ...
                        'upper', 0.9, 'reset', 'falling')), 0:0.2:3, tight, 'accept');
  matrix = struct ('initial', [0.25 -0.5], 'lower', [-0.2 -Inf], 'upper', [Inf 0.1], 'reset', 'either');
  cases(end+1) = entry ('limited_matrix_rk4', limited_model (matrix, [1 -1]), 0:0.1:3, rk4, 'accept');
  cases(end+1) = entry ('limited_matrix_ode45', limited_model (matrix, [1 -1]), 0:0.1:3, ode45, 'accept');
  % test_ob_accelerate's level gate (Steps at 1.05 and 2.05, between the
  % output times).
  gate.blocks = [B('Constant', 1, 'One') ...
                 B('Limited Integrator', struct ('initial', 0.25, 'reset', 'level'), 'Limited') ...
                 B('Step', [1.05 0 1], 'Open') B('Step', [2.05 0 -1], 'Close') ...
                 B('Scope', [], 'Scope') B('Sum', [], 'Gate')];
  gate.edges = [1 1 2 1; 3 1 6 1; 4 1 6 2; 6 1 2 2; 2 1 5 1];
  cases(end+1) = entry ('limited_level_gate', gate, 0:0.1:3, rk4, 'accept');
  cases(end+1) = entry ('limited_level_gate_ode45', gate, 0:0.1:3, ode45, 'accept');
  % Everything at once: Limited Integrators with Integrators (two and three
  % continuous states: Octave's BLAS stage-sum order), clocks, inherited
  % holds and discrete states.
  cases(end+1) = entry ('mixed_rk4', mixed_model (), 0:0.1:2.5, rk4, 'accept');
  cases(end+1) = entry ('mixed_ode45', mixed_model (), 0:0.1:2.5, ode45, 'accept');
  cases(end+1) = entry ('mixed_ode45_maxstep', mixed_model (), [0 0.5 1.7 2.5], ...
                        struct ('solver', 'ode45', 'maxstep', 0.09), 'accept');
  % Run-time failures: a nonfinite Unit Delay sample, a clock whose ticks
  % stop advancing at a huge start time.
  cases(end+1) = entry ('discrete_nonfinite', nonfinite_discrete_model (), 0:0.1:3, rk4, 'runtime');
  cases(end+1) = entry ('discrete_nonfinite_ode45', nonfinite_discrete_model (), 0:0.1:3, ode45, 'runtime');
  stuck = delays;
  stuck.sample_times(2, :) = [1e-9 0];
  cases(end+1) = entry ('clock_stuck', stuck, 1e9 + [0 1], rk4, 'runtime');

  % Increment B: root input tables (External Input blocks).  ob_input_example
  % and test_ob_accelerate's limited_reset (an Inport drives the reset).
  cases(end+1) = entry ('input_example_rk4', ob_input_example (), 0:0.05:1.5, rk4, 'accept');
  cases(end+1) = entry ('input_example_ode45', ob_input_example (), 0:0.05:1.5, ode45, 'accept');
  wave = ob_input_signal ((0:0.5:3)', [-1; 1; -1; 1; -1; 1; -1], [1 1], 'zoh');
  reset.blocks = [B('Constant', 1, 'One') ...
                  B('Limited Integrator', struct ('initial', 0.25, 'lower', 0, 'upper', 0.9, ...
                    'reset', 'either'), 'Limited') B('Inport', 1, 'Reset') B('Scope', [], 'Scope')];
  reset.edges = [1 1 2 1; 3 1 2 2; 2 1 4 1];
  reset.inputs = {wave};
  cases(end+1) = entry ('input_limited_reset_rk4', reset, 0:0.1:3, rk4, 'accept');
  cases(end+1) = entry ('input_limited_reset_ode45', reset, 0:0.1:3, ode45, 'accept');
  % zoh and linear, with and without zero_after: a duplicated knot (a
  % jump), knots on output times, on a Step time (0.5) and between output
  % times; output times before the first and after the last knot.
  knots = [0; 0.25; 0.5; 0.5; 0.83; 1.2];
  samples = [1; -2; 0.5; 3; -0.25; 2];
  grid = [-0.2 0 0.1 0.25 0.4 0.5 0.6 0.83 1 1.2 1.35 1.6];
  for method = {'zoh', 'linear'}
    for after = [false true]
      signal = ob_input_signal (knots, samples, [1 1], method{1}, after);
      name = sprintf ('input_%s%s', method{1}, pick_text (after, '_zero_after', ''));
      cases(end+1) = entry ([name '_rk4'], input_model ({signal}), grid, rk4, 'accept');
      cases(end+1) = entry ([name '_ode45'], input_model ({signal}), grid, tight, 'accept');
    endfor
  endfor
  % repeat_step (decimal knots, cyclic rows), on a fine and an irregular grid.
  repeat = ob_input_signal (struct ('t', (0:0.1:0.4)', 'values', [1; -1; 2; 0; 3], 'repeat_step', 0.1));
  cases(end+1) = entry ('input_repeat_rk4', input_model ({repeat}), 0:0.05:1.5, rk4, 'accept');
  cases(end+1) = entry ('input_repeat_ode45', input_model ({repeat}), irregular, ode45, 'accept');
  % One knot; a matrix (linear, zero_after) and a row (repeat) port next to
  % a scalar port; inputs without continuous states (no knot splits).
  single = ob_input_signal (0.3, 2);
  cases(end+1) = entry ('input_single_rk4', input_model ({single}), grid, rk4, 'accept');
  ports = input_ports ();
  cases(end+1) = entry ('input_ports_rk4', input_model (ports), grid, rk4, 'accept');
  cases(end+1) = entry ('input_ports_ode45', input_model (ports), grid, ode45, 'accept');
  cases(end+1) = entry ('input_discrete', input_discrete_model (ports), grid, rk4, 'accept');
  cases(end+1) = entry ('input_discrete_ode45', input_discrete_model (ports), grid, tight, 'accept');
  % Inputs with clocks, holds and a Limited Integrator reset by an input.
  cases(end+1) = entry ('input_clocked_rk4', input_clocked_model (), 0:0.1:2.5, rk4, 'accept');
  cases(end+1) = entry ('input_clocked_ode45', input_clocked_model (), irregular, tight, 'accept');
  cases(end+1) = entry ('input_clocked_maxstep', input_clocked_model (), 0:0.25:2.5, ...
                        struct ('solver', 'ode45', 'maxstep', 0.07), 'accept');
  % OB_INPUT_ERROR: a repeat tick beyond 2^53 (a 1e-300 s step read at t =
  % 1; no continuous state, so no knot splits).
  tiny = ob_input_signal (struct ('t', [0; 1e-300], 'values', [1; 2], 'repeat_step', 1e-300));
  overflow.blocks = [B('Inport', 1, 'u') B('Scope', [], 'y')];
  overflow.edges = [1 1 2 1];
  overflow.inputs = {tiny};
  cases(end+1) = entry ('input_repeat_tick_limit', overflow, [0 1], rk4, 'runtime');

  % Increment C: Transport Delays.  test_ob_accelerate's delay_step (a
  % Step into a delay into an Integrator) and delay_matrix (a 2x2 delay
  % with a matrix initial output), under both solvers.
  step.blocks = [B('Step', [0.35 0 1], 'Step') B('Transport Delay', [0.2 -1], 'Delay') ...
                 B('Integrator', 0, 'Integrator') B('Scope', [], 'Scope')];
  step.edges = [1 2; 2 3; 3 4];
  cases(end+1) = entry ('delay_step', step, 0:0.1:1.5, rk4, 'accept');
  cases(end+1) = entry ('ode45_delay_step', step, 0:0.1:1.5, ode45, 'accept');
  matrix.blocks = [B('Time', [], 'Time') B('Gain', [1 2; 3 4], 'Gain') B('Transport Delay', [0.2 3], 'Delay') ...
                   B('Integrator', zeros(2), 'Integrator') B('Scope', [], 'Scope')];
  matrix.edges = [1 2; 2 3; 3 4; 4 5];
  cases(end+1) = entry ('delay_matrix', matrix, 0:0.1:1, rk4, 'accept');
  cases(end+1) = entry ('delay_matrix_ode45', matrix, 0:0.1:1, tight, 'accept');
  % Delays with an input table, Step times, an explicit Unit Delay, a
  % Limited Integrator reset by a Step, an inherited Rate Transition and a
  % scalar input into a 2x1 initial output (every interval boundary kind).
  mixed = delay_mixed_model ();
  cases(end+1) = entry ('delay_mixed_rk4', mixed, 0:0.1:2.5, rk4, 'accept');
  cases(end+1) = entry ('delay_mixed_ode45', mixed, 0:0.1:2.5, tight, 'accept');
  cases(end+1) = entry ('delay_mixed_irregular', mixed, irregular, ode45, 'accept');
  cases(end+1) = entry ('delay_mixed_maxstep', mixed, [0 0.45 1.2 2.5], ...
                        struct ('solver', 'ode45', 'maxstep', 0.06), 'accept');
  % A delay beside a major-step hold (ode45 with a finite maxstep bounds
  % every delay interval as well).
  held = unprotected_rate_model (0.15);
  cases(end+1) = entry ('delay_major_hold_ode45', held, 0:0.1:2, ...
                        struct ('solver', 'ode45', 'maxstep', 0.07), 'accept');
  cases(end+1) = entry ('delay_major_hold_rk4', held, 0:0.1:2, rk4, 'accept');
  % Two delays (shortest 0.37 < the output step: several pieces per gap),
  % a start time far from 0, no continuous states, a repeating input
  % (knots near delayed jumps) and a Limited Integrator in delayed feedback.
  cases(end+1) = entry ('dde_two_delays_rk4', two_delay_model (), 0:0.5:6, rk4, 'accept');
  cases(end+1) = entry ('dde_two_delays_ode45', two_delay_model (), 0:0.5:6, tight, 'accept');
  bench = ob_benchmark_models ();
  dde = bench(strcmp ({bench.name}, 'dde_rk4')).model;
  cases(end+1) = entry ('dde_offset_start', dde, 5 + (0:0.07:2), rk4, 'accept');
  cases(end+1) = entry ('dde_offset_start_ode45', dde, 5 + (0:0.07:2), ode45, 'accept');
  cases(end+1) = entry ('delay_discrete_rk4', delay_discrete_model (), 0:0.1:2, rk4, 'accept');
  cases(end+1) = entry ('delay_discrete_ode45', delay_discrete_model (), irregular, ode45, 'accept');
  repeat = ob_input_signal (struct ('t', (0:0.1:0.3)', 'values', [1; -1; 2; 0], 'repeat_step', 0.1));
  repeated.blocks = [B('Inport', 1, 'u') B('Transport Delay', [0.25 0.5], 'd') B('Integrator', 0, 'x') ...
                     B('Scope', [], 's1') B('Scope', [], 's2')];
  repeated.edges = [1 1 2 1; 2 1 3 1; 2 1 4 1; 3 1 5 1];
  repeated.inputs = {repeat};
  cases(end+1) = entry ('delay_repeat_input_rk4', repeated, 0:0.05:1.5, rk4, 'accept');
  cases(end+1) = entry ('delay_repeat_input_ode45', repeated, irregular, ode45, 'accept');
  cases(end+1) = entry ('delay_limited_rk4', delay_limited_model (), 0:0.1:3, rk4, 'accept');
  cases(end+1) = entry ('delay_limited_ode45', delay_limited_model (), 0:0.1:3, tight, 'accept');
  % Delayed jumps that multiply through two incommensurate delays (the
  % capacity heuristic overflows; both modes enlarge to the same capacity),
  % and ode45 segments with more accepted points than the first capacity.
  cases(end+1) = entry ('delay_jump_feedback', jump_model (1), 0:1:25, rk4, 'accept');
  cases(end+1) = entry ('delay_jump_feedback_ode45', jump_model (1), 0:1:25, ode45, 'accept');
  cases(end+1) = entry ('delay_points_ode45', points_model (), [0 5 10], ...
                        struct ('solver', 'ode45', 'reltol', 1e-12, 'abstol', 1e-14), 'accept');
  % Failures: more than 1e6 segments in a gap (OB_DELAY_SEGMENTS), a
  % delayed blowup (OB_NONFINITE, ode45 OB_STEP_FAILED), and histories over
  % the 2^28-byte limit at the first build (accelerate = true's message).
  tiny.blocks = [B('Time', [], 'Time') B('Transport Delay', [1e-7 0], 'Delay') B('Scope', [], 'Scope')];
  tiny.edges = [1 2; 2 3];
  cases(end+1) = entry ('delay_segments', tiny, [0 1], rk4, 'runtime');
  cases(end+1) = entry ('delay_blowup_rk4', delay_blowup_model (), 0:0.1:5, rk4, 'runtime');
  cases(end+1) = entry ('delay_blowup_ode45', delay_blowup_model (), 0:0.1:5, ode45, 'runtime');
  wide.blocks = [B('Time', [], 't') B('Constant', zeros (600000, 1), 'z') B('Sum', [], 't + z') ...
                 B('Transport Delay', [0.5 0], 'd') B('Scope', [], 's')];
  wide.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1; 4 1 5 1];
  cases(end+1) = entry ('delay_size_limit', wide, [0 1], rk4, 'true');
  % A sample period whose ob_time_close bound (period / 16) underflows to
  % 0: the per-model C prints 0 and accepts equal times only.
  tiny_clock.blocks = [B('Time', [], 't') B('Unit Delay', 0.5, 'z') B('Scope', [], 'y')];
  tiny_clock.edges = [1 1 2 1; 2 1 3 1];
  tiny_clock.sample_times = [0 0; 2e-323 0; 0 0];
  cases(end+1) = entry ('clock_underflow_close', tiny_clock, [0 1e-322], rk4, 'accept');
  cases(end+1) = entry ('clock_underflow_close_ode45', tiny_clock, [0 4e-323 1e-322], ode45, 'accept');
endfunction

function model = delay_mixed_model ()
  % d1 = delay 0.3 of u + x (u a linear input), d2 = delay 0.45 of x with a
  % 2x1 initial output; x' = -d1 + Step(0.65); an explicit Unit Delay and a
  % Limited Integrator (rising reset by the Step) of d1; an inherited Rate
  % Transition and the sum of d2.
  u = ob_input_signal ([0.2; 0.55; 0.9; 1.4], [1; -0.5; 2; 0.25], [1 1], 'linear');
  model.blocks = [B('Transport Delay', [0.3 0.25], 'd1') ...
                  B('Transport Delay', struct ('delay', 0.45, 'initial', [1; -1]), 'd2') ...
                  B('Inport', 1, 'u') B('Step', [0.65 0 1], 's') B('Unit Delay', 0.1, 'ud') ...
                  B('Limited Integrator', struct ('initial', 0.1, 'lower', -0.4, 'upper', 0.8, ...
                    'reset', 'rising'), 'li') ...
                  B('Integrator', 1, 'x') B('Gain', -1, 'k') B('Sum', [], 'u + x') B('Sum', [], 'dx') ...
                  B('Rate Transition', [0; 0], 'rt') B('Function', [], 'sum') B('Scope', [], 's1') ...
                  B('Scope', [], 's2') B('Scope', [], 's3') B('Scope', [], 's4') B('Scope', [], 's5') ...
                  B('Scope', [], 's6') B('Scope', [], 's7')];
  model.edges = [9 1 1 1; 7 1 2 1; 1 1 5 1; 1 1 6 1; 4 1 6 2; 1 1 8 1; 8 1 10 1; 4 1 10 2; ...
                 10 1 7 1; 3 1 9 1; 7 1 9 2; 2 1 11 1; 2 1 12 1; 1 1 13 1; 2 1 14 1; 5 1 15 1; ...
                 6 1 16 1; 11 1 17 1; 7 1 18 1; 12 1 19 1];
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(5, :) = [0.2 0.05];
  model.inputs = {u};
endfunction

function model = two_delay_model ()
  % x' = -0.5 x(t - 1) - 0.3 x(t - 0.37), x = 1 before 0.
  model.blocks = [B('Integrator', 1, 'x') B('Transport Delay', [1 1], 'd1') ...
                  B('Transport Delay', [0.37 1], 'd2') B('Gain', -0.5, 'a') B('Gain', -0.3, 'b') ...
                  B('Sum', [], 'dx') B('Scope', [], 's')];
  model.edges = [1 1 2 1; 1 1 3 1; 2 1 4 1; 3 1 5 1; 4 1 6 1; 5 1 6 2; 6 1 1 1; 1 1 7 1];
endfunction

function model = delay_discrete_model ()
  % No continuous state: delays of Time and of a Step, an explicit Unit
  % Delay of a delayed signal, a delayed Discrete Integrator.
  model.blocks = [B('Time', [], 't') B('Transport Delay', [0.25 -1], 'dt') B('Step', [0.45 0 2], 's') ...
                  B('Transport Delay', [0.3 0.5], 'ds') B('Unit Delay', 0, 'ud') ...
                  B('Discrete Integrator', 0, 'di') B('Transport Delay', [0.15 0], 'ddi') ...
                  B('Scope', [], 's1') B('Scope', [], 's2') B('Scope', [], 's3') B('Scope', [], 's4')];
  model.edges = [1 1 2 1; 3 1 4 1; 2 1 5 1; 4 1 6 1; 6 1 7 1; 2 1 8 1; 4 1 9 1; 5 1 10 1; 7 1 11 1];
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(5, :) = [0.15 0.05];
endfunction

function model = delay_limited_model ()
  % x = Limited Integrator of 1 - 3 x(t - 0.4) in [-0.2, 0.3].
  model.blocks = [B('Limited Integrator', struct ('initial', 0, 'lower', -0.2, 'upper', 0.3), 'x') ...
                  B('Transport Delay', [0.4 0], 'd') B('Gain', -3, 'g') B('Constant', 1, 'one') ...
                  B('Sum', [], 'dx') B('Scope', [], 's')];
  model.edges = [1 1 2 1; 2 1 3 1; 4 1 5 1; 3 1 5 2; 5 1 1 1; 1 1 6 1];
endfunction

function model = jump_model (width)
  % test_ob_accelerate's delayed-jump feedback: y = Step + 0.6 y(t - 1) +
  % 0.4 y(t - sqrt 2), every signal widened to width elements by a zero
  % column (width 1: the scalar model).
  model.blocks = [B('Step', [0 0 1], 'Step') B('Sum', [], 'Sum1') B('Sum', [], 'Sum2') ...
                  B('Transport Delay', [1 0], 'D1') B('Transport Delay', [sqrt(2) 0], 'D2') ...
                  B('Gain', 0.6, 'G1') B('Gain', 0.4, 'G2') B('Scope', [], 'Scope')];
  model.edges = [1 1 2 1; 3 1 2 2; 6 1 3 1; 7 1 3 2; 2 1 4 1; 2 1 5 1; 4 1 6 1; 5 1 7 1; 2 1 8 1];
  if (width > 1)
    model.blocks(end+1:end+2) = [B('Constant', zeros (width, 1), 'Zeros') B('Sum', [], 'Wide')];
    model.edges(1, :) = [10 1 2 1];
    model.edges(end+1:end+2, :) = [1 1 10 1; 9 1 10 2];
  endif
endfunction

function model = points_model ()
  % x' = cos (20 t) and a delay of x: at tight tolerances one 5 s segment
  % takes more ode45 steps than the first accepted-point capacity.
  model.blocks = [B('Time', [], 't') B('Gain', 20, 'w') B('Function', [], 'cos') ...
                  B('Integrator', 0, 'x') B('Transport Delay', [5 0], 'd') B('Scope', [], 's')];
  model.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1; 4 1 5 1; 5 1 6 1];
endfunction

function model = delay_blowup_model ()
  % x' = 50 x(t - 0.05)^2, x = 1 before 0: grows beyond realmax.
  model.blocks = [B('Integrator', 1, 'x') B('Transport Delay', [0.05 1], 'd') ...
                  B('Product', [], 'dd') B('Gain', 50, 'g') B('Scope', [], 's')];
  model.edges = [1 1 2 1; 2 1 3 1; 2 1 3 2; 3 1 4 1; 4 1 1 1; 1 1 5 1];
endfunction

function text = pick_text (condition, yes, no)
  if (condition), text = yes; else text = no; endif
endfunction

function model = input_model (signals)
  % x' = u1 + t + Step(0.5) + Step(0.7) for the first port's first
  % component; Scopes on every port (a matrix port also through a Gain).
  model.blocks = [B('Inport', 1, 'u1') B('Time', [], 't') B('Step', [0.5 0 1], 'a') ...
                  B('Step', [0.7 0 -2], 'b') B('Sum', [], 'u + t') B('Sum', [], '+ a') ...
                  B('Sum', [], '+ b') B('Integrator', 0, 'x') B('Scope', [], 'x scope') ...
                  B('Scope', [], 'u1 scope')];
  model.edges = [1 1 5 1; 2 1 5 2; 5 1 6 1; 3 1 6 2; 6 1 7 1; 4 1 7 2; 7 1 8 1; 8 1 9 1; ...
                 1 1 10 1];
  shape = signals{1}.shape;
  if (prod (shape) > 1)
    % The first component drives the state: sum of a vec.
    model.blocks(end+1) = B ('Function', [], 'vec');
    model.blocks(end+1) = B ('Function', [], 'sum');
    v = numel (model.blocks) - 1;
    model.edges(1, :) = [v+1 1 5 1];
    model.edges(end+1:end+2, :) = [1 1 v 1; v 1 v+1 1];
    model.blocks(end+1) = B ('Gain', 2, 'g');
    model.blocks(end+1) = B ('Scope', [], 'gain scope');
    g = numel (model.blocks) - 1;
    model.edges(end+1:end+2, :) = [1 1 g 1; g 1 g+1 1];
  endif
  for port = 2:numel (signals)
    model.blocks(end+1) = B ('Inport', port, sprintf ('u%d', port));
    model.blocks(end+1) = B ('Scope', [], sprintf ('u%d scope', port));
    model.edges(end+1, :) = [numel(model.blocks)-1 1 numel(model.blocks) 1];
  endfor
  model.inputs = signals;
endfunction

function signals = input_ports ()
  % A 2x2 linear port with zero_after, a 1x3 repeating row and a scalar
  % zoh port with a duplicated knot.
  signals = {ob_input_signal([0.1; 0.4; 0.9; 1.3], [1 2 3 4; -1 0.5 2 -3; 0 0 1 1; 2 -2 0.25 4], ...
                             [2 2], 'linear', true), ...
             ob_input_signal(struct ('t', [0.05; 0.3; 0.55], 'values', [1 2 3; -1 -2 -3; 0.5 0 -0.5], ...
                                     'repeat_step', 0.25)), ...
             ob_input_signal([0; 0.6; 0.6; 1], [3; -1; 2; 0.75])};
endfunction

function model = input_discrete_model (signals)
  % Root inputs without continuous states: Scopes, an inherited Unit Delay
  % and an explicit Discrete Integrator of the first port.
  model.blocks = [B('Inport', 1, 'u1') B('Inport', 2, 'u2') B('Inport', 3, 'u3') ...
                  B('Unit Delay', zeros (2), 'ud') B('Discrete Integrator', [0 1 2], 'di') ...
                  B('Sum', [], 'u1 + u3') B('Scope', [], 's1') B('Scope', [], 's2') ...
                  B('Scope', [], 's3')];
  model.edges = [1 1 4 1; 2 1 5 1; 1 1 6 1; 3 1 6 2; 4 1 7 1; 5 1 8 1; 6 1 9 1];
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(5, :) = [0.15 0.05];
  model.inputs = signals;
endfunction

function model = input_clocked_model ()
  % An input sampled by an explicit Unit Delay and an explicit Rate
  % Transition, held by an inherited Rate Transition, integrated, and
  % resetting a Limited Integrator (rising) through a second port.
  u = ob_input_signal ([0; 0.35; 0.8; 1.6], [0.5; -1; 2; -0.5], [1 1], 'linear');
  r = ob_input_signal ([0; 0.45; 0.9; 1.45; 2], [-1; 1; -1; 1; -1]);
  model.blocks = [B('Inport', 1, 'u') B('Inport', 2, 'r') B('Unit Delay', 0.25, 'ud') ...
                  B('Rate Transition', -0.5, 'rt') B('Rate Transition', 0, 'hold') ...
                  B('Integrator', 1, 'x') B('Time', [], 't') B('Sum', [], 'hold + t') ...
                  B('Limited Integrator', struct ('initial', 0.2, 'lower', -0.3, 'upper', 0.6, ...
                    'reset', 'rising'), 'li') B('Scope', [], 's1') B('Scope', [], 's2') ...
                  B('Scope', [], 's3') B('Scope', [], 's4')];
  model.edges = [1 1 3 1; 1 1 4 1; 1 1 5 1; 5 1 8 1; 7 1 8 2; 8 1 6 1; 4 1 9 1; 2 1 9 2; ...
                 3 1 10 1; 4 1 11 1; 6 1 12 1; 9 1 13 1];
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(3:4, :) = [0.2 0.05; 0.3 0];
  model.inputs = {u, r};
endfunction

function model = discrete_model ()
  % Explicit (with offsets) and inherited Unit Delays and Discrete
  % Integrators, a matrix Discrete Integrator, and an Integrator of
  % explicit samples.
  model.blocks = [B('Time', [], 't') B('Unit Delay', 0.5, 'ud') B('Unit Delay', -0, 'ud_inherited') ...
                  B('Sum', [], 't + ud') B('Discrete Integrator', 1, 'di') ...
                  B('Discrete Integrator', 0, 'di_inherited') B('Constant', [1 2; 3 -4], 'C') ...
                  B('Product', [], 't C') B('Discrete Integrator', [1 -0; 0.5 2], 'di_matrix') ...
                  B('Integrator', 0, 'x') B('Sum', [], 'ud + di') B('Scope', [], 's1') ...
                  B('Scope', [], 's2') B('Scope', [], 's3') B('Scope', [], 's4') B('Scope', [], 's5')];
  model.edges = [1 1 2 1; 1 1 4 1; 2 1 4 2; 4 1 3 1; 1 1 5 1; 3 1 6 1; 1 1 8 1; 7 1 8 2; ...
                 8 1 9 1; 2 1 11 1; 5 1 11 2; 11 1 10 1; 2 1 12 1; 3 1 13 1; 9 1 14 1; ...
                 10 1 15 1; 6 1 16 1];
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times([2 5 9], :) = [0.2 0.05; 0.15 0.1; 0.25 0];
endfunction

function model = rate_model ()
  % Rate Transitions: explicit with an offset into an Integrator,
  % inherited (held between output times), a row signal and a chain.
  model.blocks = [B('Time', [], 't') B('Rate Transition', 0.5, 'rt') B('Integrator', 0, 'x') ...
                  B('Sum', [], 't + x') B('Rate Transition', -1, 'rt_inherited') ...
                  B('Constant', [1 2 3], 'row') B('Product', [], 'x row') ...
                  B('Rate Transition', [0 0 0], 'rt_row') B('Rate Transition', [-0 1 2], 'rt_chain') ...
                  B('Scope', [], 's1') B('Scope', [], 's2') B('Scope', [], 's3') B('Scope', [], 's4')];
  model.edges = [1 1 2 1; 2 1 3 1; 1 1 4 1; 3 1 4 2; 4 1 5 1; 3 1 7 1; 6 1 7 2; 7 1 8 1; ...
                 8 1 9 1; 2 1 10 1; 5 1 11 1; 9 1 12 1; 3 1 13 1];
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times([2 8], :) = [0.3 0.1; 0.25 0];
endfunction

function model = unprotected_rate_model (delay = [])
  % make_fixtures save_unprotected_rate: Clock -> Rate Transition with a
  % 0.25 s output and Integrity off -> Integrator (a major-step hold);
  % with delay, also a Transport Delay of the Integrator (initial output
  % 0.5) -> Scope.
  s = 'ob_engine_unprotected';
  if (ob_simulink ('bdIsLoaded', s)), ob_simulink ('bdclose', s); endif
  unwind_protect
    ob_simulink ('new_system', s);
    ob_simulink ('add_block', 'simulink/Sources/Clock', [s '/t']);
    ob_simulink ('add_block', 'simulink/Signal Attributes/Rate Transition', [s '/Hold'], ...
                 'OctaveInputSampleTime', '0', 'OutPortSampleTime', '0.25', 'Integrity', 'off');
    ob_simulink ('add_block', 'simulink/Continuous/Integrator', [s '/I']);
    ob_simulink ('add_block', 'simulink/Sinks/Scope', [s '/Held']);
    ob_simulink ('add_block', 'simulink/Sinks/Scope', [s '/Integrated']);
    ob_simulink ('add_line', s, 't/1', 'Hold/1');
    ob_simulink ('add_line', s, 'Hold/1', 'I/1');
    ob_simulink ('add_line', s, 'Hold/1', 'Held/1');
    ob_simulink ('add_line', s, 'I/1', 'Integrated/1');
    if (! isempty (delay))
      ob_simulink ('add_block', 'simulink/Continuous/Transport Delay', [s '/D'], ...
                   'DelayTime', num2str (delay, 17), 'InitialOutput', '0.5');
      ob_simulink ('add_block', 'simulink/Sinks/Scope', [s '/Delayed']);
      ob_simulink ('add_line', s, 'I/1', 'D/1');
      ob_simulink ('add_line', s, 'D/1', 'Delayed/1');
    endif
    model = ob_simulink ('get_model', s);
  unwind_protect_cleanup
    ob_simulink ('bdclose', s);
  end_unwind_protect
endfunction

function model = limited_model (params, gain = 1)
  % x' = gain (1.2 - t) saturated by a Limited Integrator; the reset signal
  % is 0, 1, 0, -1, 1, 0 (Steps at 0.5, 1, 1.3, 1.8 and 2.4).
  model.blocks = [B('Time', [], 't') B('Gain', -1, 'minus') B('Constant', 1.2, 'c') ...
                  B('Sum', [], '1.2 - t') B('Gain', gain, 'g') ...
                  B('Limited Integrator', params, 'Limited') B('Scope', [], 'Scope')];
  model.edges = [1 1 2 1; 3 1 4 1; 2 1 4 2; 4 1 5 1; 5 1 6 1; 6 1 7 1];
  if (strcmp (params.reset, 'none')), return; endif
  steps = [0.5 1; 1 -1; 1.3 -1; 1.8 2; 2.4 -1];
  last = 0;
  for k = 1:rows (steps)
    model.blocks(end+1) = B ('Step', [steps(k, 1) 0 steps(k, 2)], sprintf ('u%d', k));
    step = numel (model.blocks);
    if (last == 0)
      last = step;
      continue;
    endif
    model.blocks(end+1) = B ('Sum', [], sprintf ('r%d', k));
    model.edges(end+1:end+2, :) = [last 1 numel(model.blocks) 1; step 1 numel(model.blocks) 2];
    last = numel (model.blocks);
  endfor
  model.edges(end+1, :) = [last 1 6 2];
  model.blocks(end+1) = B ('Scope', [], 'Reset');
  model.edges(end+1, :) = [last 1 numel(model.blocks) 1];
endfunction

function model = mixed_model ()
  % Two Limited Integrators (level hold and rising resets), an Integrator,
  % an explicit Unit Delay, an inherited Discrete Integrator and an
  % inherited Rate Transition.
  model.blocks = [B('Time', [], 't') B('Integrator', 1, 'x') B('Gain', -2, 'k') ...
                  B('Limited Integrator', struct ('initial', 0, 'lower', -0.5, 'upper', 0.5, ...
                    'reset', 'level hold'), 'v') ...
                  B('Step', [0.75 0 1], 'on') B('Step', [1.25 0 -1], 'off') B('Sum', [], 'gate') ...
                  B('Unit Delay', 0, 'ud') B('Discrete Integrator', 0, 'di') ...
                  B('Rate Transition', 0, 'rt') B('Sum', [], 'x + t') ...
                  B('Limited Integrator', struct ('initial', 0.1, 'lower', 0, 'upper', 0.6, ...
                    'reset', 'rising'), 'w') B('Scope', [], 's1') B('Scope', [], 's2') ...
                  B('Scope', [], 's3') B('Scope', [], 's4')];
  % x' = v, v' = -2 x (limited, held while the gate is on), w' = ud.
  model.edges = [4 1 2 1; 2 1 3 1; 3 1 4 1; 5 1 7 1; 6 1 7 2; 7 1 4 2; 2 1 11 1; 1 1 11 2; ...
                 11 1 8 1; 11 1 9 1; 11 1 10 1; 8 1 12 1; 5 1 12 2; 4 1 13 1; 9 1 14 1; ...
                 10 1 15 1; 12 1 16 1];
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(8, :) = [0.2 0.05];
endfunction

function model = nonfinite_discrete_model ()
  % Discrete Integrators of 1e308 (explicit every 0.25, and inherited): the
  % pending sample overflows to Inf (OB_NONFINITE from the pending check).
  model.blocks = [B('Constant', 1e308, 'big') B('Discrete Integrator', 0, 'di') ...
                  B('Discrete Integrator', 0, 'di_inherited') B('Scope', [], 's1') B('Scope', [], 's2')];
  model.edges = [1 1 2 1; 1 1 3 1; 2 1 4 1; 3 1 5 1];
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(2, :) = [0.25 0];
endfunction

function model = product_model ()
  % x' = 0.1 (A x + t), x(0) = [1; 0]; Scope of x + [1 2 3] (2x3 broadcast).
  model.blocks = [B('Constant', [-1 0.5; -0.5 -1], 'A') B('Integrator', [1; 0], 'x') ...
                  B('Product', [], 'Ax') B('Time', [], 't') B('Sum', [], 'Ax + t') ...
                  B('Gain', 0.1, 'k') B('Constant', [1 2 3], 'row') B('Sum', [], 'x + row') ...
                  B('Scope', [], 'Scope')];
  model.edges = [1 1 3 1; 2 1 3 2; 3 1 5 1; 4 1 5 2; 5 1 6 1; 6 1 2 1; 2 1 8 1; 7 1 8 2; 8 1 9 1];
endfunction

function model = stepped_model (times)
  % x'' = -x - 0.1 x' + sum of Steps (each 0 before, k after).
  model.blocks = [B('Integrator', 1, 'x') B('Integrator', 0, 'v') B('Gain', -1, 'k') ...
                  B('Gain', -0.1, 'c') B('Sum', [], 'a') B('Scope', [], 'Scope')];
  model.edges = [2 1 1 1; 1 1 3 1; 2 1 4 1; 3 1 5 1; 4 1 5 2; 1 1 6 1];
  last = 5;
  for k = 1:numel (times)
    model.blocks(end+1) = B ('Step', [times(k) 0 k * (-1)^k], sprintf ('u%d', k));
    step = numel (model.blocks);
    model.blocks(end+1) = B ('Sum', [], sprintf ('a%d', k));
    sum_id = numel (model.blocks);
    model.edges(end+1:end+2, :) = [last 1 sum_id 1; step 1 sum_id 2];
    last = sum_id;
  endfor
  model.edges(end+1, :) = [last 1 2 1];
endfunction

function model = limits_model ()
  % Saturation and Dead Zone (scalar and 2x2, limits with -0 and lo == hi),
  % Switch with scalar and matrix controls (ties hit at output times).
  model.blocks = [B('Integrator', 1, 'x') B('Integrator', 0, 'v') B('Gain', -1, 'k') ...
                  B('Saturation', [-0.5 0.5], 'sat') B('Dead Zone', [-0.2 0.3], 'dz') ...
                  B('Saturation', [-0 0], 'sat0') B('Dead Zone', [-0 1], 'dz0') ...
                  B('Time', [], 't') B('Constant', [1 2; 3 4], 'C') B('Product', [], 'xC') ...
                  B('Saturation', [-1.5 2.5], 'satm') B('Dead Zone', [0.25 0.25], 'dzm') ...
                  B('Switch', 1, 'sw') B('Constant', [7 -0], 'D3') B('Gain', [1 2], 'row') ...
                  B('Switch', 0.5, 'swm') B('Scope', [], 's1') B('Scope', [], 's2') ...
                  B('Scope', [], 's3') B('Scope', [], 's4') B('Scope', [], 's5') ...
                  B('Scope', [], 's6') B('Scope', [], 's7') B('Scope', [], 's8')];
  model.edges = [2 1 1 1; 1 1 3 1; 3 1 2 1; 1 1 4 1; 1 1 5 1; 1 1 6 1; 1 1 7 1; ...
                 1 1 10 1; 9 1 10 2; 10 1 11 1; 10 1 12 1; ...
                 15 1 13 1; 8 1 13 2; 14 1 13 3; 1 1 15 1; ...
                 15 1 16 1; 15 1 16 2; 14 1 16 3; ...
                 4 1 17 1; 5 1 18 1; 6 1 19 1; 7 1 20 1; 11 1 21 1; 12 1 22 1; 13 1 23 1; 16 1 24 1];
endfunction

function model = functions_model ()
  % Every unary and binary builtin with a C mapping on in-domain signals
  % that depend on time (an Integrator output is constant on the per-model
  % initialization path, so a C library call must not read a state alone:
  % constant-libm rule).  u = x + 0.5 + 0.01 t with x = 0.4 cos t, in
  % (0.5, 0.91) for t in [0, 1.5]; w = 1 + t.
  unary = {'sin', 'cos', 'tan', 'asin', 'acos', 'atan', 'sinh', 'cosh', 'tanh', 'exp', ...
           'log', 'log10', 'sqrt', 'abs', 'floor', 'ceil', 'round', 'sign', 'uminus'};
  binary = {'plus', 'minus', 'times', 'rdivide', 'power', 'atan2', 'hypot', 'min', 'max'};
  model.blocks = [B('Integrator', 0.4, 'x') B('Integrator', 0, 'v') B('Gain', -1, 'k') ...
                  B('Constant', 0.5, 'half') B('Sum', [], 'u') B('Time', [], 't') ...
                  B('Constant', 1, 'one') B('Sum', [], 'w') B('Gain', 0.01, 'drift') ...
                  B('Sum', [], 'h')];
  model.edges = [2 1 1 1; 1 1 3 1; 3 1 2 1; 1 1 5 1; 10 1 5 2; 6 1 8 1; 7 1 8 2; ...
                 6 1 9 1; 4 1 10 1; 9 1 10 2];
  u = 5; w = 8;
  for k = 1:numel (unary)
    model.blocks(end+1) = B ('Function', [], unary{k});
    model.edges(end+1, :) = [u 1 numel(model.blocks) 1];
    model.blocks(end+1) = B ('Scope', [], ['y' unary{k}]);
    model.edges(end+1, :) = [numel(model.blocks)-1 1 numel(model.blocks) 1];
  endfor
  for k = 1:numel (binary)
    model.blocks(end+1) = B ('Function', [], binary{k});
    f = numel (model.blocks);
    model.edges(end+1:end+2, :) = [u 1 f 1; w 1 f 2];
    model.blocks(end+1) = B ('Scope', [], ['y' binary{k}]);
    model.edges(end+1, :) = [f 1 numel(model.blocks) 1];
  endfor
  % min/max with a constant operand (allowed: no C library call follows).
  model.blocks(end+1) = B ('Function', [], 'min');
  f = numel (model.blocks);
  model.edges(end+1:end+2, :) = [u 1 f 1; 4 1 f 2];
  model.blocks(end+1) = B ('Scope', [], 'ymin_c');
  model.edges(end+1, :) = [f 1 numel(model.blocks) 1];
  % sqrt, abs, floor of a constant (exact functions).
  for name = {'sqrt', 'abs', 'floor', 'ceil', 'round', 'uminus'}
    model.blocks(end+1) = B ('Function', [], name{1});
    model.edges(end+1, :) = [4 1 numel(model.blocks) 1];
  endfor
  % sin and cos of the same signal (glibc sincos merge risk).
  model.blocks(end+1) = B ('Function', [], 'sin');
  s = numel (model.blocks);
  model.blocks(end+1) = B ('Function', [], 'cos');
  model.edges(end+1:end+2, :) = [u 1 s 1; u 1 s+1 1];
  model.blocks(end+1) = B ('Sum', [], 'sc');
  model.edges(end+1:end+2, :) = [s 1 s+2 1; s+1 1 s+2 2];
endfunction

function model = arrays_model ()
  % Array sum/min/max/vec on 3x2 and 1x4 values (with ties), matrix
  % elementwise functions (sin of the state plus time: a C library call
  % must not read a state alone, constant-libm rule).
  model.blocks = [B('Integrator', [1 -1; 0.5 2; 0.5 -3], 'X') B('Gain', -0.5, 'k') ...
                  B('Integrator', [0.25 -0.25 0.25 1], 'R') B('Gain', 0.3, 'kr')];
  model.edges = [1 1 2 1; 2 1 1 1; 3 1 4 1; 4 1 3 1];
  for source = [1 3]
    for name = {'sum', 'min', 'max', 'vec', 'sin', 'abs', 'sign'}
      input = source;
      if (strcmp (name{1}, 'sin'))
        model.blocks(end+1) = B ('Time', [], 'ts');
        model.blocks(end+1) = B ('Sum', [], 'X + t');
        input = numel (model.blocks);
        model.edges(end+1:end+2, :) = [source 1 input 1; input-1 1 input 2];
      endif
      model.blocks(end+1) = B ('Function', [], name{1});
      f = numel (model.blocks);
      model.blocks(end+1) = B ('Scope', [], name{1});
      model.edges(end+1:end+2, :) = [input 1 f 1; f 1 f+1 1];
    endfor
  endfor
  % A reduction of a reduction and a matrix min with a broadcast column.
  model.blocks(end+1) = B ('Function', [], 'sum');
  r = numel (model.blocks);
  model.blocks(end+1) = B ('Function', [], 'max');
  model.edges(end+1:end+2, :) = [5 1 r 1; r 1 r+1 1];
  model.blocks(end+1) = B ('Time', [], 't');
  model.blocks(end+1) = B ('Function', [], 'min');
  model.edges(end+1:end+2, :) = [1 1 r+3 1; r+2 1 r+3 2];
endfunction

function model = broadcast_model ()
  % Sum in all four input modes (same shape, scalar, column, row) and
  % Products: scalar*matrix, matrix*scalar, 2x3*3x2, row*column.
  model.blocks = [B('Integrator', [1 2 3; 4 5 6], 'M') B('Gain', -0.1, 'k') ...
                  B('Integrator', [1; -1], 'c') B('Gain', -0.2, 'kc') ...
                  B('Integrator', [0.5 -0.5 2], 'r') B('Gain', 0.05, 'kr') B('Time', [], 't') ...
                  B('Sum', [], 'M + M') B('Sum', [], 'M + t') B('Sum', [], 'M + c') ...
                  B('Sum', [], 'r + M') B('Sum', [], 'c + r') ...
                  B('Product', [], 't M') B('Product', [], 'M t') B('Constant', [1 2; 3 4; 5 6], 'K') ...
                  B('Product', [], 'M K') B('Product', [], 'r c3') B('Constant', [1; 0; -1], 'c3')];
  model.edges = [1 1 2 1; 2 1 1 1; 3 1 4 1; 4 1 3 1; 5 1 6 1; 6 1 5 1; ...
                 1 1 8 1; 1 1 8 2; 1 1 9 1; 7 1 9 2; 1 1 10 1; 3 1 10 2; ...
                 5 1 11 1; 1 1 11 2; 3 1 12 1; 5 1 12 2; ...
                 7 1 13 1; 1 1 13 2; 1 1 14 1; 7 1 14 2; 1 1 16 1; 15 1 16 2; ...
                 5 1 17 1; 18 1 17 2];
endfunction

function model = gains_model ()
  % Gain: scalar, matrix * vector, vector * scalar; 2-state matrix feedback.
  model.blocks = [B('Integrator', [1; 0], 'x') B('Gain', [-0.1 1; -1 -0.1], 'A') ...
                  B('Gain', [1 2], 'row') B('Gain', [3; -4], 'col') B('Scope', [], 's1') ...
                  B('Scope', [], 's2')];
  model.edges = [1 1 2 1; 2 1 1 1; 1 1 3 1; 3 1 4 1; 3 1 5 1; 4 1 6 1];
endfunction

function model = nested_model ()
  % Oscillator whose integrators sit two subsystem levels deep.
  inner = ob_subsystem_template ();
  inner.blocks(2).type = 'Integrator';
  inner.blocks(2).value = 1;
  outer = ob_subsystem_template ();
  outer.blocks(2).type = 'Subsystem';
  outer.blocks(2).value = inner;
  model = ob_oscillator ();
  model.blocks(1).type = 'Subsystem';
  model.blocks(1).name = 'Outer';
  model.blocks(1).value = outer;
endfunction

function model = negative_zero_model ()
  % Constant -0 through Sum, Gain and Switch into Scopes.
  model.blocks = [B('Constant', -0, 'nz') B('Constant', [-0 0; 0 -0], 'nzm') ...
                  B('Sum', [], 'nz + nz') B('Gain', 2, 'g') B('Gain', -1, 'neg') ...
                  B('Time', [], 't') B('Switch', 1, 'sw') B('Sum', [], 'nzm + nz') ...
                  B('Scope', [], 's1') B('Scope', [], 's2') B('Scope', [], 's3') ...
                  B('Scope', [], 's4') B('Scope', [], 's5')];
  model.edges = [1 1 3 1; 1 1 3 2; 1 1 4 1; 2 1 5 1; 1 1 7 1; 6 1 7 2; 4 1 7 3; ...
                 2 1 8 1; 1 1 8 2; 3 1 9 1; 4 1 10 1; 5 1 11 1; 7 1 12 1; 8 1 13 1];
endfunction

function model = log_model ()
  % log (t - 1) is -Inf at t = 1 ... NaN before: nonfinite at the first sample.
  model.blocks = [B('Time', [], 't') B('Constant', -1, 'c') B('Sum', [], 't - 1') ...
                  B('Function', [], 'log') B('Scope', [], 's')];
  model.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1; 4 1 5 1];
endfunction

function model = blowup_model ()
  % x' = x^2 (as x * x), x(0) = 1: x = 1 / (1 - t) blows up at t = 1.
  model.blocks = [B('Integrator', 1, 'x') B('Function', [], 'times') B('Scope', [], 's')];
  model.edges = [1 1 2 1; 1 1 2 2; 2 1 1 1; 1 1 3 1];
endfunction

function model = libm_model (source, name, operand = [])
  % A C library call that reads a constant-on-some-path value.
  model.blocks = [B('Time', [], 't') B('Integrator', 0.5, 'x') B('Gain', 0.1, 'k')];
  model.edges = [1 1 3 1; 3 1 2 1];
  switch (source)
    case 'Constant', model.blocks(end+1) = B ('Constant', 0.7, 'c');
    case 'Gain'
      model.blocks(end+1) = B ('Constant', 0.7, 'c');
      model.blocks(end+1) = B ('Gain', 3, 'g');
      model.edges(end+1, :) = [4 1 5 1];
    case 'Step', model.blocks(end+1) = B ('Step', [0.45 0.3 0.6], 'u');
    case 'Saturation'
      model.blocks(end+1) = B ('Saturation', [0.2 0.55], 'sat');
      model.edges(end+1, :) = [2 1 4 1];
    case 'Dead Zone'
      model.blocks(end+1) = B ('Dead Zone', [0.6 0.7], 'dz');
      model.edges(end+1, :) = [2 1 4 1];
    case 'Switch'
      model.blocks(end+1) = B ('Switch', 0.3, 'sw');
      model.blocks(end+1) = B ('Constant', 0.25, 'c');
      model.edges(end+1:end+3, :) = [5 1 4 1; 1 1 4 2; 2 1 4 3];
    case 'sign'
      model.blocks(end+1) = B ('Function', [], 'sign');
      model.edges(end+1, :) = [2 1 4 1];
    case 'min'
      model.blocks(end+1) = B ('Function', [], 'min');
      model.blocks(end+1) = B ('Constant', 0.52, 'c');
      model.edges(end+1:end+2, :) = [2 1 4 1; 5 1 4 2];
    case 'Time', model.blocks(end+1) = B ('Gain', 1, 'same');
      model.edges(end+1, :) = [1 1 4 1];
    case 'Integrator', model.blocks(end+1) = B ('Gain', 1, 'same');
      model.edges(end+1, :) = [2 1 4 1];
  endswitch
  value = 4;
  if (strcmp (source, 'Gain')), value = 5; endif
  model.blocks(end+1) = B ('Function', [], name);
  f = numel (model.blocks);
  if (isempty (operand))
    model.edges(end+1, :) = [value 1 f 1];
  else
    % Binary: operand {'first'|'second', constant} with x the other input.
    model.blocks(end+1) = B ('Constant', operand{2}, 'p');
    p = numel (model.blocks);
    if (strcmp (operand{1}, 'second'))
      model.edges(end+1:end+2, :) = [2 1 f 1; p 1 f 2];
    else
      model.edges(end+1:end+2, :) = [p 1 f 1; 2 1 f 2];
    endif
  endif
  model.blocks(end+1) = B ('Scope', [], 'y');
  model.edges(end+1, :) = [f 1 numel(model.blocks) 1];
endfunction

function cases = probe_cases ()
  % Constant-libm patterns: refused (R9) or accepted with expected identity.
  cases = struct ('name', {}, 'model', {}, 't', {}, 'options', {}, 'expect', {});
  rk4 = struct ('solver', 'rk4');
  t = 0:0.15:1.5;
  refused = {{'Constant', 'sin'}, {'Gain', 'exp'}, {'Step', 'log'}, {'Saturation', 'sin'}, ...
             {'Dead Zone', 'cos'}, {'Switch', 'cos'}, {'sign', 'exp'}, {'min', 'sin'}};
  for k = 1:numel (refused)
    p = refused{k};
    cases(end+1) = entry (sprintf ('libm_%s_%s', strrep (lower (p{1}), ' ', '_'), p{2}), ...
                          libm_model (p{1}, p{2}), t, rk4, 'R9');
  endfor
  powers = {{'second', 2}, {'second', -1}, {'second', 0.5}, {'second', 3}, {'first', 1.5}};
  for k = 1:numel (powers)
    cases(end+1) = entry (sprintf ('libm_power_%s_%g', powers{k}{1}, powers{k}{2}), ...
                          libm_model ('Integrator', 'power', powers{k}), t, rk4, 'R9');
  endfor
  cases(end+1) = entry ('libm_atan2_second', libm_model ('Integrator', 'atan2', {'second', 0.3}), t, rk4, 'R9');
  cases(end+1) = entry ('libm_hypot_first', libm_model ('Integrator', 'hypot', {'first', 0.3}), t, rk4, 'R9');
  for name = {'sqrt', 'abs', 'floor', 'ceil', 'round', 'uminus'}
    cases(end+1) = entry (['exact_' name{1} '_constant'], libm_model ('Constant', name{1}), t, rk4, 'accept');
  endfor
  cases(end+1) = entry ('sin_time', libm_model ('Time', 'sin'), t, rk4, 'accept');
  % An Integrator output is constant on the per-model initialization path
  % (the literal initial condition), and GCC folds a C library call on it
  % when ob_eval is inlined there (small models).
  cases(end+1) = entry ('sin_state', libm_model ('Integrator', 'sin'), t, rk4, 'R9');
  % x' = f (x), three blocks, with an initial condition where GCC's folded
  % f differs from MinGW-w64 gcc 15.2's run-time f in the last bit (found
  % by a literal-versus-volatile C probe).  sin at 0.45096773443085603 made
  % the engine differ from accelerate = true at t = 0 before the rule
  % covered states; all are refused on every platform.
  initial = {{'sin', 0.45096773443085603}, {'cos', 0.43198688006462294}, ...
             {'atan', 0.43870136278481109}, {'tanh', -1.0012397478936106}, ...
             {'exp', -1.9710700247059649}};
  for k = 1:numel (initial)
    p = initial{k};
    cases(end+1) = entry (['init_' p{1} '_rk4'], feedback_model (p{1}, p{2}), 0:0.25:1, rk4, 'R9');
  endfor
  cases(end+1) = entry ('init_sin_ode45', feedback_model ('sin', 0.45096773443085603), 0:0.25:1, ...
                        struct ('solver', 'ode45'), 'R9');
  % The same state plus time is dynamic on every path: accepted.
  plus_time = feedback_model ('sin', 0.45096773443085603);
  plus_time.blocks(end+1:end+2) = [B('Time', [], 't') B('Sum', [], 'x + t')];
  plus_time.edges = [1 1 5 1; 4 1 5 2; 5 1 2 1; 2 1 1 1; 2 1 3 1];
  cases(end+1) = entry ('init_sin_plus_time_rk4', plus_time, 0:0.25:1, rk4, 'accept');
  cases(end+1) = entry ('init_sin_plus_time_ode45', plus_time, 0:0.25:1, struct ('solver', 'ode45'), 'accept');
  % sin (Time) with a Step split at a literal time, both solvers: Time is
  % constant on some path once the model has a Step (see time_step_*).
  split = libm_model ('Time', 'sin');
  split.blocks(end+1) = B ('Step', [0.4 0 1], 'u');
  split.blocks(end+1) = B ('Sum', [], 'x + u');
  n = numel (split.blocks);
  split.edges(split.edges(:, 1) == 3 & split.edges(:, 3) == 2, :) = [];
  split.edges(end+1:end+3, :) = [3 1 n 1; n-1 1 n 2; n 1 2 1];
  cases(end+1) = entry ('sin_time_split_rk4', split, t, rk4, 'R9');
  cases(end+1) = entry ('sin_time_split_ode45', split, t, struct ('solver', 'ode45'), 'R9');
  both = libm_model ('Time', 'sin');
  both.blocks(end+1) = B ('Function', [], 'cos');
  both.edges(end+1, :) = [4 1 numel(both.blocks) 1];
  cases(end+1) = entry ('sin_cos_same_signal', both, t, rk4, 'accept');
  % Stage 2 seeds: every state-like output is constant on the per-model
  % initialization path (a literal from a static table, which GCC may fold
  % through an inlined ob_eval: with accelerate = true, sin of an inherited
  % Unit Delay or Discrete Integrator holding 0.45096773443085603 gave the
  % folded first sample).  A C library call on the seed alone is refused;
  % the seed plus time is dynamic on every path and accepted.  td: a
  % Transport Delay of Time whose initial output is the seed (increment C).
  seeds = {'ud_inherited', 'ud_explicit', 'di_explicit', 'di_inherited', 'rt_explicit', ...
           'rt_inherited', 'li_initial', 'li_lower', 'li_upper', 'td'};
  values = {{'sin', 0.45096773443085603}, {'cos', 0.43198688006462294}, {'exp', -1.9710700247059649}};
  for k = 1:numel (seeds)
    for j = 1:numel (values)
      v = values{j};
      cases(end+1) = entry (sprintf ('seed_%s_%s', seeds{k}, v{1}), seed_model (seeds{k}, v{1}, v{2}), ...
                            0:0.25:1, rk4, 'R9');
    endfor
    v = values{1};
    cases(end+1) = entry (sprintf ('seed_%s_plus_time', seeds{k}), seed_model (seeds{k}, v{1}, v{2}, true), ...
                          0:0.25:1, rk4, 'accept');
  endfor
  cases(end+1) = entry ('seed_di_inherited_sin_ode45', seed_model ('di_inherited', 'sin', 0.45096773443085603), ...
                        0:0.25:1, struct ('solver', 'ode45'), 'R9');
  cases(end+1) = entry ('seed_li_initial_plus_time_ode45', ...
                        seed_model ('li_initial', 'sin', 0.45096773443085603, true), 0:0.25:1, ...
                        struct ('solver', 'ode45'), 'accept');
  % Increment B: an External Input is P (a static knot table, read with a
  % constant row for one knot, before the first and after the last knot,
  % and 0 under zero_after).  A C library call on the input alone is
  % refused; the input plus a user Function of time is accepted.
  for kind = {'input_one', 'input_knots', 'input_zero_after'}
    for j = 1:numel (values)
      v = values{j};
      cases(end+1) = entry (sprintf ('seed_%s_%s', kind{1}, v{1}), input_seed_model (kind{1}, v{1}, v{2}), ...
                            0:0.25:1, rk4, 'R9');
    endfor
    v = values{1};
    cases(end+1) = entry (sprintf ('seed_%s_plus_time', kind{1}), ...
                          input_seed_model (kind{1}, v{1}, v{2}, true), 0:0.25:1, rk4, 'accept');
  endfor
  cases(end+1) = entry ('seed_input_knots_sin_ode45', input_seed_model ('input_knots', 'sin', ...
                        0.45096773443085603), 0:0.25:1, struct ('solver', 'ode45'), 'R9');
  % Time is constant on some path of the per-model C when the model has a
  % Step or an input table: a literal time reaches ob_eval (the Step's
  % left && time == T branch, Step and knot split ends, the one-knot and
  % zero_after comparisons).  GCC threaded ob_eval along the Step branch
  % of this reduced fuzzer model (random_202_163) and evaluated tanh (T)
  % itself: x2 differed in the last bit at t = 0.827...  A C library call
  % on time is refused there (R9, also translated powers: R9 for t^3, R12
  % for 2^t); on a user Function of time (dynamic on every path) it runs.
  cases(end+1) = entry ('time_step_tanh_rk4', step_tanh_model (), ...
                        [-0.80060331335201962 -0.58354613209214534 -0.42746582081133122 0.087324489337602396 ...
                         0.30769859359363183 0.59800413727210144 0.69066141323039831 0.82736645829487565], ...
                        rk4, 'R9');
  zero_step = libm_model ('Time', 'sin');
  zero_step.blocks(end+1) = B ('Step', [0 0 1], 'u');
  cases(end+1) = entry ('time_step_zero_sin', zero_step, -0.6:0.15:0.9, rk4, 'R9');
  for kind = {'input_one', 'input_knots', 'input_zero_after'}
    cases(end+1) = entry (sprintf ('time_%s_sin', kind{1}), input_seed_model (kind{1}, 'sin', 0.25, 'time'), ...
                          0:0.25:1, rk4, 'R9');
  endfor
  passed = step_tanh_model (true);
  grid = sort ([0:0.05:1 0.77705892005121802]);
  cases(end+1) = entry ('time_step_pass_tanh_rk4', passed, grid, rk4, 'accept');
  cases(end+1) = entry ('time_step_pass_tanh_ode45', passed, grid, struct ('solver', 'ode45'), 'accept');
  stepped = translated_model ('ob_test_engine_tr_p3', 40, -20);
  stepped.blocks(5).name = 'abs';
  stepped.blocks(end+1) = B ('Step', [0.5 0 1], 'u');
  cases(end+1) = entry ('time_step_translated_p3', stepped, 0:0.01:1, ...
                        struct ('solver', 'rk4', 'translate_functions', true), 'R9');
  stepped = translated_model ('ob_test_engine_tr_2u', 40, -20);
  stepped.blocks(5).name = 'abs';
  stepped.blocks(end+1) = B ('Step', [0.5 0 1], 'u');
  cases(end+1) = entry ('time_step_translated_2u', stepped, 0:0.01:1, ...
                        struct ('solver', 'rk4', 'translate_functions', true), 'R12');
  % Increment E: translated expressions (translate_functions; the
  % ob_test_engine_tr_* files must be on the path).  The translated-power
  % rule (R12): an exponent that may be -1, 0, 1 or 2 (GCC expands pow
  % there), or a base that may be 1 with a dynamic exponent (pow (1, y)
  % folds to 1); on dynamic bases over a dense grid.  Constant powers
  % (an Integrator held at c: constant on the initialization path) are
  % accepted when exact (fold rows, which the engine checks) and refused
  % (R9) otherwise; a C library call on a literal and hypot with a literal
  % 0 are R9.
  translate = struct ('solver', 'rk4', 'translate_functions', true);
  dense = linspace (0, 1, 2001);
  for name = {'p2', 'pm1', 'p0', 'p1', 'base1'}
    cases(end+1) = entry (['translated_power_' name{1}], ...
                          translated_model (['ob_test_engine_tr_' name{1}], 40, -20.25), dense, translate, 'R12');
  endfor
  folds = {{'p10', 0.5, 'accept'}, {'p3', 2, 'accept'}, {'p3', -2, 'accept'}, {'pm3', 0.5, 'accept'}, ...
           {'p10', 0.3, 'R9'}, {'phalf', 2, 'R9'}};
  for k = 1:numel (folds)
    f = folds{k};
    cases(end+1) = entry (sprintf ('translated_fold_%s_%g', f{1}, f{2}), ...
                          fold_model (['ob_test_engine_tr_' f{1}], f{2}), 0:0.25:1, translate, f{3});
  endfor
  cases(end+1) = entry ('translated_sin_literal', translated_model ('ob_test_engine_tr_sinlit', 4, -2), ...
                        0:0.1:1, translate, 'R9');
  cases(end+1) = entry ('translated_hypot_zero', translated_model ('ob_test_engine_tr_hypot0', 4, -2), ...
                        0:0.1:1, translate, 'R9');
endfunction

function model = fold_model (name, c)
  % An Integrator held at c (its input is 0 * t) -> name -> Scope.
  model.blocks = [B('Time', [], 't') B('Gain', 0, 'zero') B('Integrator', c, 'x') B('Function', [], name) ...
                  B('Scope', [], 'y')];
  model.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1; 4 1 5 1];
endfunction

function model = input_seed_model (kind, name, value, plus_time = false)
  % Inport (one knot, three zoh knots, or a linear zero_after table) ->
  % [+ a user Function of Time] -> name -> Scope, an Integrator of the
  % input beside it; plus_time 'time': Time -> name instead.
  switch (kind)
    case 'input_one', signal = ob_input_signal (0, value);
    case 'input_knots', signal = ob_input_signal ([0; 0.3; 0.7], [value; value + 0.1; value - 0.2]);
    case 'input_zero_after'
      signal = ob_input_signal ([0; 0.6], [value; value], [1 1], 'linear', true);
  endswitch
  model.blocks = [B('Inport', 1, 'u') B('Time', [], 't') B('Integrator', 0, 'x') B('Scope', [], 'x scope')];
  model.edges = [1 1 3 1; 3 1 4 1];
  source = 1;
  if (ischar (plus_time))
    source = 2;
  elseif (plus_time)
    model.blocks(end+1:end+2) = [B('Function', [], 'ob_test_engine_pass') B('Sum', [], 'u + t')];
    model.edges(end+1:end+3, :) = [2 1 5 1; 1 1 6 1; 5 1 6 2];
    source = 6;
  endif
  model.blocks(end+1) = B ('Function', [], name);
  f = numel (model.blocks);
  model.blocks(end+1) = B ('Scope', [], 'y');
  model.edges(end+1:end+2, :) = [source 1 f 1; f 1 f+1 1];
  model.inputs = {signal};
endfunction

function model = step_tanh_model (passed = false)
  % The reduced fuzzer model random_202_163: three Integrators x_k' =
  % g_k x_k + tanh (t), a Switch (x1, t, t) and a Step connected to
  % nothing; passed: tanh of a user Function of time instead.
  model.blocks = [B('Time', [], 't') B('Integrator', 0.20377225397690316, 'x1') ...
                  B('Integrator', -0.20786366382792418, 'x2') B('Integrator', 0.30290092130261159, 'x3') ...
                  B('Switch', -1.109836905201796, 'sw') ...
                  B('Step', [0.77705892005121802 0.65291403356365096 2.5148941011070867], 'u')];
  model.edges = [2 1 5 1; 1 1 5 2; 1 1 5 3];
  time = 1;
  if (passed)
    model.blocks(end+1) = B ('Function', [], 'ob_test_engine_pass');
    time = numel (model.blocks);
    model.edges(end+1, :) = [1 1 time 1];
  endif
  gains = [-0.5153172173349404 -1.4306998211029469 -1.2146675502238293];
  for k = 1:3
    model.blocks(end+1:end+3) = [B('Gain', gains(k), 'g') B('Function', [], 'tanh') B('Sum', [], 'dx')];
    g = numel (model.blocks) - 2;
    model.edges(end+1:end+5, :) = [k+1 1 g 1; time 1 g+1 1; g 1 g+2 1; g+1 1 g+2 2; g+2 1 k+1 1];
  endfor
  model.blocks(end+1) = B ('Scope', [], 'out');
  model.edges(end+1, :) = [5 1 numel(model.blocks) 1];
  model.edges = sortrows (model.edges, [3 4]);
endfunction

function model = seed_model (seed, name, value, plus_time = false)
  % Time -> seed block whose output starts at value -> [+ Time] -> name -> Scope.
  model.blocks = [B('Time', [], 't') B('Constant', -1, 'down') B('Constant', 1, 'up')];
  rates = [0 0];
  switch (seed)
    case {'ud_inherited', 'ud_explicit'}, block = B ('Unit Delay', value, 'seed');
    case {'di_inherited', 'di_explicit'}, block = B ('Discrete Integrator', value, 'seed');
    case {'rt_inherited', 'rt_explicit'}, block = B ('Rate Transition', value, 'seed');
    case 'li_initial', block = B ('Limited Integrator', value, 'seed');
    case 'li_lower'
      block = B ('Limited Integrator', struct ('initial', value - 5, 'lower', value), 'seed');
    case 'li_upper'
      block = B ('Limited Integrator', struct ('initial', value + 5, 'upper', value), 'seed');
    case 'td', block = B ('Transport Delay', [0.3 value], 'seed');
  endswitch
  if (! isempty (strfind (seed, 'explicit'))), rates = [0.25 0]; endif
  model.blocks(4) = block;
  input = 1;
  if (strcmp (seed, 'li_lower')), input = 2; endif
  if (strcmp (seed, 'li_upper')), input = 3; endif
  model.edges = [input 1 4 1];
  source = 4;
  if (plus_time)
    model.blocks(end+1) = B ('Sum', [], 'seed + t');
    model.edges(end+1:end+2, :) = [4 1 5 1; 1 1 5 2];
    source = 5;
  endif
  model.blocks(end+1) = B ('Function', [], name);
  f = numel (model.blocks);
  model.blocks(end+1) = B ('Scope', [], 'y');
  model.edges(end+1:end+2, :) = [source 1 f 1; f 1 f+1 1];
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(4, :) = rates;
endfunction

function model = feedback_model (name, initial)
  % x' = name (x), x(0) = initial, with a Scope on name (x).
  model.blocks = [B('Integrator', initial, 'x') B('Function', [], name) B('Scope', [], 'y')];
  model.edges = [1 1 2 1; 2 1 1 1; 2 1 3 1];
endfunction

function cases = example_cases ()
  % inst/examples models (Function bodies such as ob_demo_function and the
  % tutorial are not models) under rk4 and ode45 with double defaults.
  verdicts = struct ( ...
    'ob_algebraic_example', {{'true', 'true'}}, ...
    'ob_combined_continuous_example', {{'R1', 'R1'}}, ...
    'ob_combined_control_example', {{'R1', 'R1'}}, ...
    'ob_conditional_example', {{'R1', 'R1'}}, ...
    'ob_continuous_control_example', {{'R1', 'R1'}}, ...
    'ob_control_example', {{'accept', 'accept'}}, ...
    'ob_enabled_continuous_example', {{'R1', 'R1'}}, ...
    'ob_enabled_multirate_example', {{'R1', 'R1'}}, ...
    'ob_example', {{'accept', 'accept'}}, ...
    'ob_function_example', {{'accept', 'accept'}}, ...
    'ob_gated_outputs_example', {{'R1', 'R1'}}, ...
    'ob_input_example', {{'accept', 'accept'}}, ...
    'ob_linear_system_example', {{'accept', 'accept'}}, ...
    'ob_multioutput_example', {{'R1', 'R1'}}, ...
    'ob_multirate_example', {{'accept', 'accept'}}, ...
    'ob_oscillator', {{'accept', 'accept'}}, ...
    'ob_scalar_initial_example', {{'R1', 'R1'}}, ...
    'ob_staggered_enables_example', {{'R1', 'R1'}}, ...
    'ob_subsystem_example', {{'accept', 'accept'}}, ...
    'ob_zero_crossing_example', {{'accept', 'accept'}});
  cases = struct ('name', {}, 'model', {}, 't', {}, 'options', {}, 'expect', {});
  solvers = {'rk4', 'ode45'};
  for name = fieldnames (verdicts)'
    model = feval (name{1});
    for k = 1:2
      cases(end+1) = entry ([name{1} '_' solvers{k}], model, 0:0.05:5, ...
                            struct ('solver', solvers{k}), verdicts.(name{1}){k});
    endfor
  endfor
endfunction

function cases = fixture_cases ()
  % Every saved fixture model (tests/fixtures/models/<release>/<name>.mat),
  % with its saved solver when it is rk4 or ode45 and with the other one.
  root = fullfile (fileparts (mfilename ('fullpath')), 'fixtures', 'models');
  cases = struct ('name', {}, 'model', {}, 't', {}, 'options', {}, 'expect', {});
  verdicts = fixture_verdicts ();
  releases = dir (root);
  for r = releases'
    if (! r.isdir || r.name(1) == '.'), continue; endif
    files = dir (fullfile (root, r.name, '*.mat'));
    for f = files'
      if (! isempty (strfind (f.name, '.expected.'))), continue; endif
      [model, config, options] = ob_load_model (fullfile (root, r.name, f.name));
      t = ob_time_grid (config(1), config(2), config(3));
      base = regexprep ([r.name '_' f.name(1:end-4)], '[^A-Za-z0-9]', '_');
      solvers = {options.solver};
      if (any (strcmp (options.solver, {'rk4', 'ode45'})))
        solvers{2} = setdiff ({'rk4', 'ode45'}, options.solver){1};
      endif
      for k = 1:numel (solvers)
        run_options = options;
        run_options.solver = solvers{k};
        run_options.accelerate = false;
        name = [base '_' solvers{k}];
        % A fixture without a recorded verdict fails the suite (record it).
        expect = 'unrecorded';
        key = f.name(1:end-4);
        if (isfield (verdicts, key)), expect = verdicts.(key); endif
        cases(end+1) = entry (name, model, t, run_options, expect);
      endfor
    endfor
  endfor
endfunction

function verdicts = fixture_verdicts ()
  % By fixture name (every release, both solvers), recorded with the first
  % implementation (Stage 2 increment A accepts the multirate, backlash,
  % discrete and moving-average fixtures; increment B the external-input,
  % from-workspace and input-signal fixtures).
  verdicts = struct ('conditional', 'R1', 'resettable', 'R1', 'editor_example', 'accept', ...
                     'editor_oscillator', 'accept', 'ode45_oscillator', 'accept', ...
                     'command_api_lag', 'accept', 'command_api_substituted', 'accept', ...
                     'library_insert', 'accept', 'multirate', 'accept', 'command_api_backlash', 'accept', ...
                     'command_api_discrete', 'accept', 'external_input', 'accept', ...
                     'from_workspace_sampled', 'accept', 'input_signal', 'accept', 'moving_average', 'accept', ...
                     'command_api_auto_rate', 'accept', 'command_api_multiport_indices', 'accept', ...
                     'command_api_unprotected_rate', 'accept', 'ode15s_oscillator', 'R2');
endfunction

function cases = random_cases (count, seed)
  % Seeded random flat models: DAGs of Stage-1 blocks with Integrator
  % feedback, compatible shapes by construction, random finite parameters
  % (including -0, tiny and huge values), random solver settings and
  % increasing output times.  Functions are limited to the exact ones and
  % to C library calls on dynamic (time-dependent) signals, so the
  % constant-libm rule refuses few of them; those are counted by the suite.
  state = rand ('state');
  rand ('state', seed);
  randn_state = randn ('state');
  randn ('state', seed);
  unwind = onCleanup (@() restore_random (state, randn_state));
  cases = struct ('name', {}, 'model', {}, 't', {}, 'options', {}, 'expect', {});
  for c = 1:count
    [model, t, options] = random_model (false);
    cases(end+1) = entry (sprintf ('random_%d_%d', seed, c), model, t, options, 'accept');
  endfor
  % A second stream with Stage-2 blocks (Unit Delay, Discrete Integrator,
  % Rate Transition with random explicit or inherited rates, Limited
  % Integrator with random bounds and resets, root Inports with random
  % tables: zoh, linear, zero_after, repeat_step, Transport Delays with
  % random delays and initial outputs), so that the Stage-1
  % models above stay those of earlier releases.
  rand ('state', seed + 7919);
  randn ('state', seed + 7919);
  for c = 1:count
    [model, t, options] = random_model (true);
    cases(end+1) = entry (sprintf ('random2_%d_%d', seed, c), model, t, options, 'accept');
  endfor
endfunction

function cases = step_time_cases (count, seed)
  % Seeded random Stage-1 models as random_cases makes them, with Time used
  % directly and one more Step whose time is one of the output times (the
  % per-model C evaluates there with left = 1): Time is constant on some
  % path, and the C library calls on it (at least the tanh of the
  % Integrator feedback) are refused (R9).  test_ob_engine also runs some
  % of them with the rule off (evidence, reported only).
  state = rand ('state');
  rand ('state', seed + 104729);
  randn_state = randn ('state');
  randn ('state', seed + 104729);
  unwind = onCleanup (@() restore_random (state, randn_state));
  cases = struct ('name', {}, 'model', {}, 't', {}, 'options', {}, 'expect', {});
  for c = 1:count
    [model, t, options] = random_model (false, true);
    model.blocks(end+1) = B ('Step', [t(randi (numel (t))) random_values([1 2])], 'grid step');
    cases(end+1) = entry (sprintf ('random3_%d_%d', seed, c), model, t, options, 'R9');
  endfor
endfunction

function restore_random (state, randn_state)
  rand ('state', state);
  randn ('state', randn_state);
endfunction

function [model, t, options] = random_model (stage2, raw_time = false)
  shapes = {[1 1], [1 1], [1 1], [1 1], [1 1], [1 1], [1 1], [2 1], [1 3], [2 3]};
  shape = shapes{randi (numel (shapes))};
  blocks = [B('Time', [], 't')];
  edges = zeros (0, 4);
  % Signals: id, shape, dynamic (class D of the constant-libm rule: it
  % depends on time on every path; an Integrator output is not: it is the
  % literal initial condition on the per-model initialization path).
  signals = struct ('id', 1, 'shape', [1 1], 'dynamic', true);
  states = randi ([1 3]);
  integrators = zeros (1, states);
  for k = 1:states
    blocks(end+1) = B ('Integrator', random_values (shape) * 0.5, sprintf ('x%d', k));
    integrators(k) = numel (blocks);
    signals(end+1) = struct ('id', numel (blocks), 'shape', shape, 'dynamic', false);
  endfor
  count = randi ([3 12]);
  clocked = zeros (0, 3);
  tables = {};
  for k = 1:count
    kind = randi (11 + 6 * stage2);
    pick = signals(randi (numel (signals)));
    inputs = pick.id;
    out = pick.shape;
    dynamic = pick.dynamic;
    switch (kind)
      case 1
        blocks(end+1) = B ('Constant', random_values (pick.shape), 'c');
        inputs = []; dynamic = false;
      case 2
        blocks(end+1) = B ('Step', [rand()*3 random_values([1 2])], 'u');
        inputs = []; out = [1 1]; dynamic = false;
      case 3
        g = random_values ([1 1]);
        if (rand () < 0.3 && prod (pick.shape) > 1 && pick.shape(1) > 1)
          g = random_values (pick.shape(1) * [1 1]);
        endif
        blocks(end+1) = B ('Gain', g, 'g');
      case 4
        other = same_shape (signals, pick.shape);
        blocks(end+1) = B ('Sum', [], 's');
        inputs(2) = other;
        dynamic = pick.dynamic || signal_dynamic (signals, other);
      case 5
        scalar = same_shape (signals, [1 1]);
        blocks(end+1) = B ('Product', [], 'p');
        inputs(2) = scalar;
        dynamic = pick.dynamic || signal_dynamic (signals, scalar);
      case 6
        lo = random_values ([1 1]); hi = lo + abs (random_values ([1 1]));
        blocks(end+1) = B ({'Saturation', 'Dead Zone'}{randi(2)}, [lo hi], 'lim');
        dynamic = false;
      case 7
        control = same_shape (signals, [1 1]);
        other = same_shape (signals, pick.shape);
        blocks(end+1) = B ('Switch', random_values ([1 1]), 'sw');
        inputs = [pick.id control other];
        dynamic = false;
      case 8
        names = {'abs', 'floor', 'ceil', 'round', 'sign', 'uminus', 'sqrt'};
        name = names{randi (numel (names))};
        if (strcmp (name, 'sqrt'))
          blocks(end+1) = B ('Function', [], 'abs');
          edges(end+1, :) = [pick.id 1 numel(blocks) 1];
          inputs = numel (blocks);
        endif
        blocks(end+1) = B ('Function', [], name);
        dynamic = dynamic && ! strcmp (name, 'sign');
      case 9
        dynamics = signals([signals.dynamic]);
        pick = dynamics(randi (numel (dynamics)));
        inputs = pick.id; out = pick.shape; dynamic = true;
        names = {'sin', 'cos', 'atan', 'tanh'};
        blocks(end+1) = B ('Function', [], names{randi(numel (names))});
      case 10
        names = {'min', 'max', 'plus', 'minus', 'times'};
        name = names{randi (numel (names))};
        other = same_shape (signals, pick.shape);
        blocks(end+1) = B ('Function', [], name);
        inputs(2) = other;
        if (any (strcmp (name, {'min', 'max'})))
          dynamic = pick.dynamic && signal_dynamic (signals, other);
        else
          dynamic = pick.dynamic || signal_dynamic (signals, other);
        endif
      case {12, 13, 14}
        % Unit Delay, Discrete Integrator, Rate Transition: a literal
        % initial output (not dynamic), random explicit or inherited rate.
        types = {'Unit Delay', 'Discrete Integrator', 'Rate Transition'};
        blocks(end+1) = B (types{kind - 11}, random_values (pick.shape), 'z');
        if (rand () < 0.6)
          periods = [0.1 0.25 0.3 0.07 (0.05 + rand())];
          period = periods(randi (numel (periods)));
          phase = (rand () < 0.5) * rand () * period;
          clocked(end+1, :) = [numel(blocks) period phase];
        endif
        dynamic = false;
      case 15
        % Limited Integrator: random bounds (infinite, equal, signed zero)
        % and reset mode, the reset signal a random scalar.
        initial = random_values (pick.shape);
        lower = -abs (random_values ([1 1]));
        upper = abs (random_values ([1 1]));
        r = rand ();
        if (r < 0.2), lower = -Inf;
        elseif (r < 0.3), upper = Inf;
        elseif (r < 0.4), upper = lower;
        endif
        modes = {'none', 'rising', 'falling', 'either', 'level', 'level hold'};
        mode = modes{randi (numel (modes))};
        blocks(end+1) = B ('Limited Integrator', struct ('initial', initial, 'lower', lower, ...
                                                         'upper', upper, 'reset', mode), 'li');
        if (! strcmp (mode, 'none')), inputs(2) = same_shape (signals, [1 1]); endif
        dynamic = false;
      case 16
        % A root Inport with a random table of the picked shape: 1..6
        % knots (zoh or linear, duplicated knots, zero_after) or a
        % repeating zoh table; a static table is not dynamic.
        rows = randi ([1 6]);
        first = (rand () - 0.5) * 4;
        values = random_values ([rows prod(pick.shape)]);
        if (rand () < 0.25 && rows > 1)
          step = 0.05 + rand () * 0.4;
          signal = ob_input_signal (struct ('t', first + (0:rows-1)' * step, 'values', values, ...
                                            'shape', pick.shape, 'repeat_step', step));
        else
          gaps = rand (rows - 1, 1) * 0.6;
          gaps(rand (rows - 1, 1) < 0.15) = 0;
          methods = {'zoh', 'linear'};
          signal = ob_input_signal (first + cumsum ([0; gaps]), values, pick.shape, ...
                                    methods{randi(2)}, rand () < 0.3);
        endif
        tables{end+1} = signal;
        blocks(end+1) = B ('Inport', numel (tables), 'u');
        inputs = []; dynamic = false;
      case 17
        % Transport Delay: a random delay (a few shorter than the output
        % steps), scalar or full initial output; the initial output is a
        % literal on some path (not dynamic).
        delays = [0.05 0.1 0.25 0.3 0.7 (0.02 + rand())];
        initial = random_values ([1 1]);
        if (rand () < 0.5), initial = random_values (pick.shape); endif
        blocks(end+1) = B ('Transport Delay', struct ('delay', delays(randi (numel (delays))), ...
                                                      'initial', initial), 'd');
        dynamic = false;
      otherwise
        names = {'sum', 'min', 'max', 'vec'};
        name = names{randi (numel (names))};
        blocks(end+1) = B ('Function', [], name);
        out = reduced_shape (name, pick.shape);
    endswitch
    id = numel (blocks);
    for port = 1:numel (inputs)
      edges(end+1, :) = [inputs(port) 1 id port];
    endfor
    signals(end+1) = struct ('id', id, 'shape', out, 'dynamic', dynamic);
  endfor
  % Integrator feedback: x' = -c x + tanh (a same-shaped dynamic signal).
  for k = 1:states
    x = integrators(k);
    blocks(end+1) = B ('Gain', -0.5 - rand (), 'damp');
    damp = numel (blocks);
    edges(end+1, :) = [x 1 damp 1];
    term = same_shape (signals([signals.dynamic]), shape);
    if (term == 1 && ! isequal (shape, [1 1]))
      % No dynamic signal of the state's shape: x t is one.
      blocks(end+1) = B ('Product', [], 'x t');
      term = numel (blocks);
      edges(end+1:end+2, :) = [x 1 term 1; 1 1 term 2];
    endif
    blocks(end+1) = B ('Function', [], 'tanh');
    bounded = numel (blocks);
    edges(end+1, :) = [term 1 bounded 1];
    blocks(end+1) = B ('Sum', [], 'dx');
    edges(end+1:end+3, :) = [damp 1 numel(blocks) 1; bounded 1 numel(blocks) 2; numel(blocks) 1 x 1];
  endfor
  blocks(end+1) = B ('Scope', [], 'out');
  edges(end+1, :) = [signals(end).id 1 numel(blocks) 1];
  if (! raw_time && (any (strcmp ({blocks.type}, 'Step')) || ! isempty (tables)))
    % Time is constant on some path of the per-model C once the model has
    % a Step or an input table (a literal time reaches ob_eval), so the
    % dynamic signals start from a user Function of time instead (computed
    % by Octave at run time: dynamic on every path).
    blocks(end+1) = B ('Function', [], 'ob_test_engine_pass');
    edges(edges(:, 1) == 1, 1) = numel (blocks);
    edges(end+1, :) = [1 1 numel(blocks) 1];
  endif
  model = struct ('blocks', blocks, 'edges', sortrows (edges, [3 4]));
  if (stage2)
    model.sample_times = zeros (numel (blocks), 2);
    model.sample_times(clocked(:, 1), :) = clocked(:, 2:3);
    if (! isempty (tables)), model.inputs = tables; endif
  endif
  t0 = (rand () - 0.5) * 4;
  t = t0 + cumsum ([0 0.02 + rand(1, randi ([2 30])) * 0.3]);
  if (rand () < 0.5)
    options = struct ('solver', 'rk4');
  else
    options = struct ('solver', 'ode45', 'reltol', 10^-(3 + 7 * rand ()), ...
                      'abstol', 10^-(5 + 6 * rand ()));
    if (rand () < 0.5), options.maxstep = 0.05 + rand (); endif
  endif
endfunction

function yes = signal_dynamic (signals, id)
  yes = signals([signals.id] == id).dynamic;
endfunction

function id = same_shape (signals, shape)
  % A random signal of the given shape (Time for [1 1] when nothing else).
  candidates = [signals(arrayfun (@(s) isequal (s.shape, shape), signals)).id];
  if (isempty (candidates)), id = 1; return; endif
  id = candidates(randi (numel (candidates)));
endfunction

function shape = reduced_shape (name, input)
  switch (name)
    case 'vec', shape = [prod(input) 1];
    otherwise
      shape = [1 1];
      if (input(1) > 1), shape(2) = input(2); endif
  endswitch
endfunction

function values = random_values (shape)
  % Finite doubles with occasional -0, tiny and huge magnitudes.
  values = randn (shape);
  for k = 1:numel (values)
    r = rand ();
    if (r < 0.05), values(k) = -0;
    elseif (r < 0.1), values(k) = 1e-300 * randn ();
    elseif (r < 0.12), values(k) = 1e3 * randn ();
    endif
  endfor
endfunction
