function test_ob_library_insert ()
  % ob_simulink ('library_paths') lists every simulink/... path add_block
  % accepts, and ob_simulink ('library_block', ...) returns exactly the
  % block add_block builds (the editor's Library... action uses both).
  test_path_cleanup = ob_test_setup ();
  root = fileparts (fileparts (mfilename ('fullpath')));
  ob_simulink ('bdclose', 'all');
  % The list matches the simulink/ cases of library_block in the source.
  source = fileread (fullfile (root, 'inst', 'ob_simulink.m'));
  body = regexp (source, '\nfunction meta = library_block \(source\)(.*?)\nendfunction', 'tokens', 'once'){1};
  listed = regexp (body, '''(simulink/[^'']*)''', 'tokens');
  listed = unique (regexprep (cellfun (@(c) c{1}, listed, 'UniformOutput', false), '\s+', ' '));
  paths = ob_simulink ('library_paths');
  assert (iscellstr (paths) && numel (unique (paths)) == numel (paths));
  assert (isequal (sort (paths(:)), sort (listed(:))), 'library_paths and library_block disagree');
  diagram_bound = {'Inport', 'Outport', 'EnablePort', 'TriggerPort', 'ResetPort', 'FromWorkspace'};
  compared = 0;
  unwind_protect
    for k = 1:numel (paths)
      try
        [block, params, rate] = ob_simulink ('library_block', paths{k}, 'B');
      catch err
        assert (strcmp (err.identifier, 'ob_simulink:UnsupportedFeature'), '%s: %s', paths{k}, err.message);
        assert (! isempty (strfind (err.message, 'depend on their diagram')), '%s: %s', paths{k}, err.message);
        continue;
      end_try_catch
      name = sprintf ('lib%d', k);
      ob_simulink ('new_system', name);
      ob_simulink ('add_block', paths{k}, [name '/B']);
      model = ob_simulink ('get_model', name);
      assert (isequal (block, model.blocks(1)), '%s: library_block differs from add_block', paths{k});
      assert (isequal (params, model.blocks(1).simulink.Params));
      expected = [0 0];
      if (isfield (model, 'sample_times')), expected = model.sample_times(1, :); endif
      assert (isequal (rate, expected), '%s: rate', paths{k});
      ob_simulink ('close_system', name, 0);
      compared += 1;
    endfor
    % With parameters, as the editor passes the changed dialog fields.
    [block, params] = ob_simulink ('library_block', 'simulink/Math Operations/Sum', 'S', 'Inputs', '+-');
    assert (strcmp (params.Inputs, '+-') && strcmp (block.type, 'Subsystem'));
    [block, unused, rate] = ob_simulink ('library_block', 'simulink/Discrete/Zero-Order Hold', 'Z', 'SampleTime', '0.25');
    assert (isequal (rate, [0.25 0]));
    fir = 'simulink/Discrete/Discrete FIR Filter';
    [block, params] = ob_simulink ('library_block', fir, 'Smooth');
    assert (strcmp (params.Coefficients, '[0.5 0.5]'));
    assert (isequal (block.value, ob_moving_average (2, -1)));
    framed = 'Columns as channels (frame based)';
    expect_id (@() ob_simulink ('library_block', fir, 'F', 'InputProcessing', framed), ...
               'ob_simulink:InvalidParameter');
    block = ob_simulink ('library_block', fir, 'F', 'InputProcessing', framed, 'FrameSize', '[3 2]');
    assert (isequal (block.value, ob_discrete_fir ([0.5 0.5], -1, 0, 0, 'Dialog parameters', [3 2])));
    expect_id (@() ob_simulink ('library_block', fir, 'F', 'FilterStructure', 'Lattice MA'), ...
               'ob_simulink:UnsupportedFeature');
    expect_id (@() ob_simulink ('library_block', fir, 'F', 'Coefficients', '[1 2 3]', ...
                                'InitialStates', '[1 2 3]'), 'ob_simulink:InvalidParameter');
    ob_simulink ('new_system', 'fir_test');
    ob_simulink ('add_block', 'simulink/Sources/Constant', 'fir_test/U', 'Value', '4');
    ob_simulink ('add_block', fir, 'fir_test/F', 'SampleTime', '0.5');
    ob_simulink ('add_block', 'simulink/Sinks/Out1', 'fir_test/Y');
    ob_simulink ('add_line', 'fir_test', 'U/1', 'F/1');
    ob_simulink ('add_line', 'fir_test', 'F/1', 'Y/1');
    ob_simulink ('set_param', 'fir_test/F', 'Coefficients', '[0.25 0.25 0.25 0.25]');
    result = ob_simulink ('sim', 'fir_test', 'StopTime', '2', 'Solver', 'ode4', 'FixedStep', '0.25');
    assert (result.yout, [1;1;2;2;3;3;4;4;4]);
    ob_simulink ('set_param', 'fir_test/F', 'Coefficients', '[1 2 3]', 'InitialStates', '[5 7]');
    result = ob_simulink ('sim', 'fir_test', 'StopTime', '1', 'Solver', 'ode4', 'FixedStep', '0.5');
    assert (result.yout, [35; 27; 24]);
    ob_simulink ('set_param', 'fir_test/F', 'CoefSource', 'Input port');
    ob_simulink ('add_block', 'simulink/Sources/Constant', 'fir_test/B', 'Value', '[1;0;-1]');
    ob_simulink ('add_line', 'fir_test', 'B/1', 'F/2');
    result = ob_simulink ('sim', 'fir_test', 'StopTime', '1', 'Solver', 'ode4', 'FixedStep', '0.5');
    assert (result.yout, [-3; -1; 0]);
    for states = {'[5 6;7 8]', '[5 7 6 8]'}
      block = ob_simulink ('library_block', fir, 'F', 'Coefficients', '[1 2 3]', ...
                           'InitialStates', states{1});
      assert (isequal (block.value, ob_discrete_fir ([1 2 3], -1, {[5;6], [7;8]})));
    endfor
    expect_id (@() ob_simulink ('library_block', 'simulink/Sources/In1'), 'ob_simulink:UnsupportedFeature');
    expect_id (@() ob_simulink ('library_block', 'simulink/Sources/No Such Block'), 'ob_simulink:UnsupportedBlock');
    expect_id (@() ob_simulink ('library_block', 'simulink/Math Operations/Gain', 'G', 'NoSuchParam', '1'), ...
               'ob_simulink:UnknownParameter');
    expect_id (@() ob_simulink ('library_block', 42), 'ob_simulink:Usage');
    % Deleting a root Inport shifts the surviving signal and its dimensions
    % together, including after loading a native diagram from disk.
    ob_simulink ('new_system', 'port_data');
    ob_simulink ('add_block', 'simulink/Sources/In1', 'port_data/First');
    ob_simulink ('add_block', 'simulink/Sources/In1', 'port_data/Second');
    model = ob_simulink ('get_model', 'port_data');
    model.port_shapes = {[1 1], [2 1]};
    model.inputs = {ob_input_signal(0, 1), ob_input_signal(0, [2 3], [2 1])};
    file = fullfile (tempname (), 'saved_data.mat');
    mkdir (fileparts (file));
    unwind_protect
      ob_save_model (file, model, [0 1 0.1]);
      ob_simulink ('load_system', file);
      ob_simulink ('set_param', 'saved_data/Second', 'Port', '1');
      moved = ob_simulink ('get_model', 'saved_data');
      assert (moved.inputs, model.inputs([2 1]));
      assert (moved.port_shapes, model.port_shapes([2 1]));
      ob_simulink ('set_param', 'saved_data/Second', 'Port', '2');
      restored = ob_simulink ('get_model', 'saved_data');
      assert (restored.inputs, model.inputs);
      ob_simulink ('delete_block', 'saved_data/First');
      remaining = ob_simulink ('get_model', 'saved_data');
      assert (remaining.port_shapes, {[2 1]});
      assert (remaining.inputs, model.inputs(2));
      assert (remaining.blocks(1).value, 1);

      % Equal shapes would mask a data swap. Check the actual block traces.
      ob_simulink ('close_system', 'saved_data', 0);
      model.port_shapes = {[1 1], [1 1]};
      model.inputs = {ob_input_signal(0, 7), ob_input_signal(0, 13)};
      ob_save_model (file, model, [0 1 0.1]);
      ob_simulink ('load_system', file);
      ob_simulink ('set_param', 'saved_data/First', 'Port', '2');
      moved = ob_simulink ('get_model', 'saved_data');
      result = ob_run (moved, [0 1]);
      assert (ob_scope_data (result, 1), [7;7]);
      assert (ob_scope_data (result, 2), [13;13]);

      ob_simulink ('close_system', 'saved_data', 0);
      model.inputs = model.inputs(1);
      ob_save_model (file, model, [0 1 0.1]);
      ob_simulink ('load_system', file);
      ob_simulink ('set_param', 'saved_data/First', 'Port', '2');
      moved = ob_simulink ('get_model', 'saved_data');
      assert (moved.inputs, {[], model.inputs{1}});
    unwind_protect_cleanup
      if (exist (file, 'file')), unlink (file); endif
      rmdir (fileparts (file));
    end_unwind_protect
    check_r2026b (paths);
  unwind_protect_cleanup
    ob_simulink ('bdclose', 'all');
  end_unwind_protect
  printf ('Library insertion: %d library paths, %d blocks equal to add_block\n', numel (paths), compared);
endfunction

function check_r2026b (paths)
  % The editor offers the same list in the R2026b profile. An entry must
  % build before it is wired, also if running it needs its connections.
  ob_simulink ('bdclose', 'all');
  previous = ob_simulink ('compatibility');
  restore = onCleanup (@() ob_simulink ('compatibility', previous));
  ob_simulink ('compatibility', 'R2026b');
  for k = 1:numel (paths)
    try
      block = ob_simulink ('library_block', paths{k}, 'B');
      assert (isstruct (block) && ! isempty (block.type));
    catch err
      assert (strcmp (err.identifier, 'ob_simulink:UnsupportedFeature') ...
              && ! isempty (regexp (err.message, 'depends? on', 'once')), '%s: %s', paths{k}, err.message);
    end_try_catch
  endfor
  merge = ob_simulink ('library_block', 'simulink/Signal Routing/Merge', 'M', 'Inputs', '3');
  assert (ob_block_ports (merge), 3);
  expect_id (@() ob_simulink ('library_block', 'simulink/Signal Routing/Merge', 'M', 'Inputs', '0'), ...
             'ob_simulink:InvalidParameter');
endfunction

function expect_id (callback, identifier)
  try
    callback ();
  catch err
    assert (strcmp (err.identifier, identifier), 'expected %s, got %s: %s', identifier, err.identifier, err.message);
    return;
  end_try_catch
  error ('test_ob_library_insert: expected %s', identifier);
endfunction
