function test_ob_external_inputs ()
  % External input data in the command API (doc/ROADMAP.md 1.0 target):
  % sim's LoadExternalInput/ExternalInput and the From Workspace block feed
  % root Inports with linear or held tables. Check interpolation, clock
  % hits, extrapolation, final hold and zero-after behavior against the
  % equivalent native model or closed form.
  test_path_cleanup = ob_test_setup ();
  root = fileparts (fileparts (mfilename ('fullpath')));
  addpath (fullfile (root, 'inst', 'simulink'));
  accelerate = isempty (getenv ('OB_SKIP_ACCELERATOR'));
  ob_simulink ('bdclose', 'all');
  t = [0 0.3 0.7 1.2 2]'; u1 = [1 -2 0.5 4 3]'; u2 = [0 1 1 -1 2]';
  assignin ('base', 'ext_data', [t u1 u2]);
  data.time = t; data.signals(1).values = u1; data.signals(2).values = u2;
  assignin ('base', 'ext_struct', data);
  assignin ('base', 'fw_data', [t u1 u2]);
  checked = 0;
  unwind_protect
    % Two root In1 ports fed by ExternalInput: a [t u] matrix and the
    % equivalent structure with time give the ob_input_signal result.
    new_system ('ext');
    add_block ('simulink/Sources/In1', 'ext/u1');
    add_block ('simulink/Sources/In1', 'ext/u2');
    add_block ('simulink/Math Operations/Gain', 'ext/G', 'Gain', '2');
    add_block ('simulink/Sinks/Out1', 'ext/y1');
    add_block ('simulink/Sinks/Out1', 'ext/y2');
    add_line ('ext', 'u1/1', 'y1/1'); add_line ('ext', 'u2/1', 'G/1'); add_line ('ext', 'G/1', 'y2/1');
    run = {'StopTime', '2', 'FixedStep', '0.1', 'LoadExternalInput', 'on'};
    out = sim ('ext', run{:}, 'ExternalInput', 'ext_data');
    expected = reference ('ext', {ob_input_signal(t, u1, [1 1], 'linear'), ...
                                  ob_input_signal(t, u2, [1 1], 'linear')}, out.tout);
    assert (isequal (out.yout, expected), 'ExternalInput matrix differs from the ob_input_signal model');
    assert (max (abs (out.yout(:, 1) - interp1 (t, u1, out.tout))) < 1e-12);
    checked += 1;
    structured = sim ('ext', run{:}, 'ExternalInput', 'ext_struct');
    assert (isequal (structured.yout, expected), 'ExternalInput structure differs from the matrix');
    checked += 1;
    jump = sim ('ext', [-1 0 0.5 1 1.5 2 3], 'LoadExternalInput', 'on', ...
                'ExternalInput', '[0 1 3; 0 2 4; 1 4 6; 1 8 2; 2 10 0; 2 12 1]');
    assert (jump.yout, [1 2 3 8 9 12 12; 6 8 10 4 2 2 2]', 1e-12);
    checked += 1;
    if (accelerate)
      fast = sim ('ext', run{:}, 'ExternalInput', 'ext_data', 'SimulationMode', 'accelerator');
      assert (fast.SimulationMetadata.Accelerated, 'ExternalInput model was not accelerated');
      assert (max (abs (fast.yout(:) - expected(:))) < 1e-12, 'accelerated ExternalInput run');
      checked += 1;
    endif
    % Before the first sample and after the last, Simulink extrapolates
    % linearly from the two nearest samples.
    out = sim ('ext', 'StartTime', '-0.3', 'StopTime', '3', 'FixedStep', '0.1', ...
               'LoadExternalInput', 'on', 'ExternalInput', 'ext_data');
    check_extrapolated (out.tout, out.yout(:, 1), t, u1, true);
    check_extrapolated (out.tout, out.yout(:, 2) / 2, t, u2, true);
    checked += 1;

    % Explicit output times, including times outside the model's default
    % [0, 10] interval, also set the workspace input extrapolation bounds.
    query = [-0.3 0 0.5 3 12];
    queried = sim ('ext', query, 'LoadExternalInput', 'on', 'ExternalInput', 'ext_data');
    assert (isequal (queried.tout, query(:)));
    check_extrapolated (queried.tout, queried.yout(:, 1), t, u1, true);
    check_extrapolated (queried.tout, queried.yout(:, 2) / 2, t, u2, true);
    checked += 1;
    if (accelerate)
      fast = sim ('ext', query, 'LoadExternalInput', 'on', 'ExternalInput', 'ext_data', 'SimulationMode', 'accelerator');
      assert (fast.SimulationMetadata.Accelerated, 'explicit-time ExternalInput model was not accelerated');
      assert (max (abs (fast.yout(:) - queried.yout(:))) < 1e-12, 'accelerated explicit-time ExternalInput run');
      checked += 1;
    endif

    % From Workspace, numbered after the In1 port: a vector signal of the
    % two data columns.
    new_system ('fw');
    add_block ('simulink/Sources/In1', 'fw/u');
    add_block ('simulink/Sources/From Workspace', 'fw/F', 'VariableName', 'fw_data');
    add_block ('simulink/Sinks/Out1', 'fw/y');
    add_block ('simulink/Sinks/Out1', 'fw/v');
    add_line ('fw', 'u/1', 'y/1'); add_line ('fw', 'F/1', 'v/1');
    assert (strcmp (get_param ('fw/F', 'BlockType'), 'FromWorkspace'));
    assert (strcmp (get_param ('fw/F', 'OutputAfterFinalValue'), 'Extrapolation'));
    out = sim ('fw', run{:}, 'ExternalInput', '[ext_data(:, 1) ext_data(:, 3)]');
    expected = reference ('fw', {ob_input_signal(t, u2, [1 1], 'linear'), ...
                                 ob_input_signal(t, [u1 u2], [2 1], 'linear')}, out.tout);
    assert (isequal (out.yout, expected), 'From Workspace differs from the ob_input_signal model');
    checked += 1;
    if (accelerate)
      fast = sim ('fw', run{:}, 'ExternalInput', '[ext_data(:, 1) ext_data(:, 3)]', 'SimulationMode', 'accelerator');
      assert (fast.SimulationMetadata.Accelerated, 'From Workspace model was not accelerated');
      assert (max (abs (fast.yout(:) - expected(:))) < 1e-12, 'accelerated From Workspace run');
      checked += 1;
    endif
    % After the final sample: extrapolated (the default) or held.
    queried = sim ('fw', query, 'LoadExternalInput', 'on', 'ExternalInput', '[ext_data(:, 1) ext_data(:, 3)]');
    check_extrapolated (queried.tout, queried.yout(:, 2), t, u1, true);
    check_extrapolated (queried.tout, queried.yout(:, 3), t, u2, true);
    checked += 1;
    late = {'StopTime', '3', 'FixedStep', '0.1', 'LoadExternalInput', 'on', 'ExternalInput', 'ext_data(:, 1:2)'};
    out = sim ('fw', late{:});
    check_extrapolated (out.tout, out.yout(:, 2), t, u1, true);
    check_extrapolated (out.tout, out.yout(:, 3), t, u2, true);
    set_param ('fw/F', 'OutputAfterFinalValue', 'Holding final value');
    out = sim ('fw', late{:});
    check_extrapolated (out.tout, out.yout(:, 2), t, u1, false);
    check_extrapolated (out.tout, out.yout(:, 3), t, u2, false);
    checked += 1;
    held = sim ('fw', query, 'LoadExternalInput', 'on', 'ExternalInput', 'ext_data(:, 1:2)');
    check_extrapolated (held.tout, held.yout(:, 2), t, u1, false);
    check_extrapolated (held.tout, held.yout(:, 3), t, u2, false);
    checked += 1;
    % The model behind the system carries the same tables (get_model).
    set_param ('fw', 'LoadExternalInput', 'on', 'ExternalInput', 'ext_data(:, 1:2)', 'StopTime', '2');
    [model, config] = ob_simulink ('get_model', 'fw');
    assert (isequal (model.inputs{2}, ob_input_signal (t, [u1 u2], [2 1], 'linear')));
    assert (isequal (config(2), 2));
    % A saved and reloaded system keeps the block (sim options such as
    % LoadExternalInput are not saved, as in a model file's run settings).
    folder = tempname (); mkdir (folder); file = fullfile (folder, 'fw.mat');
    save_system ('fw', file); close_system ('fw', 0); load_system (file);
    delete (file); rmdir (folder);
    assert (strcmp (get_param ('fw/F', 'BlockType'), 'FromWorkspace'));
    add_block ('simulink/Sources/In1', 'fw/w');
    assert (strcmp (get_param ('fw/w', 'Port'), '2'), 'a new In1 after From Workspace is port 2');
    delete_block ('fw/w');
    again = sim ('fw', late{:});
    assert (isequal (again.yout, out.yout), 'reloaded From Workspace run differs');

    % Time-last matrix samples, including linear extrapolation and final hold.
    a = [1 3 5; 2 4 6];
    frames.time = [0; 1];
    frames.signals.dimensions = [2 3];
    frames.signals.values = cat (3, a, 3*a);
    assignin ('base', 'ext_frames', frames);
    set_param ('fw/F', 'VariableName', 'ext_frames', 'OutputAfterFinalValue', 'Holding final value');
    set_param ('fw', 'LoadExternalInput', 'on', 'ExternalInput', 'ext_frames');
    model = ob_simulink ('get_model', 'fw');
    assert (model.inputs{1}.shape, [2 3]);
    assert (model.inputs{2}.shape, [2 3]);
    grid = [-0.5 0 0.25 1 1.5];
    want = {a .* reshape([0 1 1.5 3 4], 1, 1, []), a .* reshape([0 1 1.5 3 3], 1, 1, [])};
    out = sim ('fw', grid);
    assert (out.yout, want, 1e-12);
    checked += 1;
    if (accelerate)
      fast = sim ('fw', grid, 'SimulationMode', 'accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (fast.yout, want, 1e-12);
      checked += 1;
    endif
    % An offset source holds a shaped zero until the first hit. The
    % ordinary root input continues interpolating on the same output grid.
    set_param ('fw/F', 'SampleTime', '[0.5 0.125]', 'Interpolate', 'off');
    hits = [0 0.125 0.4 0.625 1 1.125 1.5];
    want = {a .* reshape(1 + 2*hits, 1, 1, []), a .* reshape([0 1 1 1 1 3 3], 1, 1, [])};
    out = sim ('fw', hits);
    assert (out.yout, want, 1e-12);
    checked += 1;
    if (accelerate)
      fast = sim ('fw', hits, 'SimulationMode', 'accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (fast.yout, want, 1e-12);
      checked += 1;
    endif
    untimed = frames; untimed.time = [];
    assignin ('base', 'ext_sequence', untimed);
    set_param ('fw/F', 'VariableName', 'ext_sequence', 'OutputAfterFinalValue', 'Cyclic repetition');
    want{2} = a .* reshape ([0 1 1 3 3 1 1], 1, 1, []);
    out = sim ('fw', hits);
    assert (out.yout, want, 1e-12);
    checked += 1;
    if (accelerate)
      fast = sim ('fw', hits, 'SimulationMode', 'accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (fast.yout, want, 1e-12);
      checked += 1;
    endif
    set_param ('fw/F', 'SampleTime', '0', 'Interpolate', 'on', ...
               'VariableName', 'ext_frames', 'OutputAfterFinalValue', 'Holding final value');
    frames.time = 0;
    frames.signals.values = a;
    assignin ('base', 'ext_frames', frames);
    out = sim ('fw', grid);
    assert (out.yout, repmat ({repmat(a, 1, 1, numel(grid))}, 1, 2));
    checked += 1;
    frames.signals.dimensions = [3 2];
    assignin ('base', 'ext_frames', frames);
    expect_id (@() sim ('fw', grid), 'ob_simulink:InvalidParameter', 'rows columns times');
    set_param ('fw', 'LoadExternalInput', 'off', 'ExternalInput', 'ext_data(:, 1:2)');

    % Data knots, source clock and requested outputs need not coincide.
    new_system ('sampled');
    add_block ('simulink/Sources/From Workspace', 'sampled/F', ...
               'VariableName', '[0.25 2; 0.75 4; 1.25 6]', ...
               'OutputAfterFinalValue', 'Holding final value', 'Interpolate', 'off');
    add_block ('simulink/Sinks/Out1', 'sampled/y');
    add_line ('sampled', 'F/1', 'y/1');
    grid = [0 0.25 0.4 0.6 0.75 1 1.3 1.6];
    out = sim ('sampled', grid);
    assert (out.yout(:)', [0 2 2 2 4 4 6 6]);
    set_param ('sampled/F', 'SampleTime', '0.5');
    set_param ('sampled', 'FixedStep', 'auto', 'StopTime', '2');
    [model, config] = ob_simulink ('get_model', 'sampled');
    assert (config(3), 0.5);
    want = [0 0 0 2 2 4 4 6];
    out = sim ('sampled', grid);
    assert (out.yout(:)', want);
    checked += 2;
    if (accelerate)
      fast = sim ('sampled', grid, 'SimulationMode', 'accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (fast.yout(:)', want);
      checked += 1;
    endif
    set_param ('sampled/F', 'Interpolate', 'on');
    out = sim ('sampled', grid);
    assert (out.yout(:)', [1 1 1 3 3 5 5 6], 1e-12);
    checked += 1;
    % The offset participates in the automatic step and shifts only the
    % source clock. Data timestamps stay in simulation time.
    set_param ('sampled/F', 'SampleTime', '[0.5 0.125]');
    [model, config] = ob_simulink ('get_model', 'sampled');
    assert (config(3), 0.125);
    assert (model.sample_times(end, :), [0.5 0.125]);
    want = [0 1.5 1.5 1.5 3.5 3.5 5.5 5.5];
    out = sim ('sampled', grid);
    assert (out.yout(:)', want, 1e-12);
    automatic = sim ('sampled');
    assert (automatic.yout(:)', [0 repelem([1.5 3.5 5.5 6], 4)], 1e-12);
    checked += 2;
    if (accelerate)
      fast = sim ('sampled', grid, 'SimulationMode', 'accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (fast.yout(:)', want, 1e-12);
      checked += 1;
    endif
    folder = tempname (); mkdir (folder); file = fullfile (folder, 'sampled.mat');
    save_system ('sampled', file); close_system ('sampled', 0); load_system (file);
    delete (file); rmdir (folder);
    again = sim ('sampled', grid);
    assert (again.yout, out.yout);
    add_block ('simulink/Continuous/Integrator', 'sampled/I');
    add_block ('simulink/Sinks/Out1', 'sampled/area');
    add_line ('sampled', 'F/1', 'I/1'); add_line ('sampled', 'I/1', 'area/1');
    area = sim ('sampled', grid, 'Solver', 'ode45');
    integral = 1.5 * max (grid - 0.125, 0) + 2 * max (grid - 0.625, 0) + 2 * max (grid - 1.125, 0);
    assert (area.yout(:, 2)', integral, 1e-7);
    checked += 1;
    set_param ('sampled/F', 'SampleTime', '0.5');
    area = sim ('sampled', grid, 'Solver', 'ode45');
    assert (area.yout(:, 2)', [0 0.25 0.4 0.8 1.25 2 3.5 5.1], 1e-7);
    checked += 2;

    % The final value is visible at the knot, but contributes no area
    % to the next integration interval, even when the output skips a knot.
    set_param ('sampled/F', 'SampleTime', '0', 'OutputAfterFinalValue', 'Setting to zero', ...
               'VariableName', '[0 2; 1 4]');
    grid = [0 0.5 1 1.25 2];
    for interpolation = {'on', 'off'}
      set_param ('sampled/F', 'Interpolate', interpolation{1});
      if (strcmp (interpolation{1}, 'on'))
        want = [2 3 4 0 0; 0 1.25 3 3 3]';
      else
        want = [2 2 4 0 0; 0 1 2 2 2]';
      endif
      for solver = {'ode4', 'ode45'}
        out = sim ('sampled', grid, 'Solver', solver{1});
        assert (out.yout, want, 1e-9);
        skipped = sim ('sampled', [0 0.5 2], 'Solver', solver{1});
        assert (skipped.yout, want([1 2 5], :), 1e-9);
        checked += 2;
        if (accelerate)
          fast = sim ('sampled', grid, 'Solver', solver{1}, 'SimulationMode', 'accelerator');
          assert (fast.SimulationMetadata.Accelerated);
          assert (fast.yout, want, 1e-9);
          checked += 1;
        endif
      endfor
    endfor
    set_param ('sampled/F', 'SampleTime', '0.5');
    out = sim ('sampled', [0 0.5 1 1.25 1.5 2]);
    assert (out.yout(:, 1)', [2 2 4 4 0 0]);
    checked += 1;

    % Exercise the shared continuous solver in an enabled subsystem and
    % its separate typed C exporter. Only the data port should go to zero.
    enabled = ob_conditional_example ();
    enabled.blocks(1).type = 'Inport'; enabled.blocks(1).value = 2;
    enabled.blocks(3).value.blocks(2).type = 'Integrator';
    enabled.inputs = {ob_input_signal(0, 1), ob_input_signal([0 1], [2; 4], [], 'linear', true)};
    options = struct ('solver', 'rk4');
    native = ob_run (enabled, grid, options);
    assert (ob_scope_data(native, 4)', [0 1.25 3 3 3], 1e-10);
    checked += 1;
    if (accelerate)
      compiled = ob_accelerate (enabled, grid, options);
      assert (ob_scope_data(compiled, 4)', [0 1.25 3 3 3], 1e-10);
      checked += 1;
    endif

    % A zero-after input whose last knot is a zero-crossing search origin.
    % ob_run reads the origin as outgoing flow, where the input is already
    % zero, so the Saturation upper guard starts below its limit and no
    % crossing is located. The C export must read the same side.
    clamp.blocks = struct ('type', {'Inport', 'Saturation', 'Integrator', 'Scope'}, ...
                           'value', {1, [-1 1], 0, []}, ...
                           'name', {'u', 'Clamp', 'x', 'Scope'}, ...
                           'x', {0.12, 0.35, 0.58, 0.81}, 'y', 0.55);
    clamp.edges = [1 2; 2 3; 3 4];
    clamp.inputs = {ob_input_signal([0 1], [2; 4], [], 'zoh', true)};
    grid = [0 0.5 1 1.5 2];
    for solver = {'rk4', 'ode45'}
      options = struct ('solver', solver{1}, 'zero_crossings', true, 'maxstep', 0.1);
      native = ob_run (clamp, grid, options);
      assert (isempty (native.events), sprintf ('%s: zero-after origin gave an event', solver{1}));
      assert (ob_scope_data(native, 2)', [1 1 1 0 0], 1e-12);
      assert (ob_scope_data(native, 3)', [0 0.5 1 1 1], 1e-9);
      checked += 1;
      if (accelerate)
        compiled = ob_accelerate (clamp, grid, options);
        assert (isempty (compiled.events), sprintf ('%s: C zero-after origin gave an event', solver{1}));
        assert (ob_scope_data(compiled, 2), ob_scope_data(native, 2), 1e-12);
        assert (ob_scope_data(compiled, 3), ob_scope_data(native, 3), 1e-9);
        checked += 1;
      endif
    endfor

    % A repeated timestamp represents a jump. The incoming and outgoing
    % ramps have different endpoints, even when a requested time skips it.
    set_param ('sampled/F', 'SampleTime', '0', 'Interpolate', 'on', ...
               'VariableName', '[0 1; 0 2; 1 4; 1 8; 2 10; 2 12]', ...
               'OutputAfterFinalValue', 'Extrapolation');
    grid = [0 0.5 1 1.5 2 2.5];
    want = [2 3 8 9 12 12; 0 1.25 3 7.25 12 18]';
    for solver = {'ode4', 'ode45'}
      out = sim ('sampled', grid, 'Solver', solver{1});
      assert (out.yout, want, 1e-9);
      skipped = sim ('sampled', [0 0.5 2.5], 'Solver', solver{1});
      assert (skipped.yout, want([1 2 6], :), 1e-9);
      checked += 2;
      if (accelerate)
        fast = sim ('sampled', grid, 'Solver', solver{1}, 'SimulationMode', 'accelerator');
        assert (fast.SimulationMetadata.Accelerated);
        assert (fast.yout, want, 1e-9);
        checked += 1;
      endif
    endfor
    set_param ('sampled/F', 'SampleTime', '1');
    out = sim ('sampled', grid);
    assert (out.yout(:, 1)', [2 2 8 8 12 12]);
    checked += 1;

    % Untimed input traces from MATLAB R2026b, ode4, fixed step 0.25.
    sequence.time = [];
    sequence.signals = struct ('values', [2; 4; 8], 'dimensions', 1);
    assignin ('base', 'ext_sequence', sequence);
    set_param ('sampled/F', 'VariableName', 'ext_sequence', 'SampleTime', '0.5', ...
               'Interpolate', 'off', 'OutputAfterFinalValue', 'Cyclic repetition');
    grid = 0:0.25:4;
    cycle = [2 2 4 4 8 8 2 2 4 4 8 8 2 2 4 4 8];
    % A native table must repeat even without a Rate Transition. Literal
    % decimal output times can differ from the clock by a rounding unit.
    periodic = ob_input_example ();
    periodic.inputs = {ob_input_signal((0:2)*0.1, [2; 4; 8])};
    periodic.inputs{1}.repeat_step = 0.1;
    decimals = [0 .1 .2 .3 .4 .5 .6 .7 .8 .9 1];
    expected = [2 4 8 2 4 8 2 4 8 2 4];
    assert (ob_input_value (periodic.inputs{1}, .3, true), 8);
    for solver = {'rk4', 'ode45'}
      options = struct ('solver', solver{1});
      native = ob_run (periodic, decimals, options);
      assert (ob_scope_data(native, 1)', expected);
      assert (ob_scope_data(native, 3)', [0 cumsum(expected(1:end-1))*0.1], 1e-9);
      checked += 1;
      if (accelerate)
        fast = ob_accelerate (periodic, [0 .1 1], options);
        assert (ob_scope_data(fast, 3)', [0 .2 4.4], 1e-9);
        checked += 1;
      endif
    endfor
    for offset = [0 0.25]
      set_param ('sampled/F', 'SampleTime', [0.5 offset]);
      want = [zeros(1, 4*offset) cycle(1:end-4*offset)];
      area = [0 cumsum(want(1:end-1)) * 0.25];
      out = sim ('sampled', grid);
      assert (out.yout, [want; area]', 1e-10);
      checked += 1;
      if (accelerate)
        fast = sim ('sampled', grid, 'SimulationMode', 'accelerator');
        assert (fast.SimulationMetadata.Accelerated);
        assert (fast.yout, [want; area]', 1e-10);
        checked += 1;
      endif
    endfor
    set_param ('sampled/F', 'OutputAfterFinalValue', 'Setting to zero');
    out = sim ('sampled', grid);
    assert (out.yout(:, 1)', [0 2 2 4 4 8 8 zeros(1, 10)]);
    set_param ('sampled/F', 'OutputAfterFinalValue', 'Holding final value');
    out = sim ('sampled', grid);
    assert (out.yout(:, 1)', [0 2 2 4 4 8*ones(1, 12)]);
    checked += 2;
    set_param ('sampled/F', 'SampleTime', '0');
    expect_id (@() sim ('sampled'), 'ob_simulink:InvalidParameter', 'discrete SampleTime');
    set_param ('sampled/F', 'SampleTime', '1', 'Interpolate', 'on');
    expect_id (@() sim ('sampled'), 'ob_simulink:InvalidParameter', 'Interpolate off');
    set_param ('sampled/F', 'VariableName', '[0 2; 1 3]', 'Interpolate', 'off', ...
               'OutputAfterFinalValue', 'Cyclic repetition');
    expect_id (@() sim ('sampled'), 'ob_simulink:InvalidParameter', 'structure without time');

    % Rejections.
    for invalid = {'[1 1]', '[1 -0.1]', '[0 0.1]', '[1; 0.1]', '[1 NaN]', '[Inf 0]', '[]'}
      expect_id (@() set_param ('fw/F', 'SampleTime', invalid{1}), 'ob_simulink:InvalidParameter', 'SampleTime');
    endfor
    expect_id (@() set_param ('fw/F', 'SampleTime', '-2'), 'ob_simulink:InvalidParameter', 'SampleTime');
    expect_id (@() set_param ('fw/F', 'Interpolate', 'maybe'), 'ob_simulink:InvalidParameter', 'Interpolate');
    expect_id (@() set_param ('fw/F', 'Interpolate', 'off', 'OutputAfterFinalValue', 'Extrapolation'), ...
               'ob_simulink:InvalidParameter', 'Interpolate');
    expect_id (@() set_param ('fw/F', 'OutputAfterFinalValue', 'Cyclic repetition'), ...
               'ob_simulink:InvalidParameter', 'OutputAfterFinalValue');
    expect_id (@() set_param ('fw/F', 'ZeroCross', 'on'), 'ob_simulink:UnknownParameter', 'ZeroCross');
    set_param ('fw/F', 'VariableName', 'ob_undefined_data');
    expect_id (@() sim ('fw'), 'ob_simulink:InvalidParameter', 'cannot be evaluated');
    set_param ('fw/F', 'VariableName', 'fw_data');
    expect_id (@() sim ('fw', 'LoadExternalInput', 'on', 'ExternalInput', 'ext_data'), 'ob_simulink:InvalidParameter', '2 data column(s) for 1 root In1');
    expect_id (@() sim ('fw', 'LoadExternalInput', 'on', 'ExternalInput', 'struct (''a'', 1)'), 'ob_simulink:UnsupportedFeature', 'Dataset');
    expect_id (@() sim ('fw', 'LoadExternalInput', 'on', 'ExternalInput', '[1 1; 0 2]'), 'ob_simulink:InvalidParameter', 'nondecreasing');
    expect_id (@() sim ('fw', 'LoadExternalInput', 'maybe'), 'ob_simulink:InvalidParameter', 'LoadExternalInput');
    checked += nested_sources (accelerate);
    checked += inherited_sources (accelerate);
    checked += virtual_clocks (accelerate);
    checked += reset_clocks (accelerate);
  unwind_protect_cleanup
    ob_simulink ('bdclose', 'all');
    evalin ('base', 'clear ext_data ext_struct fw_data ext_frames ext_sequence');
  end_unwind_protect
  printf ('External input data: %d ExternalInput/From Workspace runs matched ob_input_signal or closed form\n', checked);
endfunction

function checked = nested_sources (accelerate)
  checked = 0;
  % Two nested virtual boundaries, a public root port and same-named
  % sources at three depths. The private ports must never become editable.
  new_system ('layers');
  add_block ('simulink/Sources/In1', 'layers/u');
  add_block ('simulink/Sources/From Workspace', 'layers/F', 'VariableName', '[0 10; 2 10]');
  add_block ('simulink/Ports & Subsystems/Subsystem', 'layers/S');
  add_block ('simulink/Ports & Subsystems/Subsystem', 'layers/S/T');
  for name = {'layers/S', 'layers/S/T'}
    path = name{1};
    delete_line (path, 'In1/1', 'Out1/1');
    add_block ('simulink/Sources/From Workspace', [path '/F'], 'VariableName', '[0 1; 2 3]');
    add_block ('simulink/Math Operations/Add', [path '/A']);
    add_line (path, 'In1/1', 'A/1'); add_line (path, 'F/1', 'A/2');
  endfor
  add_line ('layers/S', 'A/1', 'T/1'); add_line ('layers/S', 'T/1', 'Out1/1');
  set_param ('layers/S/T/F', 'VariableName', '[0 0; 2 4]', 'SampleTime', '0.5');
  add_line ('layers/S/T', 'A/1', 'Out1/1');
  add_block ('simulink/Sinks/Out1', 'layers/y');
  add_block ('simulink/Sinks/Out1', 'layers/z');
  add_line ('layers', 'u/1', 'S/1'); add_line ('layers', 'S/1', 'y/1');
  add_line ('layers', 'F/1', 'z/1');
  grid = [0 0.25 0.75 1 1.25 2];
  args = {'LoadExternalInput', 'on', 'ExternalInput', '[0 3; 2 3]'};
  want = [4 + grid + floor(2*grid); 10*ones(size(grid))]';
  paths = find_system ('layers');
  out = sim ('layers', grid, args{:});
  assert (out.yout, want, 1e-12);
  assert (get_param ('layers/S', 'Ports')(1), 1);
  assert (get_param ('layers/S/T', 'Ports')(1), 1);
  assert (find_system ('layers'), paths);
  checked += 1;
  if (accelerate)
    fast = sim ('layers', grid, args{:}, 'SimulationMode', 'accelerator');
    assert (fast.SimulationMetadata.Accelerated);
    assert (fast.yout, want, 1e-12);
    checked += 1;
  endif
  folder = tempname (); mkdir (folder); file = fullfile (folder, 'layers.mat');
  unwind_protect
    save_system ('layers', file); close_system ('layers', 0); load_system (file);
    assert (find_system ('layers'), paths);
    again = sim ('layers', grid, args{:});
    assert (again.yout, want, 1e-12);
    checked += 1;
  unwind_protect_cleanup
    if (exist (file, 'file')), delete (file); endif
    rmdir (folder);
  end_unwind_protect
  % The adaptive solver must stop at the inner clock hits at 0.5 and 1.5,
  % even though neither is a requested output time.
  delete_line ('layers/S/T', 'A/1', 'Out1/1');
  add_block ('simulink/Continuous/Integrator', 'layers/S/T/I');
  add_line ('layers/S/T', 'A/1', 'I/1');
  add_line ('layers/S/T', 'I/1', 'Out1/1');
  n = floor (2*grid);
  integral = 4*grid + grid.^2/2 + n.*grid - n.*(n+1)/4;
  adaptive = sim ('layers', grid, args{:}, 'Solver', 'ode45');
  assert (adaptive.yout(:, 1)', integral, 1e-9);
  checked += 1;
  if (accelerate)
    fast = sim ('layers', grid, args{:}, 'Solver', 'ode45', 'SimulationMode', 'accelerator');
    assert (fast.SimulationMetadata.Accelerated);
    assert (fast.yout(:, 1)', integral, 1e-9);
    checked += 1;
  endif
  set_param ('layers/S/T/F', 'VariableName', 'ob_undefined_nested_input');
  expect_id (@() sim ('layers', grid, args{:}), 'ob_simulink:InvalidParameter', 'layers/S/T/F');

  % Recorded in Simulink R2026b with ode4. At activation (0.75) the
  % constant cannot publish before the next source hit (1.0). A timed
  % source uses absolute time; the untimed sequence starts at row one.
  new_system ('gated');
  add_block ('simulink/Ports & Subsystems/Enabled Subsystem', 'gated/S');
  delete_line ('gated/S', 'In1/1', 'Out1/1');
  add_block ('simulink/Sources/From Workspace', 'gated/S/F', 'VariableName', ...
             '[0 2; 0.5 4; 1 8; 1.5 16]', 'SampleTime', '0.5', ...
             'Interpolate', 'off', 'OutputAfterFinalValue', 'Holding final value');
  add_block ('simulink/Math Operations/Add', 'gated/S/A');
  add_line ('gated/S', 'In1/1', 'A/1'); add_line ('gated/S', 'F/1', 'A/2');
  add_line ('gated/S', 'A/1', 'Out1/1');
  add_block ('simulink/Sources/Constant', 'gated/u', 'Value', '10');
  add_block ('simulink/Sources/Step', 'gated/Gate', 'Time', '0.75');
  add_block ('simulink/Sinks/Out1', 'gated/y');
  add_line ('gated', 'u/1', 'S/1'); add_line ('gated', 'Gate/1', 'S/Enable');
  add_line ('gated', 'S/1', 'y/1');
  % The first two traces are the Simulink probes. The last two apply
  % the hold and zero policies to the same enabled sample schedule.
  policies = {'Holding final value', 'Cyclic repetition', 'Holding final value', 'Setting to zero'};
  traces = [0 0 0 0 18 18 26 26 26 26 26 26 26;
            0 0 0 0 12 12 14 14 18 18 12 12 14;
            0 0 0 0 12 12 14 14 18 18 18 18 18;
            0 0 0 0 12 12 14 14 18 18 10 10 10];
  for k = 1:rows (traces)
    if (k > 1)
      set_param ('gated/S/F', 'VariableName', 'ext_sequence', 'OutputAfterFinalValue', policies{k});
    endif
    out = sim ('gated', 0:0.25:3, 'Solver', 'ode4');
    assert (out.yout(:)', traces(k, :));
    checked += 1;
    if (accelerate)
      fast = sim ('gated', 0:0.25:3, 'Solver', 'ode4', 'SimulationMode', 'accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (fast.yout(:)', traces(k, :));
      checked += 1;
    endif
  endfor
endfunction

function checked = inherited_sources (accelerate)
  % Simulink R2026b, ode4 at 0.25 s. ext_sequence has rows 2, 4, 8.
  checked = 0;
  new_system ('inherited');
  set_param ('inherited', 'Solver', 'ode4', 'FixedStep', '0.25', 'StopTime', '2');
  add_block ('simulink/Sources/From Workspace', 'inherited/F', 'VariableName', 'ext_sequence', ...
             'SampleTime', '-1', 'Interpolate', 'off', 'OutputAfterFinalValue', 'Cyclic repetition');
  add_block ('simulink/Sinks/Out1', 'inherited/y');
  add_line ('inherited', 'F/1', 'y/1');
  out = sim ('inherited');
  assert (out.yout(:)', [2 4 8 2 4 8 2 4 8]);
  delete_line ('inherited', 'F/1', 'y/1');
  add_block ('simulink/Math Operations/Gain', 'inherited/G', 'Gain', '1');
  add_block ('simulink/Discrete/Unit Delay', 'inherited/D', 'SampleTime', '0.5');
  add_line ('inherited', 'F/1', 'G/1');
  add_line ('inherited', 'G/1', 'D/1');
  add_line ('inherited', 'D/1', 'y/1');
  out = sim ('inherited');
  assert (out.yout(:)', [0 0 2 2 4 4 8 8 2]);
  checked += 2;
  if (accelerate)
    fast = sim ('inherited', 'SimulationMode', 'accelerator');
    assert (fast.SimulationMetadata.Accelerated);
    assert (fast.yout, out.yout);
    checked += 1;
  endif
  add_block ('simulink/Continuous/Integrator', 'inherited/I');
  add_line ('inherited', 'G/1', 'I/1');
  % Continuous consumers dominate discrete clocks and require timestamps.
  expect_id (@() sim ('inherited'), 'ob_simulink:InvalidParameter', 'discrete SampleTime');
  delete_block ('inherited/D');
  add_line ('inherited', 'I/1', 'y/1');
  expect_id (@() sim ('inherited'), 'ob_simulink:InvalidParameter', 'discrete SampleTime');
  set_param ('inherited/F', 'VariableName', '[0 2; 1 4; 2 8]', 'Interpolate', 'on', ...
             'OutputAfterFinalValue', 'Holding final value');
  area = [0 0.5625 1.25 2.0625 3 4.125 5.5 7.125 9];
  for solver = {'ode4', 'ode45'}
    out = sim ('inherited', 'Solver', solver{1});
    assert (out.yout(:)', area, 1e-9);
    checked += 1;
  endfor

  % Irregular rising edges at 0.5, 1.5, 2 and 3.5 seconds. A timed
  % lookup reads the simulation clock. Untimed rows count trigger hits.
  new_system ('triggered');
  set_param ('triggered', 'Solver', 'ode4', 'FixedStep', '0.25', 'StopTime', '4');
  add_block ('simulink/Ports & Subsystems/Triggered Subsystem', 'triggered/S');
  delete_line ('triggered/S', 'In1/1', 'Out1/1');
  add_block ('simulink/Sources/From Workspace', 'triggered/S/F', ...
             'VariableName', '[0 2; 1 4; 2 8; 3 16]', 'SampleTime', '-1', ...
             'Interpolate', 'off', 'OutputAfterFinalValue', 'Holding final value');
  add_block ('simulink/Math Operations/Add', 'triggered/S/A');
  add_line ('triggered/S', 'In1/1', 'A/1'); add_line ('triggered/S', 'F/1', 'A/2');
  add_line ('triggered/S', 'A/1', 'Out1/1');
  add_block ('simulink/Sources/Constant', 'triggered/u', 'Value', '10');
  add_block ('simulink/Sources/From Workspace', 'triggered/Gate', ...
             'VariableName', '[0 0; 0.5 1; 0.75 0; 1.5 1; 1.75 0; 2 1; 2.25 0; 3.5 1]', ...
             'Interpolate', 'off', 'OutputAfterFinalValue', 'Holding final value', 'SampleTime', '0.25');
  add_block ('simulink/Sinks/Out1', 'triggered/y');
  add_line ('triggered', 'u/1', 'S/1'); add_line ('triggered', 'Gate/1', 'S/Trigger');
  add_line ('triggered', 'S/1', 'y/1');
  policies = {'Holding final value', 'Cyclic repetition', 'Holding final value', 'Setting to zero'};
  last = [26 12 18 10];
  for k = 1:numel (policies)
    if (k > 1)
      set_param ('triggered/S/F', 'VariableName', 'ext_sequence', 'OutputAfterFinalValue', policies{k});
    endif
    expected = [0 0 12 12 12 12 14 14 18 18 18 18 18 18 repmat(last(k), 1, 3)];
    out = sim ('triggered');
    assert (out.yout(:)', expected);
    checked += 1;
    if (accelerate)
      fast = sim ('triggered', 'SimulationMode', 'accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (fast.yout(:)', expected);
      checked += 1;
    endif
  endfor
  for invalid = {'0', '0.25'}
    set_param ('triggered/S/F', 'SampleTime', invalid{1});
    expect_id (@() sim ('triggered'), 'ob_simulink:InvalidParameter', 'must inherit SampleTime');
  endfor
endfunction

function checked = reset_clocks (accelerate)
  % Simulink R2026b. A rising reset at 1 s clears the delay to -5
  % without rewinding the sequence or clearing its between-hit value.
  checked = 0;
  new_system ('rst');
  set_param ('rst', 'Solver', 'ode4', 'FixedStep', '0.25', 'StopTime', '3');
  add_block ('simulink/Ports & Subsystems/Resettable Subsystem', 'rst/S');
  delete_line ('rst/S', 'In1/1', 'Out1/1');
  delete_block ('rst/S/In1');
  add_block ('simulink/Sources/From Workspace', 'rst/S/F', 'VariableName', 'ext_sequence', ...
             'Interpolate', 'off', 'OutputAfterFinalValue', 'Cyclic repetition');
  add_line ('rst/S', 'F/1', 'Out1/1');
  add_block ('simulink/Sources/Step', 'rst/T', 'Time', '1');
  add_line ('rst', 'T/1', 'S/Reset');
  add_block ('simulink/Sinks/Out1', 'rst/y');
  add_line ('rst', 'S/1', 'y/1');
  add_block ('simulink/Discrete/Unit Delay', 'rst/S/D', 'InitialCondition', '-5');
  add_block ('simulink/Sources/Constant', 'rst/S/C', 'Value', '10');
  add_block ('simulink/Sinks/Out1', 'rst/S/O', 'Port', '2');
  add_line ('rst/S', 'C/1', 'D/1');
  add_line ('rst/S', 'D/1', 'O/1');
  add_block ('simulink/Sinks/Out1', 'rst/z', 'Port', '2');
  add_line ('rst', 'S/2', 'z/1');
  % A reset between hits changes the next delay output, not the held one.
  delete_line ('rst/S', 'C/1', 'D/1');
  add_line ('rst/S', 'F/1', 'D/1');
  set_param ('rst/S/F', 'SampleTime', '0.25');
  aligned = [-5 -5 2 2 -5 -5 4 4 2 2 8 8 4];
  slow = [-5 -5 -5 -5 -5 -5 -5 -5 4 4 4 4 8];
  cases = {'0.5', '0.75', aligned;
           '0.5', '1', aligned;
           '[0.5 0.25]', '0.75', [0 -5 -5 -5 -5 2 2 8 8 4 4 2 2];
           '[0.5 0.25]', '1', [0 -5 -5 4 4 -5 -5 8 8 4 4 2 2];
           '1', '0.75', slow;
           '1', '1', slow};
  for k = 1:rows (cases)
    set_param ('rst/S/D', 'SampleTime', cases{k, 1});
    set_param ('rst/T', 'Time', cases{k, 2});
    expected = [2 4 8 2 4 8 2 4 8 2 4 8 2; cases{k, 3}]';
    out = sim ('rst');
    assert (out.yout, expected);
    checked += 1;
    if (accelerate)
      fast = sim ('rst', 'SimulationMode', 'accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (fast.yout, expected);
      checked += 1;
    endif
  endfor
  set_param ('rst/S/D', 'SampleTime', '-1');
  delete_line ('rst/S', 'F/1', 'D/1');
  add_line ('rst/S', 'C/1', 'D/1');
  rates = {'0.5', '[0.5 0.25]', '-1'};
  traces = [2 2 4 4 8 8 2 2 4 4 8 8 2;
            0 2 2 4 4 8 8 2 2 4 4 8 8;
            2 4 8 2 4 8 2 4 8 2 4 8 2];
  % Repeat the offset case through a virtual boundary with timestamped
  % data. Sampling at 0.75 must hold 4 through the reset at 1 s.
  traces(end+1, :) = [0 2 2 4 4 8 8 16 16 16 16 16 16];
  for k = 1:rows (traces)
    if (k <= numel (rates))
      set_param ('rst/S/F', 'SampleTime', rates{k});
    else
      delete_line ('rst/S', 'F/1', 'Out1/1');
      delete_block ('rst/S/F');
      add_block ('simulink/Ports & Subsystems/Subsystem', 'rst/S/V');
      delete_line ('rst/S/V', 'In1/1', 'Out1/1');
      delete_block ('rst/S/V/In1');
      add_block ('simulink/Sources/From Workspace', 'rst/S/V/F', ...
                 'VariableName', '[0 2; 0.5 4; 1 8; 1.5 16]', 'SampleTime', '[0.5 0.25]', ...
                 'Interpolate', 'off', 'OutputAfterFinalValue', 'Holding final value');
      add_line ('rst/S/V', 'F/1', 'Out1/1');
      add_line ('rst/S', 'V/1', 'Out1/1');
    endif
    expected = [traces(k, :); -5 10 10 10 -5 10 10 10 10 10 10 10 10]';
    out = sim ('rst');
    assert (out.yout, expected);
    checked += 1;
    if (accelerate)
      fast = sim ('rst', 'SimulationMode', 'accelerator');
      assert (fast.SimulationMetadata.Accelerated);
      assert (fast.yout, expected);
      checked += 1;
    endif
  endfor
endfunction

function checked = virtual_clocks (accelerate)
  % MATLAB R2026b, ode4, 0.25 s. The source in S drives a delay in
  % sibling V and a second delay at the root. The source must see both.
  checked = 0;
  new_system ('boundary');
  set_param ('boundary', 'Solver', 'ode4', 'FixedStep', '0.25', 'StopTime', '3');
  add_block ('simulink/Ports & Subsystems/Subsystem', 'boundary/S');
  delete_line ('boundary/S', 'In1/1', 'Out1/1');
  delete_block ('boundary/S/In1');
  add_block ('simulink/Sources/From Workspace', 'boundary/S/F', 'VariableName', 'ext_sequence', ...
             'SampleTime', '-1', 'Interpolate', 'off', 'OutputAfterFinalValue', 'Cyclic repetition');
  add_line ('boundary/S', 'F/1', 'Out1/1');
  add_block ('simulink/Ports & Subsystems/Subsystem', 'boundary/V');
  add_line ('boundary', 'S/1', 'V/1');
  add_block ('simulink/Discrete/Unit Delay', 'boundary/V/D', 'SampleTime', '0.5');
  delete_line ('boundary/V', 'In1/1', 'Out1/1');
  add_line ('boundary/V', 'In1/1', 'D/1');
  add_line ('boundary/V', 'D/1', 'Out1/1');
  add_block ('simulink/Sinks/Out1', 'boundary/y');
  add_line ('boundary', 'V/1', 'y/1');
  slow = [0 0 2 2 4 4 8 8 2 2 4 4 8];
  fast = [0 0 2 2 8 8 4 4 2 2 8 8 4];
  shifted = [0 0 0 2 2 4 4 8 8 2 2 4 4];
  aligned = [0 0 0 4 4 2 2 8 8 4 4 2 2];
  out = sim ('boundary');
  assert (out.yout(:)', slow);
  checked += 1;
  add_block ('simulink/Discrete/Unit Delay', 'boundary/D2');
  add_line ('boundary', 'S/1', 'D2/1');
  add_block ('simulink/Sinks/Out1', 'boundary/z');
  add_line ('boundary', 'D2/1', 'z/1');
  cases = {
    '0.5', '1',           slow,    [0 0 0 0 2 2 2 2 8 8 8 8 4];
    '0.5', '0.75',        fast,    [0 0 0 2 2 2 2 2 2 2 2 2 2];
    '0.5', '[0.5 0.25]', fast,    [0 0 0 4 4 2 2 8 8 4 4 2 2];
    '[0.5 0.25]', '[1 0.25]',    shifted, [0 0 0 0 0 2 2 2 2 8 8 8 8];
    '[0.5 0.25]', '[1 0.75]',    aligned, [0 0 0 0 0 0 0 2 2 2 2 4 4];
    '[0.5 0.25]', '[0.75 0.25]', aligned, [0 0 0 0 4 4 4 4 4 4 4 4 4]
  };
  for k = 1:rows (cases)
    set_param ('boundary/V/D', 'SampleTime', cases{k, 1});
    set_param ('boundary/D2', 'SampleTime', cases{k, 2});
    expected = [cases{k, 3}; cases{k, 4}]';
    out = sim ('boundary');
    assert (out.yout, expected);
    checked += 1;
    if (accelerate)
      compiled = sim ('boundary', 'SimulationMode', 'accelerator');
      assert (compiled.SimulationMetadata.Accelerated);
      assert (compiled.yout, expected);
      checked += 1;
    endif
  endfor
  add_block ('simulink/Continuous/Integrator', 'boundary/I');
  add_line ('boundary', 'S/1', 'I/1');
  expect_id (@() sim ('boundary'), 'ob_simulink:InvalidParameter', 'discrete SampleTime');
  % Independent sources in one diagram must resolve by port, even
  % though both use the same workspace variable and compiled graph.
  delete_block ('boundary/I');
  delete_line ('boundary', 'S/1', 'D2/1');
  add_block ('simulink/Sources/From Workspace', 'boundary/S/F2', 'VariableName', 'ext_sequence', ...
             'SampleTime', '-1', 'Interpolate', 'off', 'OutputAfterFinalValue', 'Cyclic repetition');
  add_block ('simulink/Sinks/Out1', 'boundary/S/Out2');
  add_line ('boundary/S', 'F2/1', 'Out2/1');
  add_line ('boundary', 'S/2', 'D2/1');
  set_param ('boundary/V/D', 'SampleTime', '0.5');
  set_param ('boundary/D2', 'SampleTime', '1');
  expected = [slow; 0 0 0 0 2 2 2 2 4 4 4 4 8]';
  out = sim ('boundary');
  assert (out.yout, expected);
  checked += 1;
  if (accelerate)
    compiled = sim ('boundary', 'SimulationMode', 'accelerator');
    assert (compiled.SimulationMetadata.Accelerated);
    assert (compiled.yout, expected);
    checked += 1;
  endif
endfunction

function y = reference (name, inputs, times)
  % The system's model with INPUTS set directly, run by ob_run: root
  % Outports in port order, one column per element.
  [model, config, options] = ob_simulink ('get_model', name);
  model.inputs = inputs;
  result = ob_run (model, times(:)', options);
  ports = find (strcmp ({model.blocks.type}, 'Outport'));
  [unused, order] = sort ([model.blocks(ports).value]);
  y = [];
  for port = ports(order)
    y = [y cell2mat(cellfun (@(v) v(:)', result.values(:, port), 'UniformOutput', false))];
  endfor
endfunction

function check_extrapolated (tout, y, t, u, after)
  % Linear interpolation inside [t(1), t(end)], linear extrapolation from
  % the two nearest samples outside it (held after t(end) unless AFTER).
  expected = interp1 (t, u, tout, 'linear', 'extrap');
  if (! after), expected(tout > t(end)) = u(end); endif
  assert (max (abs (y(:) - expected(:))) < 1e-12, 'extrapolation: got %s, expected %s', ...
          mat2str (y(:)', 4), mat2str (expected(:)', 4));
endfunction

function expect_id (callback, identifier, fragment)
  try
    callback ();
  catch err
    assert (strcmp (err.identifier, identifier), 'expected %s, got %s: %s', identifier, err.identifier, err.message);
    assert (! isempty (strfind (err.message, fragment)), 'message lacks "%s": %s', fragment, err.message);
    return;
  end_try_catch
  error ('test_ob_external_inputs: expected %s', identifier);
endfunction
