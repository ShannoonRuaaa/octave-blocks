function test_ob_octave_accelerate ()
  test_path_cleanup = ob_test_setup ();
  % ob_run with accelerate = 'octave' (1.2.0, opt-in): a generated,
  % session-cached Octave loop whose results are bit-identical to the
  % interpreted run.  Checks the option, every benchmark model and model
  % fixture against the interpreter with a bitwise comparison of every
  % result field, extra models for each supported block and path (Step and
  % delayed boundaries, inputs, controls, multiple-output Functions, models
  % without integrators, vector states), Function call counts, Functions
  % whose values change type or carry state, inline Function expressions
  % and inline scalar delay histories (which blocks info reports inlined,
  % same-instant merges, delayed jumps at output times, long histories, a
  % delay input that turns Inf), derivative errors (also the first of two
  % Integrators) and errors raised inside the generated loop, unsupported
  % models and times, and
  % the session cache (reuse, misses after model, start time, Function and
  % shadowing edits, a cleared function, the LRU bound).  Uses temporary
  % folders of test Functions and removes them afterwards.
  functions = tempname (); mkdir (functions);
  write_function (functions, 'ob_oct_counter', ['persistent count' "\n" ...
                  '  if (isempty (count)), count = 0; endif' "\n" ...
                  '  if (nargin == 0), y = count; count = 0; return; endif' "\n" ...
                  '  count += 1;' "\n" '  y = -u;']);
  write_function (functions, 'ob_oct_late_single', ...
                  'if (a > 0.45), y = single (-b); else y = -b; endif', 'y', 'a, b');
  write_function (functions, 'ob_oct_fail_id', ...
                  ['if (u > 0.55), error (''ob_oct:too_large'', ''ob_oct_fail_id: input %g is too large'', u); endif' ...
                   "\n" '  y = 1 - u;']);
  write_function (functions, 'ob_oct_fail_plain', ...
                  ['if (u > 0.55), error (''ob_oct_fail_plain: input %g is too large'', u); endif' ...
                   "\n" '  y = 1 - u;']);
  write_function (functions, 'ob_oct_inf_late', 'y = u; if (u > 0.45), y = Inf; endif');
  write_function (functions, 'ob_oct_pair', ['a = 2 * u;' "\n" '  b = -u;'], '[a, b]');
  write_function (functions, 'ob_oct_edit', 'y = -u;');
  write_function (functions, 'ob_oct_late_count', ['persistent n' "\n" ...
                  '  if (isempty (n)), n = 0; endif' "\n" ...
                  '  if (nargin == 0), y = n; n = 0; return; endif' "\n" ...
                  '  n += 1;' "\n" '  y = -b + 1e-6 * n;' "\n" ...
                  '  if (a > 0.45), y = single (y); endif'], 'y', 'a, b');
  write_function (functions, 'ob_oct_complex_late', 'y = -u; if (u > 0.45), y = complex (y, 1); endif');
  write_function (functions, 'ob_oct_shadow', 'y = -u;');
  % One arithmetic assignment each (inlined when the inputs are double
  % scalars), and one that calls a builtin (always feval).
  write_function (functions, 'ob_oct_pure', 'y = 0.5 * u .^ 2 - u / 3;');
  write_function (functions, 'ob_oct_root', 'y = (1 + u.^2) .^ 0.5 - 1;');
  write_function (functions, 'ob_oct_mix', 'y = a*b - 2^-1 * a;', 'y', 'a, b');
  write_function (functions, 'ob_oct_pole', 'y = 1 ./ (u - 0.5);');
  write_function (functions, 'ob_oct_sine', 'y = sin (u);');
  shadow = tempname (); mkdir (shadow);
  addpath (functions);
  rehash ();
  B = @(type, value, name) struct ('type', type, 'value', value, 'name', name, 'x', 0, 'y', 0);
  octave = struct ('accelerate', 'octave');
  checked = 0; generated = 0;
  unwind_protect
    % (1) The option: 'octave' (single- or double-quoted, case-sensitive)
    % is kept as given; anything else raises octave_blocks:InvalidOption.
    assert (strcmp (ob_solver_options (octave).accelerate, 'octave'));
    assert (strcmp (ob_solver_options (struct ('accelerate', "octave")).accelerate, 'octave'));
    for bad = {'Octave', 'octave ', 'yes', 2, [1 1], ['oc'; 'ta']}
      [id, message] = failure (@() ob_solver_options (struct ('accelerate', bad{1})));
      assert (strcmp (id, 'octave_blocks:InvalidOption') && ! isempty (strfind (message, 'accelerate must be')), ...
              'bad accelerate value: %s %s', id, message);
    endfor
    [result, info] = ob_run (ob_oscillator (), 0:0.5:2, octave);
    assert (strcmp (result.solver_options.accelerate, 'octave') && ! result.accelerated);
    assert (isempty (result.accelerate_fallback) && strcmp (info.mode, 'octave'));
    fields = {'mode'; 'function'; 'reused'; 'defined'; 'generate_time'; 'run_time'; 'reason'; ...
              'inlined_functions'; 'inlined_delays'};
    assert (isequal (fieldnames (info), fields));
    assert (isequal (info.inlined_functions, zeros (1, 0)) && isequal (info.inlined_delays, zeros (1, 0)));
    [~, info] = ob_run (ob_oscillator (), 0:0.5:2);
    assert (strcmp (info.mode, 'interpreted') && isempty (info.reason));
    assert (isequal (fieldnames (info), fields));
    if (isempty (getenv ('OB_SKIP_ACCELERATOR')))
      % The second output of a C run, or of its 'auto' fallback.
      [result, info] = ob_run (ob_oscillator (), 0:0.5:2, struct ('accelerate', 'auto'));
      if (strcmp (info.mode, 'c'))
        assert (result.accelerated && ! isempty (info.function) && isempty (result.accelerate_fallback));
        assert (info.generate_time >= 0 && info.run_time >= 0 && islogical (info.reused));
      else
        assert (strcmp (info.mode, 'interpreted') && ! isempty (info.reason) && ! result.accelerated);
        assert (strcmp (info.reason, result.accelerate_fallback.message));
      endif
    endif
    % Output times that coincide as doubles (int64 beyond 2^53) are left to
    % the interpreter, which rejects them.
    same_failure ('int64 times', @() ob_run (ob_oscillator (), int64 ([9007199254740992 9007199254740993])), ...
                  @() ob_run (ob_oscillator (), int64 ([9007199254740992 9007199254740993]), octave));
    saved = [tempname() '.mat'];
    unwind_protect
      ob_save_model (saved, ob_oscillator (), [0 1 0.5], octave);
      [~, ~, loaded] = ob_load_model (saved);
      assert (strcmp (loaded.accelerate, 'octave'));
    unwind_protect_cleanup
      if (exist (saved, 'file')), unlink (saved); endif
    end_unwind_protect

    % (2) Every benchmark model: the seven flat ones run generated code to
    % the end; the zero-crossing and conditional ones are interpreted.
    supported = {'oscillator_rk4', 'oscillator_ode45', 'dde_rk4', 'dde_ode45', 'mackey_rk4', ...
                 'mackey_ode45', 'linear10_rk4'};
    for item = ob_benchmark_models ()
      info = compare (['benchmark ' item.name], item.model, item.t, item.options);
      checked += 1;
      if (any (strcmp (item.name, supported)))
        assert (strcmp (info.mode, 'octave'), '%s: expected a generated run (%s)', item.name, info.reason);
        generated += 1;
        % The delay benchmarks hold their scalar histories inline, and
        % Mackey-Glass evaluates its Function (0.2 * z ./ (1 + z.^10))
        % inline.
        delays = strncmp (item.name, 'dde', 3) || strncmp (item.name, 'mackey', 6);
        assert (numel (info.inlined_delays) == delays, '%s: inlined delays', item.name);
        assert (numel (info.inlined_functions) == strncmp (item.name, 'mackey', 6), ...
                '%s: inlined Functions', item.name);
      else
        assert (strcmp (info.mode, 'interpreted') && ! isempty (info.reason), ...
                '%s: expected an interpreted fallback', item.name);
      endif
    endfor

    % (3) Every model fixture of every release (ode15s ones need IDA).
    root = fileparts (mfilename ('fullpath'));
    folder = fullfile (root, 'fixtures', 'models');
    before_fixtures = generated;
    releases = dir (folder);
    releases = releases([releases.isdir] & ! ismember ({releases.name}, {'.', '..'}));
    for r = 1:numel (releases)
      files = dir (fullfile (folder, releases(r).name, '*.expected.mat'));
      for f = 1:numel (files)
        name = strrep (files(f).name, '.expected.mat', '');
        expected = load (fullfile (folder, releases(r).name, files(f).name)).expected;
        if (strcmp (expected.solver, 'ode15s') && ! ob_ode15s_available ())
          continue;
        endif
        [model, ~, options] = ob_load_model (fullfile (folder, releases(r).name, [name '.mat']));
        info = compare (['fixture ' releases(r).name '/' name], model, expected.t, options);
        checked += 1;
        generated += strcmp (info.mode, 'octave');
      endfor
    endfor

    assert (generated > before_fixtures, 'No fixture ran generated code');

    % (4) Extra models, each with rk4 and ode45.
    models = struct ('name', {}, 'model', {}, 't', {});
    step.blocks = [B('Step', [0.25 0 1], 'Step') B('Integrator', 0, 'x') B('Scope', [], 'Scope')];
    step.edges = [1 2; 2 3];
    models(end+1) = struct ('name', 'step inside an interval', 'model', step, 't', 0:0.1:1);
    stepdelay.blocks = [B('Step', [0.25 0 1], 'Step') B('Transport Delay', [0.3 0], 'Delay') ...
                        B('Integrator', 0, 'x') B('Scope', [], 'Scope')];
    stepdelay.edges = [1 2; 2 3; 3 4];
    models(end+1) = struct ('name', 'step into a delay', 'model', stepdelay, 't', 0:0.1:2);
    models(end+1) = struct ('name', 'zoh input', 'model', ob_input_example (), 't', 0:0.1:1.5);
    linear = ob_input_example ();
    linear.inputs = {ob_input_signal([0; 0.35; 1], [0; 1; 0.5], [1 1], 'linear')};
    models(end+1) = struct ('name', 'linear input', 'model', linear, 't', 0:0.1:1.5);
    models(end+1) = struct ('name', 'controls', 'model', ob_control_example (), 't', 0:0.05:5);
    loop.blocks = [B('Time', [], 'Time') B('Saturation', [0 0.5], 'Clamp') B('Integrator', 0, 'x') ...
                   B('Dead Zone', [-0.1 0.1], 'Dead zone') B('Scope', [], 'Scope') ...
                   B('Constant', -1, 'Low') B('Switch', 0.2, 'Switch') B('Scope', [], 'Switched')];
    loop.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1; 4 1 5 1; 3 1 7 1; 1 1 7 2; 6 1 7 3; 7 1 8 1];
    models(end+1) = struct ('name', 'controls in a loop', 'model', loop, 't', 0:0.1:2);
    matrix.blocks = [B('Constant', [1 5], 'Pair') B('Saturation', [0 3], 'Clamp') B('Scope', [], 'Scope')];
    matrix.edges = [1 2; 2 3];
    models(end+1) = struct ('name', 'control of a matrix', 'model', matrix, 't', 0:0.5:1);
    product.blocks = [B('Constant', -2, 'Rate') B('Integrator', 1, 'x') B('Product', [], 'Product') ...
                      B('Scope', [], 'Scope')];
    product.edges = [2 1 3 1; 1 1 3 2; 3 1 2 1; 2 1 4 1];
    models(end+1) = struct ('name', 'product and constant', 'model', product, 't', 0:0.1:1);
    models(end+1) = struct ('name', 'multiple outputs', 'model', ob_multioutput_example (), 't', 0:0.5:2);
    pair.blocks = [B('Time', [], 'Time') B('Function', [], 'ob_oct_pair') B('Scope', [], 'Doubled') ...
                   B('Integrator', 1, 'x') B('Scope', [], 'Scope')];
    [pair.blocks.outputs] = deal ([]);
    pair.blocks(2).outputs = 2;
    pair.edges = [1 1 2 1; 2 1 3 1; 2 2 4 1; 4 1 5 1];
    models(end+1) = struct ('name', 'Function outputs', 'model', pair, 't', 0:0.1:1);
    models(end+1) = struct ('name', 'no integrators', 'model', ob_example (), 't', 0:0.1:1);
    models(end+1) = struct ('name', 'Function only', 'model', ob_function_example (), 't', 0:0.1:2);
    delayonly.blocks = [B('Time', [], 'Time') B('Transport Delay', [0.3 -1], 'Delay') B('Scope', [], 'Scope')];
    delayonly.edges = [1 2; 2 3];
    models(end+1) = struct ('name', 'delay only', 'model', delayonly, 't', 0:0.1:1);
    stepped = delayonly; stepped.blocks(1) = B('Step', [0.25 0 1], 'Step');
    models(end+1) = struct ('name', 'step through a delay only', 'model', stepped, 't', 0:0.1:1);
    vector.blocks = [B('Integrator', [1; 2], 'x') B('Transport Delay', [0.2 0], 'Delay') ...
                     B('Gain', -1, 'Gain') B('Scope', [], 'Scope')];
    vector.edges = [1 2; 2 3; 3 1; 1 4];
    models(end+1) = struct ('name', 'vector delay', 'model', vector, 't', 0:0.05:1);
    counter.blocks = [B('Integrator', 1, 'x') B('Function', [], 'ob_oct_counter') B('Scope', [], 'Scope')];
    counter.edges = [1 2; 2 1; 1 3];
    models(end+1) = struct ('name', 'Function feedback', 'model', counter, 't', 0:0.1:2);
    single_rate.blocks = [B('Constant', single (-0.5), 'Rate') B('Integrator', 1, 'x') B('Scope', [], 'Scope')];
    single_rate.edges = [1 2; 2 3];
    models(end+1) = struct ('name', 'single derivative', 'model', single_rate, 't', 0:0.1:1);
    for k = 1:numel (models)
      for solver = {'rk4', 'ode45'}
        if (strcmp (models(k).name, 'vector delay') && strcmp (solver{1}, 'ode45'))
          info = compare (['extra ' models(k).name ' ' solver{1}], models(k).model, models(k).t, ...
                          struct ('solver', solver{1}));
          assert (strcmp (info.mode, 'interpreted'), 'vector ode45 states are interpreted');
        else
          info = compare (['extra ' models(k).name ' ' solver{1}], models(k).model, models(k).t, ...
                          struct ('solver', solver{1}));
          assert (strcmp (info.mode, 'octave'), '%s %s: expected a generated run (%s)', ...
                  models(k).name, solver{1}, info.reason);
          generated += 1;
          % Scalar delays of Step or Time inputs keep their histories inline.
          expected = any (strcmp (models(k).name, {'step into a delay', 'delay only', 'step through a delay only'}));
          assert (numel (info.inlined_delays) == expected, '%s %s: inlined delays', models(k).name, solver{1});
        endif
        checked += 1;
      endfor
    endfor

    % (4b) Inline Function expressions and inline scalar delay histories:
    % expected counts of inlined Functions and delays, each with rk4 and
    % ode45 (except a vector state).
    cases = struct ('name', {}, 'model', {}, 't', {}, 'functions', {}, 'delays', {});
    pure.blocks = [B('Integrator', 0.5, 'x') B('Function', [], 'ob_oct_pure') B('Scope', [], 'Scope')];
    pure.edges = [1 2; 2 1; 1 3];
    cases(end+1) = struct ('name', 'inlined Function', 'model', pure, 't', 0:0.1:3, 'functions', 1, 'delays', 0);
    root_model.blocks = [B('Time', [], 'Time') B('Function', [], 'ob_oct_root') B('Integrator', 0, 'x') ...
                         B('Scope', [], 'Scope')];
    root_model.edges = [1 2; 2 3; 3 4];
    cases(end+1) = struct ('name', 'inlined non-integer power', 'model', root_model, 't', 0:0.1:2, ...
                            'functions', 1, 'delays', 0);
    mix.blocks = [B('Time', [], 'Time') B('Integrator', 1, 'x') B('Function', [], 'ob_oct_mix') ...
                  B('Scope', [], 'Scope')];
    mix.edges = [1 1 3 1; 2 1 3 2; 3 1 2 1; 2 1 4 1];
    cases(end+1) = struct ('name', 'inlined two-input Function', 'model', mix, 't', 0:0.1:1, ...
                            'functions', 1, 'delays', 0);
    sine.blocks = [B('Integrator', 1, 'x') B('Function', [], 'ob_oct_sine') B('Gain', -1, 'Gain') ...
                   B('Scope', [], 'Scope')];
    sine.edges = [1 2; 2 3; 3 1; 1 4];
    cases(end+1) = struct ('name', 'Function calling a builtin', 'model', sine, 't', 0:0.1:2, ...
                            'functions', 0, 'delays', 0);
    cases(end+1) = struct ('name', 'Function with state', 'model', counter, 't', 0:0.1:2, ...
                            'functions', 0, 'delays', 0);
    called.blocks = [B('Integrator', 1, 'x') B('Function', [], 'ob_oct_sine') B('Transport Delay', [0.2 0], 'Delay') ...
                     B('Gain', -1, 'Gain') B('Scope', [], 'Scope')];
    called.edges = [1 2; 2 3; 3 4; 4 1; 1 5];
    cases(end+1) = struct ('name', 'delay of a called Function', 'model', called, 't', 0:0.1:2, ...
                            'functions', 0, 'delays', 0);
    expression = called; expression.blocks(2).name = 'ob_oct_pure'; expression.blocks(3).value = [0.2 0.1];
    cases(end+1) = struct ('name', 'delay of an inlined Function', 'model', expression, 't', 0:0.1:2, ...
                            'functions', 1, 'delays', 1);
    late_step = stepdelay; late_step.blocks(1).value = [0.7 0 1]; late_step.blocks(2).value = [0.45 0];
    cases(end+1) = struct ('name', 'step at an output time into a delay', 'model', late_step, 't', 0:0.1:2, ...
                            'functions', 0, 'delays', 1);
    near_jump = stepdelay; near_jump.blocks(2).value = [0.45 0];
    cases(end+1) = struct ('name', 'delayed jump at an output time', 'model', near_jump, 't', 0:0.1:2, ...
                            'functions', 0, 'delays', 1);
    long.blocks = [B('Time', [], 'Time') B('Transport Delay', [2 0], 'Delay') B('Integrator', 0, 'x') ...
                   B('Scope', [], 'Scope')];
    long.edges = [1 2; 2 3; 3 4];
    cases(end+1) = struct ('name', 'long delay history', 'model', long, 't', 0:0.01:6, 'functions', 0, 'delays', 1);
    lags.blocks = [B('Integrator', 1, 'x') B('Transport Delay', [1 1], 'Lag 1') B('Transport Delay', [0.3 1], 'Lag 2') ...
                   B('Gain', -1, 'Gain 1') B('Gain', 0.5, 'Gain 2') B('Sum', [], 'Sum') B('Scope', [], 'Scope')];
    lags.edges = [1 1 2 1; 1 1 3 1; 2 1 4 1; 3 1 5 1; 4 1 6 1; 5 1 6 2; 6 1 1 1; 1 1 7 1];
    cases(end+1) = struct ('name', 'two delays of one state', 'model', lags, 't', 0:0.05:4, 'functions', 0, 'delays', 2);
    mixed = vector;
    mixed.blocks = [mixed.blocks B('Step', [0.25 0 1], 'Step') B('Transport Delay', [0.3 0], 'Scalar delay') ...
                    B('Scope', [], 'Delayed step')];
    mixed.edges = [mixed.edges; 5 6; 6 7];
    cases(end+1) = struct ('name', 'scalar and vector delays', 'model', mixed, 't', 0:0.05:1, ...
                            'functions', 0, 'delays', 1);
    for k = 1:numel (cases)
      for solver = {'rk4', 'ode45'}
        if (strcmp (cases(k).name, 'scalar and vector delays') && strcmp (solver{1}, 'ode45')), continue; endif
        label = ['inline: ' cases(k).name ' ' solver{1}];
        info = compare (label, cases(k).model, cases(k).t, struct ('solver', solver{1}));
        assert (strcmp (info.mode, 'octave'), '%s: expected a generated run (%s)', label, info.reason);
        assert (numel (info.inlined_functions) == cases(k).functions, '%s: %d inlined Functions', ...
                label, numel (info.inlined_functions));
        assert (numel (info.inlined_delays) == cases(k).delays, '%s: %d inlined delays', ...
                label, numel (info.inlined_delays));
        checked += 1; generated += 1;
      endfor
    endfor
    % A delay input that becomes Inf (1 / 0 at t = 0.5, from an inlined
    % Function) raises shape_input's error at the same record; before 0.5
    % the run is generated with the Function and the delay inline.  Two
    % Integrators that blow up: the error of the first failing derivative.
    pole.blocks = [B('Time', [], 'Time') B('Function', [], 'ob_oct_pole') B('Transport Delay', [0.2 0], 'Delay') ...
                   B('Integrator', 0, 'x') B('Scope', [], 'Scope')];
    pole.edges = [1 2; 2 3; 3 4; 4 5];
    blowups.blocks = [B('Integrator', 1, 'x') B('Product', [], 'x squared') B('Integrator', 2, 'y') ...
                      B('Product', [], 'y squared') B('Scope', [], 'Scope')];
    blowups.edges = [1 1 2 1; 1 1 2 2; 2 1 1 1; 3 1 4 1; 3 1 4 2; 4 1 3 1; 1 1 5 1];
    for solver = {'rk4', 'ode45'}
      options = struct ('solver', solver{1});
      info = compare (['inline: pole before 0.5 ' solver{1}], pole, [0 0.25 0.4], options);
      assert (strcmp (info.mode, 'octave') && numel (info.inlined_functions) == 1 ...
              && numel (info.inlined_delays) == 1, 'pole: expected the Function and the delay inline');
      same_failure (['inline: Inf into a delay ' solver{1}], @() ob_run (pole, [0 0.25 0.5 0.75 1], options), ...
                    @() ob_run (pole, [0 0.25 0.5 0.75 1], setfield (options, 'accelerate', 'octave')));
      [~, message] = failure (@() ob_run (pole, [0 0.25 0.5 0.75 1], setfield (options, 'accelerate', 'octave')));
      assert (! isempty (strfind (message, 'input must be a finite real matrix')), 'pole: %s', message);
    endfor
    % (ode45 would take thousands of steps towards the singularity.)
    require_generated (blowups, 'rk4');
    same_failure ('two blow-ups rk4', @() ob_run (blowups, 0:0.1:3), @() ob_run (blowups, 0:0.1:3, octave));

    % (5) User Functions are called as often as by the interpreter.
    for solver = {'rk4', 'ode45'}
      options = struct ('solver', solver{1});
      ob_oct_counter ();
      ob_run (counter, 0:0.1:2, options);
      calls = ob_oct_counter ();
      options.accelerate = 'octave';
      [~, info] = ob_run (counter, 0:0.1:2, options);
      assert (strcmp (info.mode, 'octave'));
      assert (ob_oct_counter () == calls && calls > 0, 'Function call counts differ (%s)', solver{1});
    endfor

    % (6) A Function that starts returning single precision into an
    % Integrator mid-interval (the interpreter's cell arithmetic, single
    % states afterwards), also with a call counter in its value, so that
    % any extra or missing call changes every later value; and derivatives
    % the interpreter rejects (nonfinite, complex), raised with its error
    % at the same evaluation.
    late.blocks = [B('Time', [], 'Time') B('Integrator', 1, 'x') B('Function', [], 'ob_oct_late_single') ...
                   B('Scope', [], 'Scope')];
    late.edges = [1 1 3 1; 2 1 3 2; 3 1 2 1; 2 1 4 1];
    counted = late; counted.blocks(3).name = 'ob_oct_late_count';
    for solver = {'rk4', 'ode45'}
      info = compare (['single Function ' solver{1}], late, 0:0.1:1, struct ('solver', solver{1}));
      assert (strcmp (info.mode, 'octave'), 'single-precision Function: expected a generated run');
      info = compare (['counting single Function ' solver{1}], counted, 0:0.1:1, struct ('solver', solver{1}), ...
                      @() ob_oct_late_count ());
      assert (strcmp (info.mode, 'octave'), 'counting Function: expected a generated run');
      ob_oct_late_count ();
      ob_run (counted, 0:0.1:1, struct ('solver', solver{1}));
      calls = ob_oct_late_count ();
      ob_run (counted, 0:0.1:1, struct ('solver', solver{1}, 'accelerate', 'octave'));
      assert (ob_oct_late_count () == calls, 'counting Function: call counts differ (%s)', solver{1});
      for name = {'ob_oct_inf_late', 'ob_oct_complex_late'}
        nonfinite = struct ();
        nonfinite.blocks = [B('Time', [], 'Time') B('Function', [], name{1}) B('Integrator', 0, 'x') ...
                            B('Scope', [], 'Scope')];
        nonfinite.edges = [1 2; 2 3; 3 4];
        require_generated (nonfinite, solver{1});
        same_failure ([name{1} ' derivative ' solver{1}], @() ob_run (nonfinite, 0:0.1:1, struct ('solver', solver{1})), ...
                      @() ob_run (nonfinite, 0:0.1:1, struct ('solver', solver{1}, 'accelerate', 'octave')));
      endfor
    endfor
    square.blocks = [B('Integrator', 1, 'x') B('Product', [], 'Square') B('Scope', [], 'Scope')];
    square.edges = [1 1 2 1; 1 1 2 2; 2 1 1 1; 1 1 3 1];
    require_generated (square, 'rk4');
    same_failure ('blow-up rk4', @() ob_run (square, 0:0.1:3), ...
                  @() ob_run (square, 0:0.1:3, octave));

    % (7) Errors raised by Functions inside the generated loop.
    for name = {'ob_oct_fail_id', 'ob_oct_fail_plain'}
      failing.blocks = [B('Time', [], 'Time') B('Function', [], name{1}) B('Integrator', 0, 'x') ...
                        B('Scope', [], 'Scope')];
      failing.edges = [1 2; 2 3; 3 4];
      for solver = {'rk4', 'ode45'}
        require_generated (failing, solver{1});
        id = same_failure ([name{1} ' ' solver{1}], @() ob_run (failing, 0:0.1:1, struct ('solver', solver{1})), ...
                           @() ob_run (failing, 0:0.1:1, struct ('solver', solver{1}, 'accelerate', 'octave')));
        assert (strcmp (id, ifelse_text (strcmp (name{1}, 'ob_oct_fail_id'), 'ob_oct:too_large', '')));
      endfor
    endfor
    inf_input.blocks = [B('Time', [], 'Time') B('Function', [], 'ob_oct_inf_late') ...
                        B('Saturation', [0 3], 'Clamp') B('Scope', [], 'Scope')];
    inf_input.edges = [1 2; 2 3; 3 4];
    require_generated (inf_input, 'rk4');
    same_failure ('Inf into a control', @() ob_run (inf_input, 0:0.1:1), @() ob_run (inf_input, 0:0.1:1, octave));

    % (8) The session cache.
    model = ob_oscillator (); model.blocks(3).value = -1.25;
    t = 0:0.01:2;
    [first, one] = ob_run (model, t, octave);
    [second, two] = ob_run (model, t, octave);
    assert (two.reused && strcmp (two.function, one.function) && ! two.defined);
    assert (isempty (difference (first, second, 'repeat')));
    model.blocks(3).value = -1.5;
    [~, three] = ob_run (model, t, octave);
    assert (! three.reused && strcmp (three.function, one.function), 'a new gain is a new entry with the same code');
    compare ('cache: new gain', model, t, struct ());
    [~, later] = ob_run (model, 1 + t, octave);
    assert (! later.reused && strcmp (later.mode, 'octave'), 'a new start time is a new entry');
    compare ('cache: new start time', model, 1 + t, struct ());
    clear ('-f', one.function);
    [~, four] = ob_run (model, t, octave);
    assert (four.reused && four.defined, 'a cleared generated function is defined again');
    edit.blocks = [B('Integrator', 1, 'x') B('Function', [], 'ob_oct_edit') B('Scope', [], 'Scope')];
    edit.edges = [1 2; 2 1; 1 3];
    [~, before] = ob_run (edit, t, octave);
    pause (1.1);   % a new modification time, so that Octave reloads the file
    write_function (functions, 'ob_oct_edit', 'y = -2 * u;');
    rehash (); clear ob_oct_edit;
    [edited, after] = ob_run (edit, t, octave);
    assert (! after.reused && strcmp (after.mode, 'octave'), 'an edited Function file is a new entry');
    compare ('cache: edited Function', edit, t, struct ());
    assert (abs (ob_scope_data (edited, 3)(end) - exp (-4)) < 1e-6, 'the edited Function was not used');
    % A file of the same name earlier on the path shadows the Function.
    shadowed = edit; shadowed.blocks(2).name = 'ob_oct_shadow';
    [~, before] = ob_run (shadowed, t, octave);
    write_function (shadow, 'ob_oct_shadow', 'y = -3 * u;');
    addpath (shadow);
    rehash ();
    [result, after] = ob_run (shadowed, t, octave);
    assert (! after.reused && strcmp (after.mode, 'octave'), 'a shadowing Function file is a new entry');
    assert (abs (ob_scope_data (result, 3)(end) - exp (-6)) < 1e-6, 'the shadowing Function was not used');
    compare ('cache: shadowed Function', shadowed, t, struct ());
    % An inlined Function named like a subfunction of ob_octave_codegen:
    % the key holds the text of the user's file, which an edit changes.
    write_function (functions, 'slope_lines', 'y = -u;');
    rehash ();
    homonym = edit; homonym.blocks(2).name = 'slope_lines';
    [result, before] = ob_run (homonym, t, octave);
    assert (strcmp (before.mode, 'octave') && numel (before.inlined_functions) == 1, ...
            'slope_lines: expected an inlined Function (%s)', before.reason);
    assert (abs (ob_scope_data (result, 3)(end) - exp (-2)) < 1e-6, 'slope_lines: wrong result');
    pause (1.1);
    write_function (functions, 'slope_lines', 'y = -2 * u;');
    rehash (); clear slope_lines;
    [result, after] = ob_run (homonym, t, octave);
    assert (! after.reused && strcmp (after.mode, 'octave'), 'an edited Function named like a subfunction is a new entry');
    assert (abs (ob_scope_data (result, 3)(end) - exp (-4)) < 1e-6, 'the edited slope_lines was not used');
    compare ('cache: edited Function named like a subfunction', homonym, t, struct ());
    % The memo keeps the 64 most recently used entries.
    tiny = ob_example ();
    tiny.blocks(2).value = 1001;
    [~, oldest] = ob_run (tiny, [0 1], octave);
    for k = 1:64
      tiny.blocks(2).value = 1001 + k;
      ob_run (tiny, [0 1], octave);
    endfor
    tiny.blocks(2).value = 1001;
    [~, again] = ob_run (tiny, [0 1], octave);
    assert (! oldest.reused && ! again.reused, 'the least recently used entry is forgotten');
  unwind_protect_cleanup
    rmpath (functions);
    if (any (strcmp (strsplit (path (), pathsep ()), shadow))), rmpath (shadow); endif
    confirm = confirm_recursive_rmdir ();
    confirm_recursive_rmdir (false);
    rmdir (functions, 's');
    rmdir (shadow, 's');
    confirm_recursive_rmdir (confirm);
    clear ob_oct_counter ob_oct_late_single ob_oct_fail_id ob_oct_fail_plain ob_oct_inf_late ob_oct_pair ob_oct_edit;
    clear ob_oct_late_count ob_oct_complex_late ob_oct_shadow;
    clear ob_oct_pure ob_oct_root ob_oct_mix ob_oct_pole ob_oct_sine slope_lines;
  end_unwind_protect
  printf ('Generated Octave runs: %d models bit-identical to the interpreter (%d ran generated code)\n', ...
          checked, generated);
endfunction

function info = compare (label, model, t, options, reset = [])
  % Interpreted and accelerate = 'octave' runs of one model: every result
  % field bitwise equal (solver_options apart from accelerate), including
  % an empty accelerate_fallback, and info consistent with the mode.  RESET
  % (a handle, if any) runs before each run, to restart Function state.
  options.accelerate = false;
  if (! isempty (reset)), reset (); endif
  interpreted = ob_run (model, t, options);
  options.accelerate = 'octave';
  if (! isempty (reset)), reset (); endif
  [octave, info] = ob_run (model, t, options);
  assert (isequal (fieldnames (octave), fieldnames (interpreted)), '%s: result fields differ', label);
  for field = reshape (fieldnames (interpreted), 1, [])
    name = field{1};
    a = interpreted.(name); b = octave.(name);
    if (strcmp (name, 'solver_options'))
      assert (isequal (a.accelerate, false) && strcmp (b.accelerate, 'octave'), '%s: solver_options.accelerate', label);
      a = rmfield (a, 'accelerate'); b = rmfield (b, 'accelerate');
    endif
    text = difference (a, b, name);
    assert (isempty (text), '%s: %s', label, text);
  endfor
  assert (isempty (interpreted.accelerate_fallback) && isempty (octave.accelerate_fallback), ...
          '%s: accelerate_fallback', label);
  switch (info.mode)
    case 'octave'
      assert (isempty (info.reason) && ! isempty (info.function), '%s: generated run info', label);
    case 'interpreted'
      assert (! isempty (info.reason) && isempty (info.function), '%s: interpreted run info', label);
    otherwise
      error ('test_ob_octave_accelerate: %s: unexpected mode %s', label, info.mode);
  endswitch
  printf ('  %-48s %-11s %s\n', label, info.mode, info.reason);
endfunction

function text = difference (a, b, where)
  % '' when A and B are bitwise equal (class, size, sparsity, complexity,
  % field names in order and the bits of every float, so -0 and NaN
  % payloads count), otherwise where they first differ.
  text = '';
  if (! strcmp (class (a), class (b)))
    text = sprintf ('%s: class %s, %s', where, class (a), class (b)); return;
  endif
  if (! isequal (size (a), size (b)))
    text = sprintf ('%s: sizes differ', where); return;
  endif
  if (isstruct (a))
    names = fieldnames (a);
    if (! isequal (names, fieldnames (b)))
      text = sprintf ('%s: field names differ', where); return;
    endif
    for k = 1:numel (a)
      for f = 1:numel (names)
        text = difference (a(k).(names{f}), b(k).(names{f}), sprintf ('%s(%d).%s', where, k, names{f}));
        if (! isempty (text)), return; endif
      endfor
    endfor
  elseif (iscell (a))
    if (scalar_doubles (a) && scalar_doubles (b))
      if (! isequal (bits ([a{:}]), bits ([b{:}])))
        text = sprintf ('%s: values differ', where);
      endif
      return;
    endif
    for k = 1:numel (a)
      text = difference (a{k}, b{k}, sprintf ('%s{%d}', where, k));
      if (! isempty (text)), return; endif
    endfor
  elseif (isfloat (a))
    if (issparse (a) != issparse (b) || iscomplex (a) != iscomplex (b))
      text = sprintf ('%s: sparsity or complexity differs', where); return;
    endif
    a = full (a); b = full (b);
    if (! isequal (bits (real (a)), bits (real (b))) || ! isequal (bits (imag (a)), bits (imag (b))))
      text = sprintf ('%s: values differ', where);
    endif
  elseif (is_function_handle (a))
    if (! strcmp (func2str (a), func2str (b)))
      text = sprintf ('%s: function handles differ', where);
    endif
  elseif (! isequal (a, b))
    text = sprintf ('%s: values differ', where);
  endif
endfunction

function yes = scalar_doubles (c)
  yes = ! isempty (c) && all (cellfun ('isclass', c(:), 'double')) && all (cellfun ('prodofsize', c(:)) == 1) ...
        && all (cellfun ('isreal', c(:))) && ! any (cellfun (@issparse, c(:)));
endfunction

function b = bits (x)
  b = typecast (x(:), 'uint8');
endfunction

function require_generated (model, solver)
  % The generator's decision depends on the start time, not the stop
  % time. Check a safe prefix before exercising the failure.
  [~, info] = ob_run (model, [0 .1], struct ('solver', solver, 'accelerate', 'octave'));
  assert (strcmp (info.mode, 'octave'), 'Unexpected fallback: %s', info.reason);
endfunction

function id = same_failure (label, interpreted, octave)
  % Both calls fail with the same identifier and message.
  [id, message] = failure (interpreted);
  [other, text] = failure (octave);
  assert (! isempty (message), '%s: the interpreted run did not fail', label);
  assert (strcmp (id, other) && strcmp (message, text), ...
          '%s: interpreted %s "%s", generated %s "%s"', label, id, message, other, text);
  printf ('  %-48s same error: %s\n', label, message);
endfunction

function [id, message] = failure (callback)
  id = ''; message = '';
  try
    callback ();
  catch err
    id = err.identifier; message = err.message;
  end_try_catch
endfunction

function write_function (folder, name, body, outputs = 'y', inputs = 'u')
  fid = fopen (fullfile (folder, [name '.m']), 'w');
  fprintf (fid, "function %s = %s (%s)\n  %s\nendfunction\n", outputs, name, inputs, body);
  fclose (fid);
endfunction

function text = ifelse_text (condition, yes, no)
  if (condition), text = yes; else text = no; endif
endfunction
