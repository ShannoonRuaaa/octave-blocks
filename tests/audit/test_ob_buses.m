function test_ob_buses ()
  % Virtual buses: each element that a Bus Selector takes out has the value,
  % width and sample time of the signal that went into the Bus Creator.
  % Expected values are written by hand, not taken from either product.
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
  end
  warnings = warning ();
  restore = onCleanup (@() finish_test (octave, previous, warnings));
  if ~octave, warning ('off', 'Simulink:blocks:BusCreatorDuplicateNames'); end
  check_selection (octave);
  check_names (octave);
  check_nesting (octave);
  check_subsystems (octave);
  check_feedback (octave);
  check_vectors (octave);
  check_carried (octave);
  check_switches (octave);
  check_merge (octave);
  check_logged (octave);
  check_commands (octave);
  check_ports (octave);
  check_refusals (octave);
  check_editing (octave);
  if octave, check_native (); end
  disp ('Buses passed');
end

function check_selection (octave)
  % Any elements, in any order, also more than once.
  t = (0:8).'/4;
  vec = [t 2*t 3*t]; held = floor (2 * t) / 2; last = [7; t(1:end-1)];
  cases = {'held', held; 'vec', vec; 'last,vec,time', [last vec t]; 'time, held', [t held]; 'held,held', [held held]};
  for k = 1:size (cases, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_sources (name);
    add_bus (name, 'Bus', {'Scale', 'Hold', 'Time', 'Last'});
    add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', cases{k,1});
    add_line (name, 'Bus/1', 'Pick/1');
    finish_model (name, 'Pick');
    check_run (name, t, cases{k,2}, octave, k == 3);
    clear cleanup;
  end
  % The Commonly Used Blocks library and unnamed lines.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Clock', [name '/Time']);
  add_block ('simulink/Math Operations/Gain', [name '/Double'], 'Gain', '2');
  add_line (name, 'Time/1', 'Double/1');
  add_block ('simulink/Commonly Used Blocks/Bus Creator', [name '/Bus']);
  add_block ('simulink/Commonly Used Blocks/Bus Selector', [name '/Pick']);
  add_line (name, 'Time/1', 'Bus/2'); add_line (name, 'Double/1', 'Bus/1'); add_line (name, 'Bus/1', 'Pick/1');
  assert (strcmp (get_param ([name '/Pick'], 'OutputSignals'), 'signal1,signal2'));
  finish_model (name, 'Pick');
  check_run (name, t, [2*t t], octave, false);
end

function check_names (octave)
  % How the name of a line becomes the name of an element.
  t = (0:8).'/4;
  cases = {'a b', 'a b'; 'x.y', 'x:y'; 'x,y', 'x;y'; '  sides ', 'sides'; '1/s', '1/s'; '', 'signal1'
           'Double', 'Double (signal 1)'; 'signal2', 'signal2'};
  for k = 1:size (cases, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Clock', [name '/Time']);
    add_block ('simulink/Math Operations/Gain', [name '/Twice'], 'Gain', '2');
    add_line (name, 'Time/1', 'Twice/1');
    name_line (name, 'Time', cases{k,1}); name_line (name, 'Twice', 'Double');
    add_block ('simulink/Signal Routing/Bus Creator', [name '/Bus']);
    add_line (name, 'Time/1', 'Bus/1'); add_line (name, 'Twice/1', 'Bus/2');
    assert (isequal (reshape (get_param ([name '/Bus'], 'InputSignalNames'), 1, []), {strtrim(cases{k,1}), 'Double'}));
    add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', cases{k,2});
    add_line (name, 'Bus/1', 'Pick/1');
    finish_model (name, 'Pick');
    check_run (name, t, t, octave, false);
    clear cleanup;
  end
  % An unnamed line has the name that reaches it from before a subsystem,
  % a Goto block, a Signal Specification or a Bus Selector, but not from
  % before a Gain.
  cases = {'Subsystem', 'from'; 'Goto', 'from'; 'Specification', 'from'; 'Selector', 'from'; 'Gain', 'signal1'};
  for k = 1:size (cases, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Clock', [name '/Time']);
    name_line (name, 'Time', 'from');
    source = 'Path';
    switch cases{k,1}
      case 'Subsystem', add_block ('simulink/Ports & Subsystems/Subsystem', [name '/Path']);
      case 'Specification', add_block ('simulink/Signal Attributes/Signal Specification', [name '/Path']);
      case 'Gain', add_block ('simulink/Math Operations/Gain', [name '/Path']);
      case 'Goto'
        add_block ('simulink/Signal Routing/Goto', [name '/Path']);
        add_block ('simulink/Signal Routing/From', [name '/Other']);
        source = 'Other';
      case 'Selector'
        add_block ('simulink/Signal Routing/Bus Creator', [name '/First'], 'Inputs', '1');
        add_block ('simulink/Signal Routing/Bus Selector', [name '/Path'], 'OutputSignals', 'from');
        add_line (name, 'First/1', 'Path/1');
    end
    if strcmp (cases{k,1}, 'Selector'), add_line (name, 'Time/1', 'First/1');
    else, add_line (name, 'Time/1', 'Path/1'); end
    add_block ('simulink/Signal Routing/Bus Creator', [name '/Bus'], 'Inputs', '1');
    add_line (name, [source '/1'], 'Bus/1');
    add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', cases{k,2});
    add_line (name, 'Bus/1', 'Pick/1');
    finish_model (name, 'Pick');
    check_run (name, t, t, octave, false);
    clear cleanup;
  end
end

function check_nesting (octave)
  t = (0:8).'/4;
  vec = [t 2*t 3*t]; held = floor (2 * t) / 2; last = [7; t(1:end-1)];
  cases = {'inner.held,last', 'off', '', [held last]
           'last,inner.deep.vec', 'off', '', [last vec]
           'last,inner.held', 'on', 'held,last', [held last]
           'inner.deep,last', 'on', 'deep.vec,last,deep.time', [vec last t]
           'inner.deep', 'off', 'time,vec', [t vec]
           'inner.deep', 'on', 'time,vec', [t vec]};
  for k = 1:size (cases, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_sources (name);
    add_bus (name, 'Deep', {'Scale', 'Time'}); name_line (name, 'Deep', 'deep');
    add_bus (name, 'Inner', {'Deep', 'Hold'}); name_line (name, 'Inner', 'inner');
    add_bus (name, 'Bus', {'Last', 'Inner'});
    add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', cases{k,1}, 'OutputAsBus', cases{k,2});
    add_line (name, 'Bus/1', 'Pick/1');
    final = 'Pick';
    if ~isempty (cases{k,3})
      final = 'Again';
      add_block ('simulink/Signal Routing/Bus Selector', [name '/Again'], 'OutputSignals', cases{k,3});
      add_line (name, 'Pick/1', 'Again/1');
    end
    finish_model (name, final);
    check_run (name, t, cases{k,4}, octave, k == 4);
    clear cleanup;
  end
end

function check_subsystems (octave)
  % The second of three inputs of a subsystem is a nested bus. The body
  % selects from it and returns another bus beside an ordinary output.
  lib = 'simulink/Ports & Subsystems/';
  t = (0:8).'/4;
  vec = [t 2*t 3*t]; held = floor (2 * t) / 2; last = [7; t(1:end-1)];
  for kind = {'Subsystem', 'Atomic Subsystem', 'Enabled Subsystem', 'Triggered Subsystem'}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_sources (name);
    add_bus (name, 'Inner', {'Scale', 'Hold'}); name_line (name, 'Inner', 'inner');
    add_bus (name, 'Bus', {'Inner', 'Last'});
    body = [name '/Body'];
    add_block ([lib kind{1}], body);
    delete_line (body, 'In1/1', 'Out1/1');
    add_block ('simulink/Sources/In1', [body '/In2']); add_block ('simulink/Sources/In1', [body '/In3']);
    add_block ('simulink/Sinks/Out1', [body '/Out2']);
    add_block ('simulink/Signal Routing/Bus Selector', [body '/Take'], 'OutputSignals', 'last,inner.vec');
    add_line (body, 'In2/1', 'Take/1');
    add_block ('simulink/Math Operations/Gain', [body '/Minus'], 'Gain', '-1');
    add_line (body, 'Take/2', 'Minus/1');
    name_line (body, 'Minus', 'minus');
    add_bus (body, 'Give', {'In2', 'Minus', 'In3'});
    add_line (body, 'Give/1', 'Out1/1');
    add_block ('simulink/Math Operations/Subtract', [body '/Less']);
    add_line (body, 'Take/1', 'Less/1'); add_line (body, 'In1/1', 'Less/2'); add_line (body, 'Less/1', 'Out2/1');
    add_line (name, 'Time/1', 'Body/1'); add_line (name, 'Bus/1', 'Body/2'); add_line (name, 'Hold/1', 'Body/3');
    active = true (size (t));
    if any (strcmp (kind{1}, {'Enabled Subsystem', 'Triggered Subsystem'}))
      add_block ('simulink/Math Operations/Bias', [name '/Control'], 'Bias', '-.875');
      add_line (name, 'Hold/1', 'Control/1');
      active = held > .875;
      port = '/Enable';
      if kind{1}(1) == 'T', port = '/Trigger'; active = t == 1; end
      add_line (name, 'Control/1', ['Body' port]);
    end
    add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', 'minus,signal1.inner.held,held');
    add_line (name, 'Body/1', 'Pick/1');
    finish_model (name, 'Pick');
    add_block ('simulink/Sinks/Out1', [name '/Other']); add_line (name, 'Body/2', 'Other/1');
    expected = [-vec held held last-t];
    shown = zeros (1, size (expected, 2));
    for k = 1:numel (t)
      if active(k), shown = expected(k,:); end
      expected(k,:) = shown;
    end
    check_run (name, t, expected, octave, kind{1}(1) ~= 'T');
    clear cleanup;
  end
  % The bus is the only output, and has an initial value while disabled.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_sources (name);
  add_bus (name, 'Bus', {'Hold', 'Time'});
  add_block ([lib 'Enabled Subsystem'], [name '/Body']);
  set_param ([name '/Body/Out1'], 'InitialOutput', '9');
  add_block ('simulink/Math Operations/Bias', [name '/Control'], 'Bias', '-.875');
  add_line (name, 'Hold/1', 'Control/1');
  add_line (name, 'Bus/1', 'Body/1'); add_line (name, 'Control/1', 'Body/Enable');
  add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', 'time,held');
  add_line (name, 'Body/1', 'Pick/1');
  finish_model (name, 'Pick');
  expected = [t held];
  expected(held < .875,:) = 9;
  check_run (name, t, expected, octave, true);
end

function check_feedback (octave)
  % A state passes through the bus that its own input comes from.
  t = (0:8).'/4;
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Discrete/Unit Delay', [name '/State'], 'SampleTime', '.25', 'InitialCondition', '[1 2]');
  add_block ('simulink/Sources/Constant', [name '/Step'], 'Value', '3');
  name_line (name, 'State', 'state'); name_line (name, 'Step', 'step');
  add_bus (name, 'Bus', {'Step', 'State'});
  add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', 'state,step');
  add_line (name, 'Bus/1', 'Pick/1');
  add_block ('simulink/Math Operations/Add', [name '/Next']);
  add_line (name, 'Pick/1', 'Next/1'); add_line (name, 'Pick/2', 'Next/2'); add_line (name, 'Next/1', 'State/1');
  add_block ('simulink/Sinks/Out1', [name '/Out1']); add_line (name, 'State/1', 'Out1/1');
  check_run (name, t, [1+12*t 2+12*t], octave, true);
end

function check_vectors (octave)
  % Most blocks read a bus as a vector: its elements in order, those of an
  % inner bus where that bus is.
  t = (0:8).'/4;
  v = [t 2*t 3*t floor(2 * t)/2 t];
  sums = .25 * cumsum ([zeros(1, 5); v(1:end-1,:)]);
  cases = {{'simulink/Math Operations/Gain', 'Gain', '2'}, 2*v, true
           {'simulink/Math Operations/Sum'}, 2*v, false
           {'simulink/Signal Routing/Mux'}, [v v], true
           {'simulink/Signal Attributes/Bus to Vector'}, v, true
           {'simulink/Signal Routing/Demux', 'Outputs', '5'}, v, false
           {'simulink/Signal Routing/Selector', 'InputPortWidth', '5', 'Indices', '[4 1]'}, v(:,[4 1]), false
           {'simulink/Math Operations/Sum of Elements'}, sum(v, 2), false
           {'simulink/Discrete/Unit Delay', 'InitialCondition', '[1 2 3 4 5]', 'SampleTime', '.5'}, [1 2 3 4 5; 1 2 3 4 5; 0 0 0 0 0; 0 0 0 0 0; v([3 3 5 5 7],:)], false
           {'simulink/Discrete/Discrete-Time Integrator', 'SampleTime', '.25'}, sums, true
           {'simulink/Discontinuities/Saturation', 'UpperLimit', '1', 'LowerLimit', '-1'}, min(v, 1), false};
  for k = 1:size (cases, 1) + 1
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_sources (name);
    add_bus (name, 'Inner', {'Scale', 'Hold'}); name_line (name, 'Inner', 'inner');
    add_bus (name, 'Bus', {'Inner', 'Time'});
    if k > size (cases, 1)
      add_block ('simulink/Sinks/Out1', [name '/Out']);
      add_line (name, 'Bus/1', 'Out/1');
      check_run (name, t, v, octave, true);
      clear cleanup;
      break;
    end
    block = cases{k,1};
    add_block (block{1}, [name '/Block'], block{2:end});
    ports = get_param ([name '/Block'], 'Ports');
    for port = 1:ports(1), add_line (name, 'Bus/1', sprintf ('Block/%d', port)); end
    finish_model (name, 'Block');
    check_run (name, t, cases{k,2}, octave, cases{k,3});
    clear cleanup;
  end
  % Inside an enabled subsystem, and a bus of one matrix.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_sources (name);
  add_bus (name, 'Bus', {'Hold', 'Time'});
  body = [name '/Body'];
  add_block ('simulink/Ports & Subsystems/Enabled Subsystem', body);
  delete_line (body, 'In1/1', 'Out1/1');
  add_block ('simulink/Math Operations/Gain', [body '/Gain'], 'Gain', '3');
  add_line (body, 'In1/1', 'Gain/1'); add_line (body, 'Gain/1', 'Out1/1');
  add_line (name, 'Bus/1', 'Body/1');
  add_block ('simulink/Math Operations/Bias', [name '/After'], 'Bias', '-.9');
  add_line (name, 'Time/1', 'After/1'); add_line (name, 'After/1', 'Body/Enable');
  finish_model (name, 'Body');
  check_run (name, t, 3 * [floor(2 * t)/2, t] .* repmat (t > .9, 1, 2), octave, true);
  clear cleanup;
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Constant', [name '/Table'], 'Value', '[1 2;3 4]');
  add_bus (name, 'Bus', {'Table'});
  add_block ('simulink/Math Operations/Gain', [name '/Gain'], 'Gain', '2');
  add_block ('simulink/Math Operations/Reshape', [name '/List']);
  add_line (name, 'Bus/1', 'Gain/1'); add_line (name, 'Gain/1', 'List/1');
  finish_model (name, 'List');
  check_run (name, t, repmat ([2 6 4 8], 9, 1), octave, false);
end

function check_carried (octave)
  % These blocks work on each element of a bus by itself, at its own rate,
  % and a Bus Selector after them still finds the names.
  t = (0:8).'/4;
  held = floor (2 * t) / 2;
  late = @(x, steps, first) [repmat(first, steps, size (x, 2)); x(1:end-steps,:)];
  vec = [t 2*t 3*t];
  cases = {{'Discrete/Unit Delay'}, [late(held, 2, 0) late(vec, 1, 0) late(t, 1, 0)], true
           {'Discrete/Unit Delay', 'InitialCondition', '5', 'SampleTime', '.25'}, [late(held, 1, 5) late(vec, 1, 5) late(t, 1, 5)], true
           {'Discrete/Memory', 'InitialCondition', '5'}, [late(held, 1, 5) late(vec, 1, 5) late(t, 1, 5)], false
           {'Discrete/Delay', 'DelayLength', '2'}, [late(held, 4, 0) late(vec, 2, 0) late(t, 2, 0)], false
           {'Discrete/Zero-Order Hold', 'SampleTime', '.5'}, [held held*[1 2 3] held], false
           {'Signal Attributes/Rate Transition', 'OutPortSampleTime', '.5'}, [held held*[1 2 3] held], false
           {'Signal Attributes/Signal Specification'}, [held vec t], false};
  for k = 1:size (cases, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_sources (name);
    add_bus (name, 'Inner', {'Scale', 'Hold'}); name_line (name, 'Inner', 'inner');
    add_bus (name, 'Bus', {'Inner', 'Time'});
    block = cases{k,1};
    add_block (['simulink/' block{1}], [name '/Block'], block{2:end});
    add_line (name, 'Bus/1', 'Block/1');
    add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', 'inner.held,inner.vec,time');
    add_line (name, 'Block/1', 'Pick/1');
    finish_model (name, 'Pick');
    check_run (name, t, cases{k,2}, octave, cases{k,3});
    clear cleanup;
  end
end

function check_switches (octave)
  t = (0:8).'/4;
  held = floor (2 * t) / 2;
  % After .9 s the bus keeps the values of the step before.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_sources (name);
  add_bus (name, 'Bus', {'Scale', 'Hold'});
  add_block ('simulink/Signal Routing/Switch', [name '/Keep'], 'Threshold', '.9');
  add_block ('simulink/Discrete/Unit Delay', [name '/Store'], 'SampleTime', '.25');
  add_line (name, 'Store/1', 'Keep/1'); add_line (name, 'Time/1', 'Keep/2'); add_line (name, 'Bus/1', 'Keep/3');
  add_line (name, 'Keep/1', 'Store/1');
  add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', 'held,vec');
  add_line (name, 'Keep/1', 'Pick/1');
  finish_model (name, 'Pick');
  check_run (name, t, [min(held, .5) min(t, .75)*[1 2 3]], octave, true);
  clear cleanup;
  % Two buses with the same names, also when one element has another width.
  for block = {{'Manual Switch', 'sw', '0'}, {'Multiport Switch', 'Inputs', '2'}}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_sources (name);
    add_block ('simulink/Math Operations/Gain', [name '/Minus'], 'Gain', '-1');
    add_line (name, 'Time/1', 'Minus/1'); name_line (name, 'Minus', 'vec');
    add_bus (name, 'First', {'Scale', 'Hold'}); add_bus (name, 'Second', {'Minus', 'Hold'});
    add_block (['simulink/Signal Routing/' block{1}{1}], [name '/Choose'], block{1}{2:end});
    first = 1;
    if strcmp (block{1}{1}, 'Multiport Switch')
      add_block ('simulink/Sources/Constant', [name '/Two'], 'Value', '2'); add_line (name, 'Two/1', 'Choose/1');
      first = 2;
    end
    add_line (name, 'First/1', sprintf ('Choose/%d', first)); add_line (name, 'Second/1', sprintf ('Choose/%d', first + 1));
    add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', 'held,vec');
    add_line (name, 'Choose/1', 'Pick/1');
    finish_model (name, 'Pick');
    check_run (name, t, [held -t -t -t], octave, true);
    clear cleanup;
  end
  % With other names the block chooses between vectors.
  for picked = [false true]
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_sources (name);
    add_bus (name, 'First', {'Time', 'Hold'}); add_bus (name, 'Second', {'Hold', 'Time'});
    add_block ('simulink/Signal Routing/Manual Switch', [name '/Choose'], 'sw', '0');
    add_line (name, 'First/1', 'Choose/1'); add_line (name, 'Second/1', 'Choose/2');
    if picked
      check_error (@() run_with (name, 'Choose', {'simulink/Signal Routing/Bus Selector', 'OutputSignals', 'held'}, octave), octave, 'ob_simulink:BusExpected');
    else
      finish_model (name, 'Choose');
      check_run (name, t, [held t], octave, false);
    end
    clear cleanup;
  end
end

function check_merge (octave)
  % Two enabled subsystems that each make the same bus.
  t = (0:8).'/4;
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Clock', [name '/Time']);
  add_block ('simulink/Math Operations/Gain', [name '/Minus'], 'Gain', '-1'); add_line (name, 'Time/1', 'Minus/1');
  add_block ('simulink/Math Operations/Bias', [name '/Before'], 'Bias', '.6'); add_line (name, 'Minus/1', 'Before/1');
  add_block ('simulink/Math Operations/Bias', [name '/After'], 'Bias', '-.6'); add_line (name, 'Time/1', 'After/1');
  add_block ('simulink/Signal Routing/Merge', [name '/Merge']);
  controls = {'Before', 'After'};
  for k = 1:2
    body = sprintf ('%s/Body%d', name, k);
    add_block ('simulink/Ports & Subsystems/Enabled Subsystem', body);
    delete_line (body, 'In1/1', 'Out1/1');
    add_block ('simulink/Math Operations/Gain', [body '/Scale'], 'Gain', sprintf ('%d', 10 * k)); add_line (body, 'In1/1', 'Scale/1');
    name_line (body, 'In1', 'plain'); name_line (body, 'Scale', 'scaled');
    add_bus (body, 'Bus', {'In1', 'Scale'}); add_line (body, 'Bus/1', 'Out1/1');
    add_line (name, 'Time/1', sprintf ('Body%d/1', k));
    add_line (name, [controls{k} '/1'], sprintf ('Body%d/Enable', k));
    add_line (name, sprintf ('Body%d/1', k), sprintf ('Merge/%d', k));
  end
  add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', 'scaled,plain');
  add_line (name, 'Merge/1', 'Pick/1');
  finish_model (name, 'Pick');
  check_run (name, t, [10*t.*(1 + (t > .6)) t], octave, true);
end

function check_logged (octave)
  % Out1 in a Dataset and To Workspace store one timeseries per element,
  % with the samples of that element; the other formats store a vector.
  t = (0:4).'/4;
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_sources (name); name_line (name, 'Hold', 'slow part');
  add_block ('simulink/Sources/Constant', [name '/Fixed'], 'Value', '7'); name_line (name, 'Fixed', 'fixed');
  add_bus (name, 'Inner', {'Scale', 'Hold'}); name_line (name, 'Inner', 'inner');
  add_bus (name, 'Bus', {'Inner', 'Fixed'});
  add_block ('simulink/Sinks/Out1', [name '/Out']); add_line (name, 'Bus/1', 'Out/1');
  add_block ('simulink/Sinks/To Workspace', [name '/Store'], 'VariableName', 'stored'); add_line (name, 'Bus/1', 'Store/1');
  set_run (name, t, octave);
  set_param (name, 'SaveFormat', 'Dataset');
  out = sim (name);
  element = out.yout.getElement (1);
  for values = {element.Values, out.stored}
    found = values{1};
    assert (isequal (fieldnames (found), {'inner'; 'fixed'}) && isequal (fieldnames (found.inner), {'vec'; 'slow_part'}));
    assert (strcmp (found.inner.slow_part.Name, 'slow_part'));
    assert (isequal (found.inner.vec.Data, t * [1 2 3]) && isequal (found.inner.vec.Time, t));
    assert (isequal (found.inner.slow_part.Data, [0; .5; 1]) && isequal (found.inner.slow_part.Time, [0; .5; 1]));
    assert (isequal (found.fixed.Data, 7) && isequal (found.fixed.Time, 0));
  end
  set_param (name, 'SaveFormat', 'StructureWithTime');
  out = sim (name);
  assert (isequal (out.yout.signals.dimensions, 5));
  assert (isequal (out.yout.signals.values, [t*[1 2 3], floor(2 * t)/2, repmat(7, 5, 1)]));
  if octave, set_param (name, 'SaveFormat', 'Array'); check_reload (name); end
end

function check_commands (octave)
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_sources (name);
  bus = [name '/Bus']; pick = [name '/Pick'];
  add_bus (name, 'Bus', {'Scale', 'Hold', 'Time'});
  add_block ('simulink/Signal Routing/Bus Selector', pick, 'OutputSignals', 'held , vec');
  add_line (name, 'Bus/1', 'Pick/1');
  assert (strcmp (get_param (pick, 'OutputSignals'), 'held,vec'));
  assert (isequal (get_param (pick, 'Ports'), [1 2 0 0 0 0 0 0 0 0]));
  handles = get_param (pick, 'PortHandles');
  assert (strcmp (get_param (handles.Outport(2), 'Name'), '<vec>'));
  assert (isequal (reshape (get_param (pick, 'OutputSignalNames'), 1, []), {'', ''}));
  set_param (pick, 'OutputAsBus', 'on');
  assert (isequal (get_param (pick, 'Ports'), [1 1 0 0 0 0 0 0 0 0]));
  assert (strcmp (get_param (bus, 'BlockType'), 'BusCreator') && strcmp (get_param (pick, 'BlockType'), 'BusSelector'));
  % A name belongs to the output port and survives when its line goes.
  delete_line (name, 'Hold/1', 'Bus/2');
  assert (isequal (reshape (get_param (bus, 'InputSignalNames'), 1, []), {'vec', '', 'time'}));
  line = add_line (name, 'Hold/1', 'Bus/2');
  assert (strcmp (get_param (line, 'Name'), 'held'));
  set_param (line, 'Name', 'kept');
  handles = get_param (bus, 'LineHandles');
  assert (strcmp (get_param (handles.Inport(2), 'Name'), 'kept') && handles.Outport(1) ~= -1);
  handles = get_param (bus, 'PortHandles');
  assert (numel (handles.Inport) == 3 && numel (handles.Outport) == 1 && isempty (handles.Enable));
  assert (get_param (handles.Inport(3), 'PortNumber') == 3 && strcmp (get_param (handles.Inport(3), 'Parent'), bus));
  % A list of names requires these names.
  set_param (bus, 'Inputs', 'vec,kept');
  assert (isequal (get_param (bus, 'Ports'), [2 1 0 0 0 0 0 0 0 0]));
  for bad = {{bus, 'Inputs', '0'}, {bus, 'Inputs', '-2'}, {pick, 'OutputSignals', ''}, {pick, 'OutputSignals', 'a,,b'}, ...
             {pick, 'OutputSignals', 'a.'}, {pick, 'OutputAsBus', 'maybe'}, {bus, 'DisplayOption', 'names'}, {handles.Inport(1), 'Name', 'x'}}
    check_error (@() set_param (bad{1}{:}), octave, 'ob_simulink:InvalidParameter');
  end
  set_param (pick, 'OutputAsBus', 'off');
  handles = get_param (pick, 'PortHandles');
  check_error (@() set_param (handles.Outport(1), 'Name', 'x'), octave, 'ob_simulink:InvalidParameter');
end

function check_ports (octave)
  % A bus reports its total width and the dimensions of each signal.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_sources (name);
  add_bus (name, 'Inner', {'Scale', 'Hold'}); name_line (name, 'Inner', 'inner');
  add_block ('simulink/Ports & Subsystems/Subsystem', [name '/Body']);
  add_line (name, 'Inner/1', 'Body/1');
  add_bus (name, 'Bus', {'Time', 'Body'});
  add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', 'inner.held,inner');
  add_line (name, 'Bus/1', 'Pick/1');
  add_block ('simulink/Sinks/Terminator', [name '/End']); add_line (name, 'Pick/2', 'End/1');
  add_block ('simulink/Sinks/Out1', [name '/Out1']); add_line (name, 'Pick/1', 'Out1/1');
  set_run (name, (0:8).'/4, octave);
  if ~octave, feval (name, [], [], [], 'compile'); end
  paths = {[name '/Body'], [name '/Body/In1'], [name '/Bus'], [name '/Pick'], [name '/End']};
  widths = get_param (paths, 'CompiledPortWidths');
  dimensions = get_param (paths, 'CompiledPortDimensions');
  if ~octave, feval (name, [], [], [], 'term'); end
  pair = [-2 2 1 3 1 1]; all = [-2 3 1 1 1 3 1 1];
  expected = {4, 4, pair, pair; [], 4, [], pair; [1 4], 5, [1 1 pair], all; 5, [1 4], all, [1 1 pair]; 4, [], pair, []};
  for k = 1:numel (paths)
    actual = {widths{k}.Inport, widths{k}.Outport, dimensions{k}.Inport, dimensions{k}.Outport};
    for j = 1:4, assert (isequal (actual{j}(:), expected{k,j}(:))); end
  end
end

function check_refusals (octave)
  take = {'simulink/Signal Routing/Bus Selector', 'OutputSignals'};
  cases = {[take {'absent'}], 'ob_simulink:BusElementNotFound'
           [take {'Held'}], 'ob_simulink:BusElementNotFound'
           [take {'inner.held.deeper'}], 'ob_simulink:BusElementNotFound'
           [take {'inner.absent'}], 'ob_simulink:BusElementNotFound'
           {'simulink/Continuous/Transfer Fcn'}, 'ob_simulink:BusInput'
           {'simulink/Signal Routing/Switch'}, 'ob_simulink:BusInput'
           {'simulink/Signal Attributes/Signal Specification', 'Dimensions', '9'}, 'ob_simulink:BusInput'
           {'simulink/Signal Routing/Selector', 'InputPortWidth', '2', 'Indices', '1'}, 'ob_simulink:InvalidParameter'
           {'simulink/Signal Attributes/Signal Conversion', 'ConversionOutput', 'Nonvirtual bus'}, 'ob_simulink:UnsupportedFeature'};
  for k = 1:size (cases, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_sources (name);
    add_bus (name, 'Inner', {'Scale', 'Hold'}); name_line (name, 'Inner', 'inner');
    add_bus (name, 'Bus', {'Inner', 'Time'});
    check_error (@() run_with (name, 'Bus', cases{k,1}, octave), octave, cases{k,2});
    clear cleanup;
  end
  % A Bus Selector and a virtual-bus conversion need a bus.
  cases = {[take {'vec'}], {'simulink/Signal Attributes/Signal Conversion', 'ConversionOutput', 'Virtual bus'}};
  for k = 1:2
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_sources (name);
    check_error (@() run_with (name, 'Scale', cases{k}, octave), octave, 'ob_simulink:BusExpected');
    clear cleanup;
  end
  % The names that Inputs lists are not the names of the lines.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_sources (name);
  add_bus (name, 'Bus', {'Scale', 'Hold'});
  set_param ([name '/Bus'], 'Inputs', 'held,vec');
  check_error (@() run_with (name, 'Bus', [take {'vec'}], octave), octave, 'ob_simulink:BusNameMismatch');
  clear cleanup;
  % A matrix fits no vector, nor do a row and a column together.
  for shapes = {{'[1 2;3 4]', '5'}, {'[1 2 3]', '[4;5]'}}
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    for k = 1:2
      add_block ('simulink/Sources/Constant', sprintf ('%s/C%d', name, k), 'Value', shapes{1}{k}, 'VectorParams1D', 'off');
    end
    add_bus (name, 'Bus', {'C1', 'C2'});
    check_error (@() run_with (name, 'Bus', {'simulink/Math Operations/Gain'}, octave), octave, 'ob_simulink:BusInput');
    clear cleanup;
  end
  % A bus cannot contain itself.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_sources (name);
  add_bus (name, 'Bus', {'Scale', 'Bus'});
  check_error (@() run_with (name, 'Bus', [take {'vec'}], octave), octave, 'octave_blocks:AlgebraicLoop');
  clear cleanup;
  if ~octave, return; end
  % Simulink takes the first of these two, and reports its own error for the other.
  cases = {{'simulink/Signal Attributes/Signal Specification', 'Dimensions', '2'}, 'ob_simulink:BusInput'
           {'simulink/Ports & Subsystems/For Each Subsystem'}, 'ob_simulink:UnsupportedFeature'};
  for k = 1:size (cases, 1)
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_sources (name);
    add_bus (name, 'Bus', {'Hold', 'Time'});
    check_error (@() run_with (name, 'Bus', cases{k,1}, octave), octave, cases{k,2});
    clear cleanup;
  end
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  creator = 'simulink/Signal Routing/Bus Creator';
  check_error (@() add_block (creator, [name '/A'], 'NonVirtualBus', 'on'), octave, 'ob_simulink:UnsupportedFeature');
  check_error (@() add_block (creator, [name '/B'], 'OutDataTypeStr', 'Bus: Any'), octave, 'ob_simulink:UnsupportedFeature');
end

function check_editing (octave)
  % A diagram that was saved and loaded can still be changed.
  t = (0:8).'/4;
  held = floor (2 * t) / 2; last = [7; t(1:end-1)];
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_sources (name);
  add_bus (name, 'Inner', {'Scale', 'Hold'}); name_line (name, 'Inner', 'inner');
  add_bus (name, 'Bus', {'Inner', 'Time'});
  add_block ('simulink/Ports & Subsystems/Subsystem', [name '/Body']); add_line (name, 'Bus/1', 'Body/1');
  add_block ('simulink/Signal Routing/Bus Selector', [name '/Pick'], 'OutputSignals', 'inner.held,inner.vec');
  add_line (name, 'Body/1', 'Pick/1');
  finish_model (name, 'Pick');
  if octave
    file = [tempname() '.mat'];
    remove = onCleanup (@() delete (file));
    save_system (name, file);
    load_system (file);
    [~, name] = fileparts (file);
    cleanup = onCleanup (@() close_system (name, 0));
  end
  set_param ([name '/Bus'], 'Inputs', '3');
  add_line (name, 'Last/1', 'Bus/3');
  name_line (name, 'Hold', 'renamed');
  set_param ([name '/Pick'], 'OutputSignals', 'inner.renamed,last');
  assert (isequal (reshape (get_param ([name '/Bus'], 'InputSignalNames'), 1, []), {'inner', 'time', 'last'}));
  check_run (name, t, [held last], octave, false);
end

function check_native ()
  % Native mode keeps its answer.
  ob_simulink ('compatibility', 'native');
  restore = onCleanup (@() ob_simulink ('compatibility', 'R2026b'));
  new_system ('audit_buses_native');
  cleanup = onCleanup (@() close_system ('audit_buses_native', 0));
  check_error (@() add_block ('simulink/Signal Routing/Bus Creator', 'audit_buses_native/Bus'), true, 'ob_simulink:UnsupportedBlock');
  clear cleanup;
  clear restore;
end

function add_sources (name)
  % Lines vec = time * [1 2 3], held every .5, last = time one step ago.
  add_block ('simulink/Sources/Clock', [name '/Time']);
  add_block ('simulink/Math Operations/Gain', [name '/Scale'], 'Gain', '[1 2 3]');
  add_block ('simulink/Discrete/Zero-Order Hold', [name '/Hold'], 'SampleTime', '.5');
  add_block ('simulink/Discrete/Unit Delay', [name '/Last'], 'SampleTime', '.25', 'InitialCondition', '7');
  for block = {'Scale', 'Hold', 'Last'}, add_line (name, 'Time/1', [block{1} '/1']); end
  name_line (name, 'Time', 'time'); name_line (name, 'Scale', 'vec');
  name_line (name, 'Hold', 'held'); name_line (name, 'Last', 'last');
end

function add_bus (name, block, sources)
  add_block ('simulink/Signal Routing/Bus Creator', [name '/' block], 'Inputs', sprintf ('%d', numel (sources)));
  for k = 1:numel (sources), add_line (name, [sources{k} '/1'], sprintf ('%s/%d', block, k)); end
end

function name_line (name, block, text)
  handles = get_param ([name '/' block], 'PortHandles');
  set_param (handles.Outport(1), 'Name', text);
end

function run_with (name, source, block, octave)
  add_block (block{1}, [name '/Block'], block{2:end});
  ports = get_param ([name '/Block'], 'Ports');
  for k = 1:ports(1), add_line (name, [source '/1'], sprintf ('Block/%d', k)); end
  finish_model (name, 'Block');
  set_run (name, (0:4).'/4, octave);
  sim (name);
end

function check_error (action, octave, identifier)
  found = '';
  try
    action ();
  catch err
    found = err.identifier;
  end
  assert (~isempty (found));
  if octave, assert (strcmp (found, identifier), [found ' instead of ' identifier]); end
end

function name = new_model (octave)
  name = 'audit_buses';
  new_system (name);
end

function finish_model (name, source)
  ports = get_param ([name '/' source], 'Ports');
  for k = 1:ports(2)
    add_block ('simulink/Sinks/Out1', sprintf ('%s/Out%d', name, k));
    add_line (name, sprintf ('%s/%d', source, k), sprintf ('Out%d/1', k));
  end
end

function set_run (name, t, octave)
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
  set_param (name, 'Solver', 'ode4', 'FixedStep', '.25', 'StopTime', sprintf ('%.17g', t(end)), 'SaveFormat', 'Array');
end

function check_run (name, t, expected, octave, compiled)
  set_run (name, t, octave);
  modes = {'normal'};
  if octave && compiled, modes = {'normal', 'accelerator'}; end
  for mode = modes
    set_param (name, 'SimulationMode', mode{1});
    out = sim (name);
    actual = out.yout;
    assert (isequal (size (actual), size (expected)));
    assert (max (abs (actual(:) - expected(:))) < 1e-12);
    if strcmp (mode{1}, 'accelerator'), assert (out.SimulationMetadata.Accelerated); end
  end
  if ~octave, return; end
  check_reload (name);
  if ~compiled, return; end
  % The model behind the diagram has no buses, also in generated C.
  [model, config, options] = ob_simulink ('get_model', name);
  result = ob_run (model, t.', options);
  ports = find (strcmp ({model.blocks.type}, 'Outport'));
  actual = [];
  for port = ports
    actual = [actual cell2mat(cellfun (@(v) reshape (v, 1, []), result.values(:,port), 'UniformOutput', false))];
  end
  assert (max (abs (actual(:) - expected(:))) < 1e-12);
  folder = tempname ();
  mkdir (folder);
  remove = onCleanup (@() remove_folder (folder));
  source = fullfile (folder, 'buses.c');
  binary = fullfile (folder, 'buses.exe');
  ob_codegen (model, source, config, options, struct ('standalone', true));
  [status, text] = system (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE "%s" -lm -o "%s"', source, binary));
  assert (status == 0, text);
  [status, text] = system (['"' binary '"']);
  assert (status == 0);
  lines = strsplit (strtrim (text), sprintf ('\n'));
  lines = lines(~cellfun (@isempty, regexp (lines, '^[-+0-9.]')));
  values = str2num (strjoin (lines, ';'));
  assert (size (values, 1) == numel (t));
  for k = 1:size (expected, 2)
    column = max (abs (values - repmat (expected(:,k), 1, size (values, 2))), [], 1);
    assert (any (column < 1e-9));
  end
end

function check_reload (name)
  % The diagram that load_system opens has the same blocks, parameters,
  % ports and line names, and gives the same results.
  expected = sim (name);
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup = onCleanup (@() close_system (copy, 0));
  paths = find_system (name);
  assert (isequal (strrep (find_system (copy), copy, ''), strrep (paths, name, '')));
  for k = 2:numel (paths)
    other = strrep (paths{k}, name, copy);
    fields = {'BlockType', 'Ports', 'InputSignalNames', 'OutputSignalNames'};
    if ~any (get_param (paths{k}, 'Ports')), fields = fields(1:2); end    % a control port
    for field = fields
      assert (isequal (get_param (other, field{1}), get_param (paths{k}, field{1})));
    end
  end
  for field = {'Inputs', 'OutputSignals', 'OutputAsBus'}
    for kind = {'BusCreator', 'BusSelector'}
      if strcmp (kind{1}, 'BusCreator') ~= strcmp (field{1}, 'Inputs'), continue; end
      blocks = find_system (name, 'BlockType', kind{1});
      assert (isequal (get_param (strrep (blocks, name, copy), field{1}), get_param (blocks, field{1})));
    end
  end
  out = sim (copy);
  assert (isequal (out.yout, expected.yout));
end

function remove_folder (folder)
  confirm_recursive_rmdir (false, 'local');
  rmdir (folder, 's');
end

function finish_test (octave, previous, warnings)
  warning (warnings);
  if octave, ob_simulink ('compatibility', previous); end
end
