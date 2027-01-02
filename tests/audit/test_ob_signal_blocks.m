function test_ob_signal_blocks ()
  % Data Type Conversion, Signal Specification, Signal Conversion, Width,
  % Reshape, Permute Dimensions, Squeeze, Vector and Matrix Concatenate and
  % Selector. Expected values are written out from the block definitions,
  % not taken from either product.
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
  check_conversion (octave);
  check_shapes (octave);
  check_joins (octave);
  check_specification (octave);
  check_selector (octave);
  check_moving_index (octave);
  check_index_errors (octave);
  check_late_index (octave);
  check_contexts (octave);
  if octave
    check_integer_use ();
    check_parameters ();
    check_native ();
    check_generated_code ();
  end
  disp ('Signal blocks passed');
end

function check_conversion (octave)
  % One row per rounding mode, for the inputs in the first line.
  input = [-129.5 -2.5 -1.5 -.4 0 .5 1.5 2.5 127.5 200.7 300];
  rounded = {'Floor', [-130 -3 -2 -1 0 0 1 2 127 200 300]
             'Ceiling', [-129 -2 -1 0 0 1 2 3 128 201 300]
             'Nearest', [-129 -2 -1 0 0 1 2 3 128 201 300]
             'Round', [-130 -3 -2 0 0 1 2 3 128 201 300]
             'Convergent', [-130 -2 -2 0 0 0 2 2 128 201 300]
             'Zero', [-129 -2 -1 0 0 0 1 2 127 200 300]
             'Simplest', [-129 -2 -1 0 0 0 1 2 127 200 300]};
  types = {'int8', -128, 127; 'uint8', 0, 255; 'int16', -32768, 32767};
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Constant', [name '/U'], 'Value', mat2str (input));
  add_block ('simulink/Math Operations/Matrix Concatenate', [name '/All'], 'NumInputs', '42');
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'All/1', 'Y/1');
  expected = [];
  k = 0;
  for mode = 1:size (rounded, 1)
    for type = 1:size (types, 1)
      for saturate = {'off', 'on'}
        k = k + 1;
        low = types{type,2};
        high = types{type,3};
        value = rounded{mode,2};
        if strcmp (saturate{1}, 'on'), value = min (max (value, low), high);
        else, value = mod (value - low, high - low + 1) + low; end
        expected = [expected value.'];
        block = sprintf ('Convert%d', k);
        add_block ('simulink/Signal Attributes/Data Type Conversion', [name '/' block], 'OutDataTypeStr', types{type,1}, ...
                   'RndMeth', rounded{mode,1}, 'SaturateOnIntegerOverflow', saturate{1});
        add_block ('simulink/Commonly Used Blocks/Data Type Conversion', [name '/Back' block], 'OutDataTypeStr', 'double');
        add_line (name, 'U/1', [block '/1']);
        add_line (name, [block '/1'], ['Back' block '/1']);
        add_line (name, ['Back' block '/1'], sprintf ('All/%d', k));
      end
    end
  end
  assert (isequal (run_output (name, size (expected)), expected));
  clear cleanup
  convert = 'simulink/Signal Attributes/Data Type Conversion';
  check_block (octave, convert, {'OutDataTypeStr', 'boolean'}, {'[-2 0 .3]'}, [1 0 1]);
  check_block (octave, convert, {}, {'[-2.5 0 .3]'}, [-2.5 0 .3]);
  check_block (octave, convert, {'OutDataTypeStr', 'uint32'}, {'-1'}, 4294967295);
  check_block (octave, convert, {'OutDataTypeStr', 'int32', 'SaturateOnIntegerOverflow', 'on'}, {'1e10'}, 2147483647);
end

function check_shapes (octave)
  % A row marked with r is two-dimensional; [1 2 3] alone is not.
  M = 'simulink/Math Operations/';
  A = 'simulink/Signal Attributes/';
  matrix = '[1 2 3;4 5 6]';
  check_block (octave, [M 'Reshape'], {}, {matrix}, [1 4 2 5 3 6]);
  check_block (octave, [M 'Reshape'], {'OutputDimensionality', 'Row vector (2-D)'}, {matrix}, [1 4 2 5 3 6]);
  check_block (octave, [M 'Reshape'], {'OutputDimensionality', 'Customize', 'OutputDimensions', '[3 2]'}, {matrix}, [1 5;4 3;2 6]);
  check_block (octave, [M 'Reshape'], {'OutputDimensionality', 'Customize', 'OutputDimensions', '[2 2]'}, {'[1 2 3 4]'}, [1 3;2 4]);
  check_block (octave, [M 'Reshape'], {'OutputDimensionality', 'Derive from reference input port'}, ...
               {matrix, '[7 7;7 7;7 7]'}, [1 5;4 3;2 6]);
  check_block (octave, [M 'Permute Dimensions'], {}, {matrix}, [1 4;2 5;3 6]);
  check_block (octave, [M 'Permute Dimensions'], {'Order', '[1 2]'}, {matrix}, [1 2 3;4 5 6]);
  check_block (octave, [M 'Squeeze'], {}, {matrix}, [1 2 3;4 5 6]);
  check_block (octave, [A 'Signal Conversion'], {}, {matrix}, [1 2 3;4 5 6]);
  check_block (octave, [A 'Width'], {}, {matrix}, 6);
  check_block (octave, [A 'Width'], {}, {'[1 2 3]'}, 3);
  check_failure (octave, [M 'Reshape'], {'OutputDimensionality', 'Customize', 'OutputDimensions', '[4 2]'}, {matrix});
  check_failure (octave, [M 'Reshape'], {'OutputDimensionality', 'Derive from reference input port'}, {matrix, '1'});
  check_failure (octave, [M 'Permute Dimensions'], {'Order', '[1 1]'}, {matrix});
end

function check_joins (octave)
  joins = {'simulink/Math Operations/Vector Concatenate', 'simulink/Math Operations/Matrix Concatenate'};
  matrix = '[1 2;3 4]';
  check_block (octave, joins{1}, {'NumInputs', '3'}, {'[1 2]', '3', '[4;5]'}, 1:5);
  check_block (octave, joins{1}, {}, {'r[1 2]', '[3 4]'}, 1:4);
  check_block (octave, joins{1}, {'NumInputs', '1'}, {'[1 2]'}, 1:2);
  check_block (octave, joins{2}, {}, {'[1 2]', '[5 6]'}, [1 5;2 6]);
  check_block (octave, joins{2}, {'ConcatenateDimension', '1'}, {'r[1 2]', 'r[5 6]'}, [1 2;5 6]);
  check_block (octave, joins{2}, {}, {matrix, '[5 6]'}, [1 2 5;3 4 6]);
  check_block (octave, joins{2}, {'ConcatenateDimension', '1'}, {'r[5 6]', matrix}, [5 6;1 2;3 4]);
  check_block (octave, joins{2}, {'NumInputs', '3'}, {matrix, matrix, '[7;8]'}, [1 2 1 2 7;3 4 3 4 8]);
  check_failure (octave, joins{1}, {}, {matrix, '1'});
  check_failure (octave, joins{2}, {}, {'r[1 2]', '[3 4]'});
  check_failure (octave, joins{2}, {'ConcatenateDimension', '1'}, {matrix, '[5 6]'});
  check_failure (octave, joins{2}, {}, {matrix, '5'});
  check_failure (octave, joins{1}, {'NumInputs', '0'}, {'1', '1'});
end

function check_specification (octave)
  block = 'simulink/Signal Attributes/Signal Specification';
  check_block (octave, block, {}, {'[1 2;3 4]'}, [1 2;3 4]);
  check_block (octave, block, {'Dimensions', '[2 2]'}, {'[1 2;3 4]'}, [1 2;3 4]);
  check_block (octave, block, {'Dimensions', '3', 'OutDataTypeStr', 'double'}, {'[1 2 3]'}, 1:3);
  check_failure (octave, block, {'Dimensions', '2'}, {'[1 2 3]'});
  check_failure (octave, block, {'Dimensions', '[2 3]'}, {'[1 2;3 4]'});
  check_failure (octave, block, {'Dimensions', '0'}, {'1'});
  % Its sample time is also the clock of the blocks behind it.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Clock', [name '/U']);
  add_block (block, [name '/B'], 'SampleTime', '[.5 .25]');
  add_block ('simulink/Discrete/Unit Delay', [name '/Z'], 'InitialCondition', '9');
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_block ('simulink/Sinks/Out1', [name '/Q']);
  add_line (name, 'U/1', 'B/1');
  add_line (name, 'B/1', 'Y/1');
  add_line (name, 'B/1', 'Z/1');
  add_line (name, 'Z/1', 'Q/1');
  set_param (name, 'StopTime', '1.25');
  y = run_output (name, [6 2]);
  assert (max (max (abs (y - [0 0;.25 9;.25 9;.75 .25;.75 .25;1.25 .75]))) < 1e-12);
end

function check_selector (octave)
  block = 'simulink/Signal Routing/Selector';
  one = @(option, index, varargin) [{'InputPortWidth', '4', 'IndexOptions', option, 'Indices', index}, varargin];
  vector = '[10 20 30 40]';
  check_block (octave, block, one ('Index vector (dialog)', '[3 1]'), {vector}, [30 10]);
  check_block (octave, block, one ('Index vector (dialog)', '[3 0]', 'IndexMode', 'Zero-based'), {vector}, [40 10]);
  check_block (octave, block, one ('Index vector (dialog)', '-1'), {vector}, 10:10:40);
  check_block (octave, block, one ('Select all', '1'), {vector}, 10:10:40);
  check_block (octave, block, one ('Starting index (dialog)', '2', 'OutputSizes', '3'), {vector}, [20 30 40]);
  check_block (octave, block, one ('Index vector (port)', '1'), {vector, '[4;4;1]'}, [40 40 10]);
  check_block (octave, block, one ('Index vector (port)', '1'), {vector, '2.9'}, 20);
  check_block (octave, block, one ('Index vector (port)', '1', 'IndexMode', 'Zero-based'), {vector, '[0 3]'}, [10 40]);
  check_block (octave, block, one ('Starting index (port)', '1', 'OutputSizes', '2'), {vector, '3'}, [30 40]);
  check_block (octave, block, {'InputPortWidth', '3', 'IndexOptionArray', {'Index vector (dialog)'}, ...
                               'IndexParamArray', {'[2 3]'}}, {'[1 2 3]'}, [2 3]);
  two = @(options, index, varargin) [{'NumberOfDimensions', '2', 'IndexOptions', options, 'Indices', index}, varargin];
  matrix = '[1 2 3;4 5 6;7 8 9;10 11 12]';
  check_block (octave, block, two ('Index vector (dialog),Index vector (dialog)', '[3 1],[2 3]'), {matrix}, [8 9;2 3]);
  check_block (octave, block, two ('Select all,Index vector (dialog)', '1,[3 1]'), {matrix}, [3 1;6 4;9 7;12 10]);
  check_block (octave, block, two ('Index vector (port),Index vector (port)', '1,1'), {matrix, '[4 1]', '[1 1 2]'}, [10 10 11;1 1 2]);
  check_block (octave, block, two ('Starting index (port),Starting index (dialog)', '1,2', 'OutputSizes', '2,2'), ...
               {matrix, '3'}, [8 9;11 12]);
  % A one-dimensional vector is a row here, unless that cannot work.
  check_block (octave, block, two ('Select all,Index vector (dialog)', '1,[4 2]'), {vector}, [40 20]);
  check_block (octave, block, two ('Index vector (dialog),Select all', '[4 2],1'), {vector}, [40;20]);
  check_failure (octave, block, one ('Index vector (dialog)', '5'), {vector});
  check_failure (octave, block, one ('Index vector (dialog)', '0'), {vector});
  check_failure (octave, block, one ('Index vector (dialog)', '1.5'), {vector});
  check_failure (octave, block, one ('Starting index (dialog)', '4', 'OutputSizes', '2'), {vector});
  check_failure (octave, block, one ('Starting index (port)', '1', 'OutputSizes', '2'), {vector, '[1 2]'});
  check_failure (octave, block, one ('Index vector (dialog)', '1'), {matrix});
  check_failure (octave, block, one ('Index vector (dialog)', '1'), {'[1 2 3]'});
end

function check_moving_index (octave)
  % The data and the index change at different rates.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Clock', [name '/T']);
  add_block ('simulink/Math Operations/Gain', [name '/U'], 'Gain', '[1 10 100]');
  add_block ('simulink/Sources/Repeating Sequence Stair', [name '/K'], 'OutValues', '[3 1 2.5]', 'tsamp', '.5');
  add_block ('simulink/Signal Routing/Selector', [name '/B'], 'InputPortWidth', '3', 'IndexOptions', 'Index vector (port)');
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'T/1', 'U/1');
  add_line (name, 'U/1', 'B/1');
  add_line (name, 'K/1', 'B/2');
  add_line (name, 'B/1', 'Y/1');
  y = run_output (name, [9 1]);
  assert (max (abs (y - (0:.25:2).' .* [100 100 1 1 10 10 100 100 1].')) < 1e-10);
end

function check_index_errors (octave)
  % An index outside its range stops the run, also inside a subsystem.
  for place = {'root', 'virtual', 'enabled'}
    for values = {'[1 2 3 2]', '[1 2 4 2]', '[1 0 1 1]'}
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      add_block ('simulink/Sources/Constant', [name '/U'], 'Value', '[10 20 30]');
      add_block ('simulink/Sources/Repeating Sequence Stair', [name '/K'], 'OutValues', values{1}, 'tsamp', '.25');
      add_block ('simulink/Sinks/Out1', [name '/Y']);
      parameters = {'InputPortWidth', '3', 'IndexOptions', 'Index vector (port)'};
      if strcmp (place{1}, 'root')
        add_block ('simulink/Signal Routing/Selector', [name '/S'], parameters{:});
      else
        kinds = {'Subsystem', 'Enabled Subsystem'};
        add_block (['simulink/Ports & Subsystems/' kinds{1 + strcmp(place{1}, 'enabled')}], [name '/S']);
        delete_line ([name '/S'], 'In1/1', 'Out1/1');
        add_block ('simulink/Sources/In1', [name '/S/In2']);
        add_block ('simulink/Signal Routing/Selector', [name '/S/B'], parameters{:});
        add_line ([name '/S'], 'In1/1', 'B/1');
        add_line ([name '/S'], 'In2/1', 'B/2');
        add_line ([name '/S'], 'B/1', 'Out1/1');
        if strcmp (place{1}, 'enabled')
          add_block ('simulink/Sources/Constant', [name '/On']);
          add_line (name, 'On/1', 'S/Enable');
        end
      end
      add_line (name, 'U/1', 'S/1');
      add_line (name, 'K/1', 'S/2');
      add_line (name, 'S/1', 'Y/1');
      if strcmp (values{1}, '[1 2 3 2]')
        assert (isequal (run_output (name, [9 1]), [10 20 30 20 10 20 30 20 10].'));
      else
        id = '';
        try, sim (name); catch err, id = err.identifier; end
        assert (~ isempty (id));
        if octave, assert (strcmp (id, 'ob_simulink:IndexOutOfRange')); end
      end
      clear cleanup
    end
  end
end

function check_late_index (octave)
  % The zero before the first hit of an index signal is not an index.
  for place = {'root', 'virtual'}
    for start = [0 .5]
      name = new_model (octave);
      cleanup = onCleanup (@() close_system (name, 0));
      set_param (name, 'StartTime', num2str (start));
      add_block ('simulink/Sources/Constant', [name '/U'], 'Value', '[7 8 9]');
      add_block ('simulink/Sources/Repeating Sequence Stair', [name '/K'], 'OutValues', '[1 2 3 1]', 'tsamp', '[.5 .25]');
      block = [name '/S'];
      if strcmp (place{1}, 'virtual')
        add_block ('simulink/Ports & Subsystems/Subsystem', block);
        delete_line (block, 'In1/1', 'Out1/1');
        add_block ('simulink/Sources/In1', [block '/In2']);
        add_block ('simulink/Signal Routing/Selector', [block '/B'], 'InputPortWidth', '3', 'IndexOptions', 'Index vector (port)');
        add_line (block, 'In1/1', 'B/1');
        add_line (block, 'In2/1', 'B/2');
        add_line (block, 'B/1', 'Out1/1');
      else
        add_block ('simulink/Signal Routing/Selector', block, 'InputPortWidth', '3', 'IndexOptions', 'Index vector (port)');
      end
      add_block ('simulink/Sinks/Out1', [name '/Y']);
      add_line (name, 'U/1', 'S/1');
      add_line (name, 'K/1', 'S/2');
      add_line (name, 'S/1', 'Y/1');
      y = [0 7 7 8 8 9 9 7 7].';
      if start > 0, y = y(1:7); end    % the source starts at its first hit
      assert (isequal (run_output (name, size (y)), y));
      clear cleanup
    end
  end
end

function check_contexts (octave)
  % A two-element state x(n+1) = [x2; x1 + u] through a Selector, in a
  % feedback loop that takes its width from the initial condition.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Discrete/Unit Delay', [name '/Z'], 'InitialCondition', '[1;2]', 'SampleTime', '.25');
  add_block ('simulink/Signal Routing/Selector', [name '/Swap'], 'InputPortWidth', '2', 'Indices', '[2 1]');
  add_block ('simulink/Math Operations/Bias', [name '/Add'], 'Bias', '[0;3]');
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'Z/1', 'Swap/1');
  add_line (name, 'Swap/1', 'Add/1');
  add_line (name, 'Add/1', 'Z/1');
  add_line (name, 'Z/1', 'Y/1');
  x = [1 2];
  for k = 1:8, x(k+1,:) = [x(k,2) x(k,1)+3]; end
  assert (isequal (run_output (name, [9 2]), x));
  clear cleanup
  % A shift register whose width follows from its Selector.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Clock', [name '/U']);
  add_block ('simulink/Discrete/Unit Delay', [name '/Z'], 'InitialCondition', '5', 'SampleTime', '.25');
  add_block ('simulink/Signal Routing/Selector', [name '/Last'], 'InputPortWidth', '3', 'Indices', '[2 3]');
  add_block ('simulink/Math Operations/Vector Concatenate', [name '/Push']);
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'Z/1', 'Last/1');
  add_line (name, 'Last/1', 'Push/1');
  add_line (name, 'U/1', 'Push/2');
  add_line (name, 'Push/1', 'Z/1');
  add_line (name, 'Z/1', 'Y/1');
  history = [5 5 5 0:.25:1.75];
  assert (isequal (run_output (name, [9 3]), [history(1:9).' history(2:10).' history(3:11).']));
  clear cleanup
  % A vector input sets the width of a rotating state.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Constant', [name '/U'], 'Value', '[1 2 4]');
  add_block ('simulink/Discrete/Unit Delay', [name '/Z'], 'InitialCondition', '5', 'SampleTime', '.25');
  add_block ('simulink/Signal Routing/Selector', [name '/Turn'], 'InputPortWidth', '3', 'Indices', '[2 3 1]');
  add_block ('simulink/Math Operations/Add', [name '/A']);
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'Z/1', 'Turn/1');
  add_line (name, 'U/1', 'A/1');
  add_line (name, 'Turn/1', 'A/2');
  add_line (name, 'A/1', 'Z/1');
  add_line (name, 'Z/1', 'Y/1');
  x = [5 5 5];
  for k = 1:8, x(k+1,:) = [1 2 4] + x(k,[2 3 1]); end
  assert (isequal (run_output (name, [9 3]), x));
  clear cleanup
  % Pick element k of a vector in iteration k and append it to a history.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  body = [name '/Loop'];
  add_block ('simulink/Sources/Constant', [name '/U'], 'Value', '[4 7 9]');
  add_block ('simulink/Ports & Subsystems/For Iterator Subsystem', body);
  delete_line (body, 'In1/1', 'Out1/1');
  set_param ([body '/For Iterator'], 'IterationLimit', '3', 'ResetStates', 'reset');
  add_block ('simulink/Signal Routing/Selector', [body '/Pick'], 'InputPortWidth', '3', 'IndexOptions', 'Index vector (port)');
  add_block ('simulink/Signal Routing/Selector', [body '/Last'], 'InputPortWidth', '3', 'Indices', '[2 3]');
  add_block ('simulink/Math Operations/Vector Concatenate', [body '/Push']);
  add_block ('simulink/Discrete/Unit Delay', [body '/Z'], 'InitialCondition', '[0;0;0]', 'SampleTime', '-1');
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (body, 'In1/1', 'Pick/1');
  add_line (body, 'For Iterator/1', 'Pick/2');
  add_line (body, 'Z/1', 'Last/1');
  add_line (body, 'Last/1', 'Push/1');
  add_line (body, 'Pick/1', 'Push/2');
  add_line (body, 'Push/1', 'Z/1');
  add_line (body, 'Push/1', 'Out1/1');
  add_line (name, 'U/1', 'Loop/1');
  add_line (name, 'Loop/1', 'Y/1');
  assert (isequal (run_output (name, [9 3]), repmat ([4 7 9], 9, 1)));
  clear cleanup
  % Blocks in series, behind a subsystem boundary and a Goto.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Constant', [name '/U'], 'Value', '[1 2 3 4]');
  add_block ('simulink/Math Operations/Reshape', [name '/R'], 'OutputDimensionality', 'Customize', 'OutputDimensions', '[2 2]');
  add_block ('simulink/Ports & Subsystems/Subsystem', [name '/S']);
  delete_line ([name '/S'], 'In1/1', 'Out1/1');
  add_block ('simulink/Math Operations/Permute Dimensions', [name '/S/P']);
  add_line ([name '/S'], 'In1/1', 'P/1');
  add_line ([name '/S'], 'P/1', 'Out1/1');
  add_block ('simulink/Signal Routing/Goto', [name '/G'], 'GotoTag', 'a');
  add_block ('simulink/Signal Routing/From', [name '/F'], 'GotoTag', 'a');
  add_block ('simulink/Math Operations/Matrix Concatenate', [name '/M']);
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'U/1', 'R/1');
  add_line (name, 'R/1', 'S/1');
  add_line (name, 'S/1', 'G/1');
  add_line (name, 'F/1', 'M/1');
  add_line (name, 'R/1', 'M/2');
  add_line (name, 'M/1', 'Y/1');
  assert (isequal (run_output (name, [2 4]), [1 2 1 3;3 4 2 4]));
end

function check_integer_use ()
  % An integer signal can be routed, but not used in double arithmetic.
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Constant', [name '/U'], 'Value', '2.7');
  add_block ('simulink/Signal Attributes/Data Type Conversion', [name '/D'], 'OutDataTypeStr', 'int16');
  add_block ('simulink/Ports & Subsystems/Subsystem', [name '/S']);
  add_block ('simulink/Math Operations/Gain', [name '/S/G'], 'Gain', '.5');
  delete_line ([name '/S'], 'In1/1', 'Out1/1');
  add_line ([name '/S'], 'In1/1', 'G/1');
  add_line ([name '/S'], 'G/1', 'Out1/1');
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'U/1', 'D/1');
  add_line (name, 'D/1', 'S/1');
  add_line (name, 'S/1', 'Y/1');
  check_error (@() sim (name), 'ob_simulink:UnsupportedFeature');
  set_param ([name '/D'], 'OutDataTypeStr', 'double');
  assert (isequal (run_output (name, [9 1]), repmat (1.35, 9, 1)));
  for type = {'single', 'int64', 'fixdt(1,16,4)'}
    check_error (@() set_and_run (name, 'D', 'OutDataTypeStr', type{1}), 'ob_simulink:UnsupportedFeature');
  end
end

function check_parameters ()
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  block = [name '/B'];
  add_block ('simulink/Signal Routing/Selector', block);
  set_param (block, 'NumberOfDimensions', '2', 'IndexOptions', 'select all,Starting index (port)', 'OutputSizes', '1,2');
  assert (strcmp (get_param (block, 'IndexOptionArray'), '{''select all'',''Starting index (port)''}'));
  assert (input_count (block) == 2);
  set_param (block, 'IndexParamArray', {'1', '[1 2]'});
  assert (strcmp (get_param (block, 'Indices'), '1,[1 2]'));
  check_error (@() set_param (block, 'IndexOptions', 'Starting and ending indices (port),Select all'), 'ob_simulink:UnsupportedFeature');
  check_error (@() set_param (block, 'IndexOptions', 'nonsense,Select all'), 'ob_simulink:InvalidParameter');
  add_block ('simulink/Math Operations/Vector Concatenate', [name '/C'], 'NumInputs', '4');
  assert (input_count ([name '/C']) == 4);
  check_error (@() set_param ([name '/C'], 'Mode', 'Multidimensional array', 'ConcatenateDimension', '3'), 'ob_simulink:UnsupportedFeature');
  % The Widths parameter of the native block still works.
  add_block ('simulink/Signal Routing/Vector Concatenate', [name '/W'], 'Widths', '[2 1]');
  assert (input_count ([name '/W']) == 2);
end

function check_native ()
  % The native profile keeps its block set.
  ob_simulink ('compatibility', 'native');
  restore = onCleanup (@() ob_simulink ('compatibility', 'R2026b'));
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  check_error (@() add_block ('simulink/Math Operations/Reshape', [name '/R']), 'ob_simulink:UnsupportedBlock');
  add_block ('simulink/Signal Routing/Vector Concatenate', [name '/V']);
  assert (strcmp (get_param ([name '/V'], 'Widths'), '[1 1]'));
  add_block ('simulink/Signal Routing/Selector', [name '/S']);
  check_error (@() set_param ([name '/S'], 'IndexOptions', 'Select all'), 'ob_simulink:UnknownParameter');
  clear cleanup
end

function check_generated_code ()
  % Accelerated runs of a model with every block give the same values.
  name = new_model (true);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Clock', [name '/T']);
  add_block ('simulink/Math Operations/Gain', [name '/U'], 'Gain', '[-3;5;7;1.5]');
  add_block ('simulink/Signal Attributes/Signal Specification', [name '/Check'], 'Dimensions', '4');
  add_block ('simulink/Signal Attributes/Data Type Conversion', [name '/D'], 'OutDataTypeStr', 'int8', 'RndMeth', 'Convergent');
  add_block ('simulink/Signal Attributes/Data Type Conversion', [name '/Back'], 'OutDataTypeStr', 'double');
  add_block ('simulink/Math Operations/Reshape', [name '/R'], 'OutputDimensionality', 'Customize', 'OutputDimensions', '[2 2]');
  add_block ('simulink/Math Operations/Permute Dimensions', [name '/P']);
  add_block ('simulink/Math Operations/Matrix Concatenate', [name '/M']);
  add_block ('simulink/Sources/Repeating Sequence Stair', [name '/K'], 'OutValues', '[4 1 2 3]', 'tsamp', '.25');
  add_block ('simulink/Signal Routing/Selector', [name '/B'], 'NumberOfDimensions', '2', ...
             'IndexOptions', 'Select all,Index vector (port)');
  add_block ('simulink/Math Operations/Reshape', [name '/V']);
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  lines = {'T/1', 'U/1'; 'U/1', 'Check/1'; 'Check/1', 'D/1'; 'D/1', 'Back/1'; 'Back/1', 'R/1'; 'R/1', 'P/1'; ...
           'R/1', 'M/1'; 'P/1', 'M/2'; 'M/1', 'B/1'; 'K/1', 'B/2'; 'B/1', 'V/1'; 'V/1', 'Y/1'};
  for k = 1:size (lines, 1), add_line (name, lines{k,:}); end
  expected = zeros (9, 2);
  index = [4 1 2 3 4 1 2 3 4];
  for k = 1:9
    x = (k - 1) / 4 * [-3 5 7 1.5];
    low = floor (x);
    part = x - low;
    x = low + (part > .5 | (part == .5 & mod (low, 2) == 1));
    x = [x(1) x(3) x(1) x(2);x(2) x(4) x(3) x(4)];
    expected(k,:) = x(:,index(k)).';
  end
  for mode = {'normal', 'accelerator'}
    set_param (name, 'SimulationMode', mode{1});
    out = sim (name);
    assert (isequal (out.yout, expected));
    if strcmp (mode{1}, 'accelerator'), assert (out.SimulationMetadata.Accelerated); end
  end
end

function check_block (octave, source, parameters, inputs, expected)
  name = block_model (octave, source, parameters, inputs);
  cleanup = onCleanup (@() close_system (name, 0));
  assert (isequal (run_output (name, size (expected)), expected));
end

function check_failure (octave, source, parameters, inputs)
  failed = false;
  try
    name = block_model (octave, source, parameters, inputs);
  catch
    return;
  end
  cleanup = onCleanup (@() close_system (name, 0));
  try, sim (name); catch err, failed = true; end
  assert (failed);
  if octave, assert (strncmp (err.identifier, 'ob_', 3), err.message); end
end

function name = block_model (octave, source, parameters, inputs)
  name = new_model (octave);
  try
    add_block (source, [name '/B'], parameters{:});
    for k = 1:numel (inputs)
      input = sprintf ('U%d', k);
      value = inputs{k};
      oriented = {};
      if value(1) == 'r'
        value = value(2:end);
        oriented = {'VectorParams1D', 'off'};
      end
      add_block ('simulink/Sources/Constant', [name '/' input], 'Value', value, oriented{:});
      add_line (name, [input '/1'], sprintf ('B/%d', k));
    end
    add_block ('simulink/Sinks/Out1', [name '/Y']);
    add_line (name, 'B/1', 'Y/1');
  catch err
    close_system (name, 0);
    rethrow (err);
  end
end

function y = run_output (name, shape)
  % All samples of a vector, or the last sample of a matrix: a matrix is
  % logged along the third dimension or, in Octave Blocks, in a cell array.
  out = sim (name);
  y = out.yout;
  if iscell (y), y = y{end}; end
  y = double (y);
  if ndims (y) == 3, y = y(:,:,end); end
  if ~ isequal (size (y), shape) && shape(1) == 1, y = y(end,:); end
  if isequal (size (y, 2), shape(1)) && shape(2) == 1, y = y(end,:).'; end
  if ~ isequal (size (y), shape) && isvector (y) && numel (y) == prod (shape), y = reshape (y, shape); end
  assert (isequal (size (y), shape));
end

function set_and_run (name, block, varargin)
  set_param ([name '/' block], varargin{:});
  sim (name);
end

function check_error (command, identifier)
  try
    command ();
  catch err
    assert (strcmp (err.identifier, identifier), err.message);
    return;
  end
  error ('test_ob_signal_blocks:NoError', 'Expected %s', identifier);
end

function name = new_model (octave)
  name = sprintf ('ob_signal_%d', round (rand () * 1e8));
  new_system (name);
  if octave
    set_param (name, 'Solver', 'ode4');
  else
    set_param (name, 'SolverType', 'Fixed-step', 'Solver', 'ode4', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
  set_param (name, 'FixedStep', '.25', 'StopTime', '2', 'SaveFormat', 'Array');
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end

function count = input_count (block)
  ports = get_param (block, 'Ports');
  count = ports(1);
end
