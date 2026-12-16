function test_ob_run ()
  test_path_cleanup = ob_test_setup ();
  private_path = ob_test_private_path ();
  % The in-memory cache key must include binary bytes after embedded NULs.
  data = struct ('model', ob_oscillator (), 'bytes', char (0:255));
  file = tempname ();
  unwind_protect
    save ('-binary', file, 'data');
    fid = fopen (file, 'rb');
    bytes = fread (fid, Inf, 'uint8=>char')';
    fclose (fid);
    assert (strcmp (ob_binary_digest (data), hash ('sha1', bytes)));
    data.bytes(end) = 0;
    assert (! strcmp (ob_binary_digest (data), hash ('sha1', bytes)));
  unwind_protect_cleanup
    if (exist (file, 'file')), unlink (file); endif
  end_unwind_protect
  trace.values = {1; -0.0; Inf; NaN};
  x = ob_scope_data (trace, 1);
  assert (isequaln (x, [1; 0; Inf; NaN]) && signbit (x(2)));
  trace.values = {1.5; uint8(2); single(3)};
  assert (isequal (ob_scope_data (trace, 1), [1.5; 2; 3]));
  trace.values = {1; sparse(2)};
  assert (! issparse (ob_scope_data (trace, 1)));
  for bad = {1i, [1 2], 'a', false}
    trace.values = {1; bad{1}};
    fail ('ob_scope_data (trace, 1)', 'needs real numeric samples');
  endfor
  % Exercise the shared projection independently of both simulation paths.
  flat = {1, 2, 3; 4, 5, 6};
  map = struct ('path', {1, 2, 3}, 'outputs', {1, 2, 3});
  projected = ob_root_values (flat, map, 3);
  assert (isequal (projected, flat));
  projected{1,1} = 7;
  assert (flat{1,1} == 1);
  map = struct ('path', {1, [1 1], 2, 3}, 'outputs', {[3 2], 1, 3, 1});
  assert (isequal (ob_root_values (flat, map, 3), {3, 3, 1; 6, 6, 4}));
  map(3).outputs = [];
  assert (isequal (ob_root_values (flat, map, 3), {3, [], 1; 6, [], 4}));
  assert (isequal (size (ob_root_values (flat, [], 0)), [2 0]));
  clear private_path;
  grid = ob_time_grid (0, 1, 0.3);
  assert (numel (grid) == 5 && max (abs (grid - [0 0.3 0.6 0.9 1])) < 1e-12);
  assert (grid(end) == 1);
  assert (isequal (ob_time_grid (2, 3, 2), [2 3]));
  assert (strcmp (ob_value_text (2), "2"));
  assert (strcmp (ob_value_text ("2"), "2"));
  model = ob_example ();
  endpoint_result = ob_run (model, grid);
  assert (endpoint_result.t(end) == 1);
  assert (abs (endpoint_result.values{end, 3} - 2) < 1e-12);
  result = ob_run (model, 0:2);
  assert (isequal (cell2mat (result.values(:, 3))', [0 2 4]));

  model.blocks(2).type = "Function";
  model.blocks(2).name = "sin";
  result = ob_run (model, [0 pi/2]);
  assert (abs (result.values{2, 3} - 1) < 1e-12);
  model.blocks(2).type = "Gain";
  model.blocks(2).name = "Gain";

  model.blocks(1).type = "Step";
  model.blocks(1).value = [1 0 1];
  result = ob_run (model, 0:2);
  assert (isequal (cell2mat (result.values(:, 3))', [0 2 2]));

  model.blocks(1).type = "Constant";
  model.blocks(1).value = 1;
  model.blocks(2).type = "Discrete Integrator";
  model.blocks(2).value = 0;
  result = ob_run (model, 0:2);
  assert (isequal (cell2mat (result.values(:, 3))', [0 1 2]));

  % Integrating a Step must not leak its endpoint value into the prior interval.
  model.blocks(1).type = "Step";
  model.blocks(1).value = [0.35 0 1];
  model.blocks(2).type = "Integrator";
  result = ob_run (model, [0 0.3 0.6 1]);
  assert (max (abs (cell2mat (result.values(:, 3))' - [0 0 0.25 0.65])) < 1e-12);
  model.blocks(1).value = [1 0 1];
  result = ob_run (model, 0:2);
  assert (max (abs (cell2mat (result.values(:, 3))' - [0 0 1])) < 1e-12);
  model.blocks(1).type = "Constant";
  model.blocks(1).value = 1;

  model.blocks(2).type = "Sum";
  model.blocks(2).value = [];
  model.blocks(3).type = "Unit Delay";
  model.blocks(3).value = 0;
  model.edges = [1 2; 3 2; 2 3];
  result = ob_run (model, 0:2);
  assert (isequal (cell2mat (result.values(:, 2))', [1 2 3]));

  model.blocks(3).type = "Scope";
  try
    ob_run (model, 0:2);
    error ("test_ob_run: expected algebraic-loop error");
  catch err
    assert (! isempty (strfind (err.message, "algebraic loop")));
  end_try_catch

  % x' = v, v' = -x; a basic continuous feedback model.
  oscillator = ob_oscillator ();
  result = ob_run (oscillator, 0:0.1:1);
  assert (abs (result.values{end, 4} - cos (1)) < 1e-6);
  result = ob_run (ob_function_example (), [0 pi/2]);
  assert (abs (result.values{end, 3} - exp (-pi/10)) < 1e-12);

  vector_model = ob_example ();
  vector_model.blocks(1).type = "Constant";
  vector_model.blocks(1).value = [1; 2];
  vector_model.blocks(2).type = "Integrator";
  vector_model.blocks(2).value = zeros (2, 1);
  result = ob_run (vector_model, [0 0.3 1]);
  assert (max (abs (result.values{end, 3} - [1; 2])) < 1e-12);

  % Matrix Product must preserve connection order (A*B differs from B*A).
  matrix_model = ob_oscillator ();
  matrix_model.blocks(1).type = "Constant";
  matrix_model.blocks(1).value = [1 2; 0 1];
  matrix_model.blocks(2).type = "Constant";
  matrix_model.blocks(2).value = [2 0; 3 1];
  matrix_model.blocks(3).type = "Product";
  matrix_model.edges = [1 3; 2 3; 3 4];
  result = ob_run (matrix_model, [0 1]);
  assert (isequal (result.values{end, 4}, [8 2; 3 1]));
  check_named_errors ();
  disp ("Octave Blocks engine tests passed");
endfunction

function check_named_errors ()
  % Validation errors name the block (index, name and type) and the port.
  model = ob_example (); model.blocks(3).name = 'Display'; model.edges = [1 2];
  expect_error (@() ob_run (model, 0:1), ["block 3 'Display' (Scope) has 0 inputs; expected 1 to 1 " ...
                                          "with contiguous ports (input port 1 is not connected)"]);
  model = ob_example (); model.blocks(3).type = 'Sum'; model.blocks(3).name = 'Adder';
  model.blocks(3).value = []; model.edges = [1 1 2 1; 2 1 3 2];   % only input 2 is wired
  expect_error (@() ob_run (model, 0:1), "block 3 'Adder' (Sum) has 1 inputs; expected 2 to 2");
  expect_error (@() ob_run (model, 0:1), "(input port 1 is not connected)");
  model = ob_example (); model.blocks(2).name = 'Amplifier'; model.edges = [1 1 2 1; 2 3 3 1];
  expect_error (@() ob_validate_model (model), "block 2 'Amplifier' (Gain) output port 3 does not exist");
  model = ob_example (); model.blocks(2).name = 'Amplifier'; model.blocks(2).value = 'x';
  expect_error (@() ob_validate_model (model), "block 2 'Amplifier' (Gain) needs a nonempty finite real numeric value");
  % Default names equal to the type are not repeated.
  model = ob_example (); model.blocks(2).value = 'x';
  expect_error (@() ob_validate_model (model), "block 2 (Gain) needs a nonempty");
  % Algebraic loops: an unsupported member, and (for C export, which needs
  % a stateful block in every loop) the blocks of the loop.
  loop = ob_example ();
  loop.blocks(1).type = 'Sum'; loop.blocks(1).value = []; loop.blocks(1).name = 'Loop sum';
  loop.blocks(2).type = 'Saturation'; loop.blocks(2).value = [-1 1]; loop.blocks(2).name = 'Clamp';
  loop.blocks(4) = loop.blocks(3); loop.blocks(4).type = 'Constant'; loop.blocks(4).value = 1;
  loop.blocks(4).name = 'One';
  loop.edges = [4 1 1 1; 2 1 1 2; 1 1 2 1; 2 1 3 1];
  expect_error (@() ob_run (loop, 0:1), "algebraic loop contains unsupported block 2 'Clamp' (Saturation)");
  loop.blocks(2).type = 'Gain'; loop.blocks(2).value = 0.5; loop.blocks(2).name = 'Feedback';
  expect_error (@() ob_codegen (loop, [tempname() '.c']), ...
                "algebraic loop without a stateful block through block 1 'Loop sum' (Sum), block 2 'Feedback' (Gain)");
  % A signal whose shape does not match a discrete state.
  model = ob_example ();
  model.blocks(1).type = 'Constant'; model.blocks(1).value = [1 2];
  model.blocks(2).type = 'Unit Delay'; model.blocks(2).value = 0; model.blocks(2).name = 'Hold';
  expect_error (@() ob_run (model, 0:0.1:0.3), ...
                "discrete input at block 2 'Hold' (Unit Delay) must be finite, real, and match its state shape");
endfunction

function expect_error (callback, fragment)
  try
    callback ();
  catch err
    assert (! isempty (strfind (err.message, fragment)), 'expected "%s" in: %s', fragment, err.message);
    return;
  end_try_catch
  error ('test_ob_run: expected an error containing "%s"', fragment);
endfunction
