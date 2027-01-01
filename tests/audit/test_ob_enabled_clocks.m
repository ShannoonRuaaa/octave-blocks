function test_ob_enabled_clocks ()
  % The control input of an enabled or resettable subsystem is tested at its
  % own hits, but the outputs of the subsystem change, or are reset, only at
  % the hits of the blocks that drive them. Expected values are stepped by
  % hand from these rules, not taken from either product.
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
  end
  restore = onCleanup (@() finish_test (octave, previous));
  check_slow_data (octave);
  check_two_rates (octave);
  check_reset (octave);
  check_counter (octave);
  check_loop_clock (octave);
  check_outer_loop (octave);
  check_nested (octave);
  check_continuous_loop (octave);
  check_merge (octave);
  if octave
    check_generated_code ();
    check_saved_models ();
    check_native ();
  end
  disp ('Enabled clocks passed');
end

function check_slow_data (octave)
  % A Gain or an accumulator of data that is slower than the control.
  for period = [.25 .5 1]
    for policy = {'held', 'reset'}
      for kind = {'gain', 'sum'}
        name = new_model (octave);
        cleanup = onCleanup (@() close_system (name, 0));
        body = add_body (name, 'Enabled', .25);
        set_param ([body '/Enable'], 'StatesWhenEnabling', policy{1});
        if strcmp (policy{1}, 'reset')
          set_param ([body '/Out1'], 'OutputWhenDisabled', 'reset', 'InitialOutput', '-3');
        end
        add_stair (name, 'U', '[1 2 3 4 5 6 7 8 9]', period);
        add_line (name, 'U/1', 'Body/1');
        if strcmp (kind{1}, 'gain'), add_gain (body, 'In1/1', 'Out1/1', '2');
        else, add_sum_state (body, 'In1/1', 'Out1/1'); end
        add_out (name, 'Body/1', 'Y');
        reset = strcmp (policy{1}, 'reset');
        y = -3 * reset;
        state = 0;
        active = false;
        expected = [];
        for k = 0:16
          on = control_at (k) > 0;
          % A pause between two hits of the data restarts the states too.
          if on && reset && ~ active, state = 0; end
          active = on;
          if mod (k / 4, period) == 0
            u = mod (k / 4 / period, 9) + 1;
            if on
              state = state + u;
              if strcmp (kind{1}, 'gain'), y = 2 * u; else, y = state; end
            elseif reset
              y = -3;
            end
          end
          expected(k+1,1) = y;
        end
        assert (isequal (run_output (name), expected));
        clear cleanup
      end
    end
  end
end

function check_two_rates (octave)
  % Each output starts, stops and is reset at the hits of its own input.
  for reset = [false true]
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    body = add_two_rates (name, reset);
    first = -3 * reset;
    second = -4 * reset;
    expected = [];
    for k = 0:16
      on = control_at (k) > 0;
      if mod (k, 2) == 0
        if on, first = k / 2 + 1; elseif reset, first = -3; end
      end
      if mod (k, 4) == 0
        if on, second = 10 * (k / 4 + 1); elseif reset, second = -4; end
      end
      expected(k+1,:) = [first second];
    end
    assert (isequal (run_output (name), expected));
    clear cleanup
  end
end

function body = add_two_rates (name, reset)
  body = add_body (name, 'Enabled', .25);
  add_block ('simulink/Sources/In1', [body '/In2']);
  add_block ('simulink/Sinks/Out1', [body '/Out2']);
  add_gain (body, 'In1/1', 'Out1/1', '1');
  add_block ('simulink/Math Operations/Gain', [body '/Slow'], 'Gain', '10');
  add_line (body, 'In2/1', 'Slow/1');
  add_line (body, 'Slow/1', 'Out2/1');
  if reset
    set_param ([body '/Out1'], 'OutputWhenDisabled', 'reset', 'InitialOutput', '-3');
    set_param ([body '/Out2'], 'OutputWhenDisabled', 'reset', 'InitialOutput', '-4');
  end
  add_stair (name, 'U', '[1 2 3 4 5 6 7 8 9]', .5);
  add_stair (name, 'V', '[1 2 3 4 5]', 1);
  add_line (name, 'U/1', 'Body/1');
  add_line (name, 'V/1', 'Body/2');
  add_out (name, 'Body/1', 'Y');
  add_out (name, 'Body/2', 'Y2');
end

function check_reset (octave)
  % A rising edge between two hits of the data resets the state, but the
  % output shows it only at the next hit.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  body = add_body (name, 'Resettable', .25);
  add_sum_state (body, 'In1/1', 'Out1/1');
  add_stair (name, 'U', '[1 2 3 4 5 6 7 8 9]', .5);
  add_line (name, 'U/1', 'Body/1');
  add_out (name, 'Body/1', 'Y');
  state = 0;
  expected = [];
  for k = 0:16
    if k > 0 && control_at (k - 1) <= 0 && control_at (k) > 0, state = 0; end
    if mod (k, 2) == 0
      state = state + k / 2 + 1;
      y = state;
    end
    expected(k+1,1) = y;
  end
  assert (isequal (run_output (name), expected));
end

function check_counter (octave)
  % A counter of a Constant runs at the control's clock of .5 s, unless a
  % block behind the subsystem asks for another one.
  for reader = [0 1]
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    body = add_body (name, 'Enabled', .5);
    add_sum_state (body, 'In1/1', 'Out1/1');
    add_block ('simulink/Sources/Constant', [name '/U']);
    add_line (name, 'U/1', 'Body/1');
    add_out (name, 'Body/1', 'Y');
    if reader
      add_block ('simulink/Discrete/Unit Delay', [name '/Reader'], 'SampleTime', '1');
      add_line (name, 'Body/1', 'Reader/1');
      add_out (name, 'Reader/1', 'Y2');
    end
    period = 2 + 2 * reader;
    count = 0;
    stored = 0;
    shown = 0;
    expected = [];
    for k = 0:16
      if mod (k, period) == 0
        count = count + (control_at (k / 2) > 0);
        shown = stored;
        stored = count;
      end
      expected(k+1,:) = [count shown];
    end
    y = run_output (name);
    assert (isequal (y, expected(:,1:size (y, 2))) && size (y, 2) == 1 + reader);
    assert (isequal (get_param ([body '/State'], 'CompiledSampleTime'), [.25 * period, 0]));
    clear cleanup
  end
end

function check_outer_loop (octave)
  % A Unit Delay around the subsystem runs at the clock of the data.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  body = add_body (name, 'Enabled', .25);
  add_block ('simulink/Sources/In1', [body '/In2']);
  add_block ('simulink/Math Operations/Add', [body '/A']);
  add_line (body, 'In1/1', 'A/1');
  add_line (body, 'In2/1', 'A/2');
  add_line (body, 'A/1', 'Out1/1');
  add_stair (name, 'U', '[1 2 3 4 5 6 7 8 9]', .5);
  add_block ('simulink/Discrete/Unit Delay', [name '/Z'], 'InitialCondition', '2', 'SampleTime', '-1');
  add_line (name, 'U/1', 'Body/1');
  add_line (name, 'Z/1', 'Body/2');
  add_line (name, 'Body/1', 'Z/1');
  add_out (name, 'Body/1', 'Y');
  y = 0;
  stored = 2;
  expected = [];
  for k = 0:16
    if mod (k, 2) == 0
      if control_at (k) > 0, y = k / 2 + 1 + stored; end
      stored = y;
    end
    expected(k+1,1) = y;
  end
  assert (isequal (run_output (name), expected));
end

function check_nested (octave)
  % The rule holds for the contents of a virtual subsystem and for a source
  % in the body that is faster than the data.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  body = add_body (name, 'Enabled', .25);
  add_block ('simulink/Ports & Subsystems/Subsystem', [body '/Inner']);
  delete_line ([body '/Inner'], 'In1/1', 'Out1/1');
  add_gain ([body '/Inner'], 'In1/1', 'Out1/1', '2');
  add_line (body, 'In1/1', 'Inner/1');
  add_line (body, 'Inner/1', 'Out1/1');
  add_stair (body, 'Fast', '[1 5 2 8]', .25);
  add_block ('simulink/Sinks/Out1', [body '/Out2']);
  add_line (body, 'Fast/1', 'Out2/1');
  add_stair (name, 'U', '[1 2 3 4 5]', 1);
  add_line (name, 'U/1', 'Body/1');
  add_out (name, 'Body/1', 'Y');
  add_out (name, 'Body/2', 'Y2');
  fast = [1 5 2 8];
  y = [0 0];
  n = 0;
  expected = [];
  for k = 0:16
    if control_at (k) > 0
      if mod (k, 4) == 0, y(1) = 2 * (k / 4 + 1); end
      % The stair in the body advances only while it is enabled.
      y(2) = fast(mod (n, 4) + 1);
      n = n + 1;
    end
    expected(k+1,:) = y;
  end
  assert (isequal (run_output (name), expected));
end

function check_continuous_loop (octave)
  % A Unit Delay that sums a continuous signal under a variable-step solver
  % runs every .5 s, the only period in the model.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  if ~ octave, set_param (name, 'SolverType', 'Variable-step'); end
  set_param (name, 'Solver', 'ode45', 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', '0:.25:4');
  add_block ('simulink/Sources/Clock', [name '/U']);
  add_block ('simulink/Discrete/Unit Delay', [name '/Slow'], 'SampleTime', '.5');
  add_sum_state (name, 'U/1', 'Slow/1');
  add_out (name, 'Sum/1', 'Y');
  stored = 0;
  expected = [];
  for k = 0:16
    if mod (k, 2) == 0, state = stored; end
    expected(k+1,1) = state + k / 4;
    if mod (k, 2) == 0, stored = expected(k+1); end
  end
  y = run_output (name);
  assert (isequal (size (y), size (expected)) && max (abs (y - expected)) < 1e-12);
end

function check_merge (octave)
  % Two enabled branches with .5 s data, or a Constant in the second one,
  % whose controls change every .25 s.
  for constant = [false true]
    name = merge_model (octave, .5, constant);
    cleanup = onCleanup (@() close_system (name, 0));
    y = 0;
    expected = [];
    for k = 0:16
      if mod (k, 2) == 0
        if control_at (k) > 0, y = 10 * (k / 2 + 1);
        elseif constant, y = 20;
        else, y = 20 * (k / 2 + 1); end
      end
      expected(k+1,1) = y;
    end
    assert (isequal (run_output (name), expected));
    clear cleanup
  end
  % Branches with different periods cannot be merged.
  name = merge_model (octave, 1, false);
  cleanup = onCleanup (@() close_system (name, 0));
  identifiers = {};
  try
    sim (name);
  catch err
    identifiers = {err.identifier};
    if ~ octave
      while ~ isempty (err.cause), err = err.cause{1}; identifiers{end+1} = err.identifier; end
    end
  end
  assert (any (ismember (identifiers, {'ob_simulink:InconsistentSampleTimes', 'Simulink:blocks:InvMergeConnMultSrcTs'})));
end

function name = merge_model (octave, period, constant)
  name = new_model (octave);
  add_stair (name, 'C', '[-1 1 1 -1 1 -1 -1]', .25);
  add_block ('simulink/Math Operations/Gain', [name '/Not'], 'Gain', '-1');
  add_line (name, 'C/1', 'Not/1');
  add_block ('simulink/Signal Routing/Merge', [name '/Merge']);
  control = {'C/1', 'Not/1'};
  for k = 1:2
    block = sprintf ('Branch%d', k);
    body = [name '/' block];
    add_block ('simulink/Ports & Subsystems/Enabled Subsystem', body);
    delete_line (body, 'In1/1', 'Out1/1');
    source = sprintf ('U%d', k);
    if k == 2 && constant, add_block ('simulink/Sources/Constant', [name '/' source]);
    elseif k == 2, add_stair (name, source, '[1 2 3 4 5 6 7 8 9]', period);
    else, add_stair (name, source, '[1 2 3 4 5 6 7 8 9]', .5); end
    add_gain (body, 'In1/1', 'Out1/1', sprintf ('%d', 10 * k));
    add_line (name, [source '/1'], [block '/1']);
    add_line (name, control{k}, [block '/Enable']);
    add_line (name, [block '/1'], sprintf ('Merge/%d', k));
  end
  add_out (name, 'Merge/1', 'Y');
end

function check_generated_code ()
  % Accelerated runs give the same values.
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  add_two_rates (name, true);
  normal = run_output (name);
  set_param (name, 'SimulationMode', 'accelerator');
  out = sim (name);
  assert (isequal (out.yout, normal));
  assert (out.SimulationMetadata.Accelerated);
end

function check_saved_models ()
  % The blocks that hold the outputs are in the saved model, but not in the
  % diagram that load_system opens. Neither are the clocks of its controls,
  % so a control input can still get another period there.
  controls = {'C', 'C', 'Control', 'Control'};
  for k = 1:4
    if k <= 2
      name = merge_model (true, .5, k == 2);
    else
      name = new_model (true);
      if k == 3, add_two_rates (name, true);
      else
        body = add_body (name, 'Enabled', .25);
        add_sum_state (body, 'In1/1', 'Out1/1');
        add_block ('simulink/Sources/Constant', [name '/U']);
        add_line (name, 'U/1', 'Body/1');
        add_out (name, 'Body/1', 'Y');
      end
    end
    cleanup = onCleanup (@() close_system (name, 0));
    normal = run_output (name);
    file = [tempname() '.mat'];
    remove = onCleanup (@() delete (file));
    save_system (name, file);
    saved = ob_load_model (file);
    if k == 3
      assert (any (cellfun (@(block) any (strfind (block, ' first hit')), block_names (saved))));
    end
    load_system (file);
    [~, copy] = fileparts (file);
    closer = onCleanup (@() close_system (copy, 0));
    assert (isequal (sort (strrep (find_system (copy), copy, '')), sort (strrep (find_system (name), name, ''))));
    out = sim (copy, 'SaveFormat', 'Array');
    assert (isequal (out.yout, normal));
    a = ob_simulink ('get_model', name);
    b = ob_simulink ('get_model', copy);
    assert (isequal (sort (block_names (a)), sort (block_names (b))));
    assert (isequal (sortrows (a.edges), sortrows (b.edges)));
    set_param ([name '/' controls{k}], 'tsamp', '1');
    set_param ([copy '/' controls{k}], 'tsamp', '1');
    changed = run_output (name);
    assert (~ isequal (changed, normal));
    out = sim (copy, 'SaveFormat', 'Array');
    assert (isequal (out.yout, changed));
    clear closer remove cleanup
  end
end

function names = block_names (model)
  names = {model.blocks.name};
  for k = find (strcmp ({model.blocks.type}, 'Subsystem'))
    names = [names block_names(model.blocks(k).value)];
  end
end

function check_native ()
  % The native profile keeps reading the control at every step.
  ob_simulink ('compatibility', 'native');
  restore = onCleanup (@() ob_simulink ('compatibility', 'R2026b'));
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  body = add_body (name, 'Enabled', .25);
  add_gain (body, 'In1/1', 'Out1/1', '2');
  add_stair (name, 'U', '[1 2 3 4 5 6 7 8 9]', .5);
  add_line (name, 'U/1', 'Body/1');
  add_out (name, 'Body/1', 'Y');
  y = 0;
  expected = [];
  for k = 0:16
    if control_at (k) > 0, y = 2 * (floor (k / 2) + 1); end
    expected(k+1,1) = y;
  end
  assert (isequal (run_output (name), expected));
  clear cleanup
end

function check_loop_clock (octave)
  % A loop without a sampled input runs at each step of .25 s.
  for source = {'Clock', 'Constant'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block (['simulink/Sources/' source{1}], [name '/U']);
    add_block ('simulink/Ports & Subsystems/For Iterator Subsystem', [name '/Loop']);
    add_line (name, 'U/1', 'Loop/1');
    add_out (name, 'Loop/1', 'Y');
    run_output (name);
    for block = {'/Loop', '/Y'}
      assert (isequal (get_param ([name block{1}], 'CompiledSampleTime'), [.25 0]));
    end
    clear cleanup
  end
end

function u = control_at (k)
  % The control signal after K periods.
  values = [-1 1 1 -1 1 -1 -1];
  u = values(mod (floor (k), 7) + 1);
end

function body = add_body (name, kind, period)
  body = [name '/Body'];
  add_block (['simulink/Ports & Subsystems/' kind ' Subsystem'], body);
  delete_line (body, 'In1/1', 'Out1/1');
  add_stair (name, 'Control', '[-1 1 1 -1 1 -1 -1]', period);
  if strcmp (kind, 'Enabled'), add_line (name, 'Control/1', 'Body/Enable');
  else, add_line (name, 'Control/1', 'Body/Reset'); end
end

function add_stair (system, block, values, period)
  add_block ('simulink/Sources/Repeating Sequence Stair', [system '/' block], 'OutValues', values, 'tsamp', num2str (period));
end

function add_gain (system, source, target, gain)
  add_block ('simulink/Math Operations/Gain', [system '/Gain'], 'Gain', gain);
  add_line (system, source, 'Gain/1');
  add_line (system, 'Gain/1', target);
end

function add_sum_state (system, source, target)
  add_block ('simulink/Math Operations/Add', [system '/Sum']);
  add_block ('simulink/Discrete/Unit Delay', [system '/State'], 'SampleTime', '-1');
  add_line (system, source, 'Sum/1');
  add_line (system, 'State/1', 'Sum/2');
  add_line (system, 'Sum/1', 'State/1');
  add_line (system, 'Sum/1', target);
end

function add_out (name, source, block)
  add_block ('simulink/Sinks/Out1', [name '/' block]);
  add_line (name, source, [block '/1']);
end

function y = run_output (name)
  out = sim (name);
  y = out.yout;
end

function name = new_model (octave)
  name = sprintf ('ob_enabled_%d', round (rand () * 1e8));
  new_system (name);
  if octave
    set_param (name, 'Solver', 'ode4');
  else
    set_param (name, 'SolverType', 'Fixed-step', 'Solver', 'ode4', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
  set_param (name, 'FixedStep', '.25', 'StopTime', '4', 'SaveFormat', 'Array');
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
