function test_ob_compiled_dimensions ()
  % The same checks run on Simulink and the Octave R2026b profile.
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_shape_audit';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  block = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name, a, b);
  block ('Sources/Constant', 'Row', 'Value', '[1 2]');
  block ('Sources/Constant', 'Column', 'Value', '[3;4]');
  block ('Sources/Constant', 'Gate', 'Value', '0');
  block ('Sources/Constant', 'Matrix', 'Value', '[1 2;3 4]');
  block ('Signal Routing/Mux', 'Join');
  block ('Signal Routing/Demux', 'Split', 'Outputs', '[1 3]');
  block ('Ports & Subsystems/Enabled Subsystem', 'Body');
  wire ('Row/1', 'Join/1');
  wire ('Column/1', 'Join/2');
  wire ('Join/1', 'Split/1');
  wire ('Gate/1', 'Body/Enable');
  wire ('Matrix/1', 'Body/1');
  for k = 1:3
    block ('Sinks/Out1', sprintf ('Y%d', k));
  end
  wire ('Split/1', 'Y1/1');
  wire ('Split/2', 'Y2/1');
  wire ('Body/1', 'Y3/1');
  check_model (name, octave, [2 2 2]);
  set_param ([name '/Matrix'], 'Value', '[1 2 3;4 5 6]');
  check_model (name, octave, [2 2 3]);
  disp ('Compiled dimensions passed for vectors, matrices and enabled subsystems');
end

function check_model (name, octave, matrix)
  if ~octave
    feval (name, [], [], [], 'compile');
    stop = onCleanup (@() feval (name, [], [], [], 'term'));
  end
  check = @(id, inputs, outputs, enable) check_block ([name '/' id], inputs, outputs, enable);
  check ('Row', [], [1 2], []);
  check ('Column', [], [1 2], []);
  check ('Gate', [], [1 1], []);
  check ('Matrix', [], matrix, []);
  check ('Join', [1 2 1 2], [1 4], []);
  check ('Split', [1 4], [1 1 1 3], []);
  check ('Body', matrix, matrix, [1 1]);
  check ('Body/In1', [], matrix, []);
  check ('Body/Out1', matrix, [], []);
  check ('Y2', [1 3], [], []);
  check ('Y3', matrix, [], []);
  group = get_param ({[name '/Split']; [name '/Matrix']; [name '/Body/In1']}, 'CompiledPortDimensions');
  assert (isequal (size (group), [3 1]));
  assert (isequal (group{1}.Outport, [1 1 1 3]));
  assert (isequal (group{2}.Outport, matrix));
  assert (isequal (group{3}.Outport, matrix));
  widths = get_param ([name '/Body'], 'CompiledPortWidths');
  assert (isequal (widths.Outport, prod (matrix(2:end))));
end

function check_block (path, inputs, outputs, enable)
  info = get_param (path, 'CompiledPortDimensions');
  assert (isequal (info.Inport, inputs), [path ' inputs']);
  assert (isequal (info.Outport, outputs), [path ' outputs']);
  assert (isequal (info.Enable, enable), [path ' enable']);
  assert (isempty (info.Trigger) && isempty (info.Reset));
end

function finish_test (name, octave, previous)
  close_system (name, 0);
  if octave, ob_simulink ('compatibility', previous); end
end
