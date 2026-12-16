function cases = ob_engine_cases (group = 'all', count = 25, seed = 1)
  % Models for the accelerate = 'engine' suite (test_ob_engine).
  %
  %   cases = ob_engine_cases (group, count, seed)
  %
  % group  'core' (hand-built op-coverage, parity and refusal models and the
  %        accepted benchmarks), 'benchmarks', 'examples', 'fixtures',
  %        'random' (count seeded random flat models), 'probe' (constant-libm
  %        patterns) or 'all' (everything but 'random' and 'probe')
  %
  % Each case has name, model, t, options and expect: 'accept' (the engine
  % runs it, bit-identical to accelerate = true), 'R1'..'R10' (refused by
  % the engine with that reason, see doc/CODEGEN.md), 'true' (refused with
  % accelerate = true's own message: the shared front end or require_subset)
  % or 'runtime' (both modes fail at run time with the same message); a
  % saved fixture without a recorded verdict has 'unrecorded' (a failure).
  % Needs ob_setup ('tests') and tests/benchmarks on the path.
  switch (group)
    case 'core', cases = core_cases ();
    case 'benchmarks', cases = benchmark_cases ();
    case 'examples', cases = example_cases ();
    case 'fixtures', cases = fixture_cases ();
    case 'random', cases = random_cases (count, seed);
    case 'probe', cases = probe_cases ();
    case 'all', cases = [benchmark_cases() core_cases() example_cases() fixture_cases()];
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
  % ob_benchmark_models with the engine verdicts of the Stage-1 subset.
  verdicts = struct ('oscillator_rk4', 'accept', 'oscillator_ode45', 'accept', ...
                     'linear10_rk4', 'accept', 'dde_rk4', 'R4', 'dde_ode45', 'R4', ...
                     'mackey_rk4', 'R3', 'mackey_ode45', 'R3', 'control_zc_ode45', 'R1', ...
                     'conditional_rk4', 'R1');
  cases = struct ('name', {}, 'model', {}, 't', {}, 'options', {}, 'expect', {});
  for c = ob_benchmark_models ()
    cases(end+1) = entry (c.name, c.model, c.t, c.options, verdicts.(c.name));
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
  user = ob_example ();
  user.blocks(2) = B ('Function', [], 'ob_demo_function');
  cases(end+1) = entry ('refuse_user_function', user, 0:0.1:1, rk4, 'R3');
  delay = ob_oscillator ();
  delay.blocks(end+1) = B ('Unit Delay', 0, 'z');
  delay.edges(end+1, :) = [1 5];
  cases(end+1) = entry ('refuse_unit_delay', delay, 0:0.1:1, rk4, 'R4');
  % Root input tables come with External Input blocks (R4 before R5).
  cases(end+1) = entry ('refuse_external_input', ob_input_example (), 0:0.1:1, rk4, 'R4');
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
  % sin (Time) with a Step split at a literal time, both solvers.
  split = libm_model ('Time', 'sin');
  split.blocks(end+1) = B ('Step', [0.4 0 1], 'u');
  split.blocks(end+1) = B ('Sum', [], 'x + u');
  n = numel (split.blocks);
  split.edges(split.edges(:, 1) == 3 & split.edges(:, 3) == 2, :) = [];
  split.edges(end+1:end+3, :) = [3 1 n 1; n-1 1 n 2; n 1 2 1];
  cases(end+1) = entry ('sin_time_split_rk4', split, t, rk4, 'accept');
  cases(end+1) = entry ('sin_time_split_ode45', split, t, struct ('solver', 'ode45'), 'accept');
  both = libm_model ('Time', 'sin');
  both.blocks(end+1) = B ('Function', [], 'cos');
  both.edges(end+1, :) = [4 1 numel(both.blocks) 1];
  cases(end+1) = entry ('sin_cos_same_signal', both, t, rk4, 'accept');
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
    'ob_function_example', {{'R3', 'R3'}}, ...
    'ob_gated_outputs_example', {{'R1', 'R1'}}, ...
    'ob_input_example', {{'R4', 'R4'}}, ...
    'ob_linear_system_example', {{'accept', 'accept'}}, ...
    'ob_multioutput_example', {{'R1', 'R1'}}, ...
    'ob_multirate_example', {{'R4', 'R4'}}, ...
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
  % implementation.
  verdicts = struct ('conditional', 'R1', 'resettable', 'R1', 'editor_example', 'accept', ...
                     'editor_oscillator', 'accept', 'ode45_oscillator', 'accept', ...
                     'command_api_lag', 'accept', 'command_api_substituted', 'accept', ...
                     'library_insert', 'accept', 'multirate', 'R4', 'command_api_backlash', 'R4', ...
                     'command_api_discrete', 'R4', 'external_input', 'R4', ...
                     'from_workspace_sampled', 'R4', 'input_signal', 'R4', 'moving_average', 'R4', ...
                     'ode15s_oscillator', 'R2');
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
    [model, t, options] = random_model ();
    cases(end+1) = entry (sprintf ('random_%d_%d', seed, c), model, t, options, 'accept');
  endfor
endfunction

function restore_random (state, randn_state)
  rand ('state', state);
  randn ('state', randn_state);
endfunction

function [model, t, options] = random_model ()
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
  for k = 1:count
    kind = randi (11);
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
  model = struct ('blocks', blocks, 'edges', sortrows (edges, [3 4]));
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
