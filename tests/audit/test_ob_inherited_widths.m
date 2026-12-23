function test_ob_inherited_widths ()
  % Run this same diagram under MATLAB/Simulink or Octave Blocks.
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
    previous = '';
  end
  name = 'ob_width_audit';
  new_system (name);
  cleanup = onCleanup (@() finish_width_test (name, octave, previous));
  % Create consumers first. Inference must follow wires, not block IDs.
  add_block ('simulink/Signal Routing/Demux', [name '/D']);
  add_block ('simulink/Signal Routing/Mux', [name '/M']);
  add_block ('simulink/Sources/Constant', [name '/A'], 'Value', '[1 2]');
  add_block ('simulink/Sources/Constant', [name '/B'], 'Value', '3');
  add_block ('simulink/Sinks/Out1', [name '/Y1']);
  add_block ('simulink/Sinks/Out1', [name '/Y2']);
  add_line (name, 'A/1', 'M/1');
  add_line (name, 'B/1', 'M/2');
  add_line (name, 'M/1', 'D/1');
  add_line (name, 'D/1', 'Y1/1');
  add_line (name, 'D/2', 'Y2/1');
  set_param (name, 'StopTime', '1', 'SaveFormat', 'Array', ...
             'ReturnWorkspaceOutputs', 'on');
  if ~octave, set_param (name, 'SaveOutput', 'on'); end
  check_split (name, octave, [2 1], [1 2 3]);
  set_param ([name '/A'], 'Value', '[1;2;4;5]');
  set_param ([name '/M'], 'Inputs', '[-1 1]');
  for item = {{'[1 -1]', [1 4]}, {'[-1 2]', [3 2]}, {'[-1 -1]', [3 2]}}
    pair = item{1};
    set_param ([name '/D'], 'Outputs', pair{1});
    check_split (name, octave, pair{2}, [1 2 4 5 3]);
    assert (strcmp (get_param ([name '/M'], 'Inputs'), '[-1 1]'));
    assert (strcmp (get_param ([name '/D'], 'Outputs'), pair{1}));
  end
  set_param ([name '/D'], 'Outputs', '[2 2]');
  reject_split (name, octave, 'ob_simulink:DemuxWidth');
  set_param ([name '/D'], 'Outputs', '[5 -1]');
  reject_split (name, octave, 'ob_simulink:DemuxWidth');
  set_param ([name '/D'], 'Outputs', '2');
  set_param ([name '/M'], 'Inputs', '[3 -1]');
  reject_split (name, octave, 'ob_simulink:MuxWidth');
  set_param ([name '/M'], 'Inputs', '2');
  delete_line (name, 'M/1', 'D/1');
  sub = [name '/Nested'];
  add_block ('built-in/SubSystem', sub);
  add_block ('simulink/Sources/In1', [sub '/In']);
  add_block ('simulink/Sources/Constant', [sub '/Tail'], 'Value', '6');
  add_block ('simulink/Signal Routing/Mux', [sub '/Join']);
  add_block ('simulink/Sinks/Out1', [sub '/Out']);
  add_line (sub, 'In/1', 'Join/1');
  add_line (sub, 'Tail/1', 'Join/2');
  add_line (sub, 'Join/1', 'Out/1');
  add_line (name, 'M/1', 'Nested/1');
  add_line (name, 'Nested/1', 'D/1');
  check_split (name, octave, [3 3], [1 2 4 5 3 6]);
  % A disabled body still has compiled port widths. Keep its enable
  % control separate from the vector data input.
  add_block ('built-in/EnablePort', [sub '/Enable']);
  add_block ('simulink/Sources/Constant', [name '/Gate'], 'Value', '0');
  add_line (name, 'Gate/1', 'Nested/Enable');
  out = sim (name);
  assert (isequal (out.yout(end,:), zeros (1,6)));
  if ~octave
    feval (name, [], [], [], 'compile');
    stop = onCleanup (@() feval (name, [], [], [], 'term'));
  end
  ports = get_param (sub, 'CompiledPortWidths');
  assert (isequal (ports.Inport, 5) && isequal (ports.Enable, 1));
  assert (isequal (ports.Outport, 6));
  check_ports ([sub '/Join'], [5 1], 6);
  if ~octave, clear stop; end
  disp ('Inherited Mux and Demux widths passed');
end

function check_split (name, octave, widths, expected)
  out = sim (name);
  assert (isequal (out.yout(end,:), expected));
  if octave
    lastwarn ('', '');
    model = ob_simulink ('get_model', name);
    [~, warning_id] = lastwarn ();
    if isequal (expected, [1 2 3])
      assert (strcmp (warning_id, 'ob_simulink:NonuniformDemux'));
    end
    [~, dims] = ob_check_diagram (model, 1);
    assert (isequal (dims, [widths(:) ones(2,1)]));
    compiled = ob_accelerate (model, [0 1]);
    assert (isequal (compiled.values{end,5}, expected(1:widths(1))'));
    assert (isequal (compiled.values{end,6}, expected(widths(1)+1:end)'));
  else
    feval (name, [], [], [], 'compile');
    stop = onCleanup (@() feval (name, [], [], [], 'term'));
  end
  check_ports ([name '/D'], sum(widths), widths);
  check_ports ([name '/Y2'], widths(2), []);
  if numel (expected) == 6
    check_ports ([name '/Nested'], 5, 6);
    check_ports ([name '/Nested/Join'], [5 1], 6);
  else
    check_ports ([name '/A'], [], sum(widths)-1);
    check_ports ([name '/M'], [sum(widths)-1 1], sum(widths));
  end
end

function check_ports (path, inputs, outputs)
  ports = get_param (path, 'CompiledPortWidths');
  assert (isequal (ports.Inport, inputs));
  assert (isequal (ports.Outport, outputs));
  assert (isempty (ports.Enable) && isempty (ports.Trigger));
end

function reject_split (name, octave, id)
  try
    sim (name);
  catch err
    if octave, assert (strcmp (err.identifier, id), err.message); end
    return;
  end
  error ('Accepted an inconsistent width specification');
end

function finish_width_test (name, octave, previous)
  close_system (name, 0);
  if octave, ob_simulink ('compatibility', previous); end
end
