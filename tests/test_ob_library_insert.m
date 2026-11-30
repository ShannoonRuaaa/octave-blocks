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
    expect_id (@() ob_simulink ('library_block', 'simulink/Sources/In1'), 'ob_simulink:UnsupportedFeature');
    expect_id (@() ob_simulink ('library_block', 'simulink/Sources/No Such Block'), 'ob_simulink:UnsupportedBlock');
    expect_id (@() ob_simulink ('library_block', 'simulink/Math Operations/Gain', 'G', 'NoSuchParam', '1'), ...
               'ob_simulink:UnknownParameter');
    expect_id (@() ob_simulink ('library_block', 42), 'ob_simulink:Usage');
  unwind_protect_cleanup
    ob_simulink ('bdclose', 'all');
  end_unwind_protect
  printf ('Library insertion: %d library paths, %d blocks equal to add_block\n', numel (paths), compared);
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
