function test_ob_function_calls ()
  % Function-Call Generators and splits driving function-call subsystems.
  % Expected values are stepped by hand, not taken from a product.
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
  % Generator clock, data clock, body, wiring and start time.
  cases = {[.5 0], [], 'gain', 'single', 0
           [.5 .25], [], 'delay', 'single', 0
           [.5 .25], [], 'count', 'single', 1
           [.5 0], [], 'choice', 'single', 0
           [.5 .25], [], 'backward', 'single', 0
           -1, [], 'delay', 'single', .25
           -1, [.25 0], 'delay', 'split', 0
           [.5 0], [], 'gain', 'split', 0
           [.5 .25], [], 'count', 'chain', 0
           [.5 0], [], 'delay', 'chain', 0
           [.5 0], [], 'gain', 'pair', 0
           [.5 0], [], 'delay', 'feedback', 0};
  for k = 1:size (cases, 1)
    name = build (cases{k,:}, octave);
    cleanup = onCleanup (@() close_system (name, 0));
    t = cases{k,5} + (0:16).'/8;
    check (name, t, expected_output (cases{k,1:4}, t), octave, mod (k, 3) == 0);
    clear cleanup;
  end
  check_late_starts (octave);
  check_open_copy (octave);
  check_solver (octave);
  check_iterations (octave);
  check_rejections (octave);
  if octave
    check_unsupported ();
    check_api ();
  end
  if octave, check_refused_file (); end
  disp ('Function-call subsystems passed');
end

function name = build (clock, data_clock, body, wiring, start, octave)
  name = 'ob_calls';
  lib = 'simulink/Ports & Subsystems/';
  new_system (name);
  add_block ('simulink/Sources/Clock', [name '/Time']);
  source = 'Time/1';
  if ~isempty (data_clock)
    add_block ('simulink/Discrete/Zero-Order Hold', [name '/Sample'], 'SampleTime', mat2str (data_clock));
    add_line (name, source, 'Sample/1');
    source = 'Sample/1';
  end
  add_block ([lib 'Function-Call Generator'], [name '/Caller'], 'SampleTime', mat2str (clock));
  add_body (name, 'A1', body, 1);
  calls = {'Caller/1'};
  if any (strcmp (wiring, {'split', 'chain'}))
    add_block ([lib 'Function-Call Split'], [name '/Split']);
    add_line (name, 'Caller/1', 'Split/1');
    calls = {'Split/1', 'Split/2'};
  elseif strcmp (wiring, 'pair')
    add_block ([lib 'Function-Call Generator'], [name '/Second'], 'SampleTime', '.25');
    calls = {'Caller/1', 'Second/1'};
  end
  for j = 1:numel (calls)
    unit = sprintf ('A%d', j);
    if j > 1, add_body (name, unit, body, j); end
    add_line (name, calls{j}, [unit '/Trigger']);
    if strcmp (wiring, 'chain') && j == 2
      add_line (name, 'A1/1', 'A2/1');
    elseif strcmp (wiring, 'feedback')
      add_block ('simulink/Math Operations/Sum', [name '/Sum'], 'Inputs', '++');
      add_block ('simulink/Discrete/Unit Delay', [name '/Last'], 'InitialCondition', '3', 'SampleTime', '.5');
      add_line (name, source, 'Sum/1');
      add_line (name, 'A1/1', 'Last/1');
      add_line (name, 'Last/1', 'Sum/2');
      add_line (name, 'Sum/1', 'A1/1');
    else
      add_line (name, source, [unit '/1']);
    end
    port = sprintf ('Y%d', j);
    add_block ('simulink/Sinks/Out1', [name '/' port]);
    add_line (name, [unit '/1'], [port '/1']);
  end
  set_param (name, 'StartTime', num2str (start), 'StopTime', num2str (start + 2), ...
             'Solver', 'ode4', 'FixedStep', '.125', 'SaveFormat', 'Array');
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
end

function add_body (name, unit, body, j)
  lib = 'simulink/Ports & Subsystems/';
  unit = [name '/' unit];
  add_block ([lib 'Function-Call Subsystem'], unit);
  delete_line (unit, 'In1/1', 'Out1/1');
  switch body
    case 'gain'
      add_block ('simulink/Math Operations/Gain', [unit '/F'], 'Gain', num2str (j + 1));
    case 'delay'
      add_block ('simulink/Discrete/Unit Delay', [unit '/F'], 'InitialCondition', num2str (7*j), 'SampleTime', '-1');
    case 'backward'
      add_block ('simulink/Discrete/Discrete-Time Integrator', [unit '/F'], 'SampleTime', '-1', ...
                 'IntegratorMethod', 'Integration: Backward Euler', 'InitialCondition', '7');
    case 'count'
      % The stateless Sum must hold between the calls as well.
      add_block ('simulink/Math Operations/Sum', [unit '/F'], 'Inputs', '++');
      add_block ('simulink/Discrete/Unit Delay', [unit '/Total'], 'InitialCondition', '1', 'SampleTime', '-1');
      add_line (unit, 'F/1', 'Total/1');
      add_line (unit, 'Total/1', 'F/2');
    case 'choice'
      add_block ([lib 'If'], [unit '/If'], 'IfExpression', 'u1 > 0.9');
      add_block ('simulink/Signal Routing/Merge', [unit '/F']);
      add_line (unit, 'In1/1', 'If/1');
      for k = 1:2
        branch = sprintf ('B%d', k);
        add_block ([lib 'If Action Subsystem'], [unit '/' branch]);
        delete_line ([unit '/' branch], 'In1/1', 'Out1/1');
        add_block ('simulink/Math Operations/Gain', [unit '/' branch '/K'], 'Gain', num2str (k + 1));
        add_line ([unit '/' branch], 'In1/1', 'K/1');
        add_line ([unit '/' branch], 'K/1', 'Out1/1');
        add_line (unit, 'In1/1', [branch '/1']);
        add_line (unit, sprintf ('If/%d', k), [branch '/Ifaction']);
        add_line (unit, [branch '/1'], sprintf ('F/%d', k));
      end
      add_line (unit, 'F/1', 'Out1/1');
      return;
  end
  add_line (unit, 'In1/1', 'F/1');
  add_line (unit, 'F/1', 'Out1/1');
end

function y = expected_output (clock, data_clock, body, wiring, t)
  if isempty (data_clock), data_clock = [.125 0]; end
  if clock(1) < 0, clock = data_clock; end
  clocks = [clock 0];
  clocks = clocks(1:2);
  count = 1;
  if any (strcmp (wiring, {'split', 'chain'})), count = 2; clocks = [clocks; clocks]; end
  if strcmp (wiring, 'pair'), count = 2; clocks = [clocks; .25 0]; end
  state = [7 14];
  if strcmp (body, 'count'), state = [1 1]; end
  first = [true true];
  value = zeros (1, count);
  last = 3;
  y = zeros (numel (t), count);
  for n = 1:numel (t)
    if strcmp (wiring, 'feedback') && mod (t(n), .5) == 0, held = last; end
    for j = 1:count
      % Base-rate calls count from the start time.
      phase = (t(n) - clocks(j,2)) / clocks(j,1);
      if phase ~= round (phase) || phase < 0, continue; end
      u = data_clock(1) * floor (t(n) / data_clock(1));
      if j == 2 && strcmp (wiring, 'chain'), u = value(1); end
      if strcmp (wiring, 'feedback'), u = u + held; end
      switch body
        case 'gain', value(j) = (j + 1) * u;
        case 'delay', value(j) = state(j); state(j) = u;
        case 'count', state(j) = state(j) + u; value(j) = state(j);
        case 'choice', value(j) = (3 - (u > .9)) * u;
        case 'backward'
          % No time has elapsed at the first call.
          if ~first(j), state(j) = state(j) + clocks(j,1) * u; end
          value(j) = state(j);
      end
      first(j) = false;
    end
    if strcmp (wiring, 'feedback') && mod (t(n), .5) == 0, last = value(1); end
    y(n,:) = value;
  end
end

function check (name, t, expected, octave, reload)
  out = sim (name);
  assert (isequal (size (out.yout), size (expected)));
  assert (max (abs (out.yout(:) - expected(:))) < 1e-12);
  if ~octave, return; end
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  saved = ob_load_model (file);
  runs = {@ob_run, ob_simulink('get_model', name); @ob_run, saved; @ob_accelerate, saved};
  for k = 1:3
    id = find (strcmp ({runs{k,2}.blocks.type}, 'Outport'));
    r = runs{k,1} (runs{k,2}, t.');
    actual = reshape ([r.values{:,id}], numel (t), []);
    assert (max (abs (actual(:) - expected(:))) < 1e-12);
  end
  if ~reload, return; end
  check_export (saved, t, expected);
  % A loaded diagram has the original blocks, ports and settings.
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup = onCleanup (@() close_system (copy, 0));
  assert (numel (find_system (copy)) == numel (find_system (name)));
  for parameter = {'Ports', 'CompiledSampleTime'}
    assert (isequal (get_param ([copy '/A1'], parameter{1}), get_param ([name '/A1'], parameter{1})));
  end
  assert (strcmp (get_param ([copy '/A1/Trigger'], 'TriggerType'), 'function-call'));
  out = sim (copy, 'SaveFormat', 'Array');
  assert (max (abs (out.yout(:) - expected(:))) < 1e-12);
  % A new period replaces the saved one.
  rate = get_param ([copy '/Caller'], 'CompiledSampleTime');
  if rate(1) == .5
    set_param ([copy '/Caller'], 'SampleTime', '.25');
    assert (isequal (get_param ([copy '/A1'], 'CompiledSampleTime'), [.25 0]));
  end
end

function check_export (model, t, expected)
  folder = tempname ();
  mkdir (folder);
  remove = onCleanup (@() remove_export (folder));
  source = fullfile (folder, 'calls.c');
  binary = fullfile (folder, 'calls.exe');
  ob_codegen (model, source, [t(1) t(end) .125], struct (), struct ('standalone', true));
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

function remove_export (folder)
  delete (fullfile (folder, 'calls*'));
  rmdir (folder);
end

function check_open_copy (octave)
  name = build ([.5 .25], [], 'delay', 'split', 0, octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ([name '/A1'], [name '/Copy']);
  % An unconnected copy must leave both running branches unchanged.
  expected = expected_output ([.5 .25], [], 'delay', 'split', (0:16).'/8);
  out = sim (name);
  assert (isequal (out.yout, expected));
  set_param (name, 'UnconnectedInputMsg', 'error');
  rejected = false;
  try
    sim (name);
  catch err
    rejected = true;
    if octave, assert (strcmp (err.identifier,'ob_simulink:InputNotConnected')); end
  end
  assert (rejected);
end

function check_late_starts (octave)
  % A nonzero Outport initial value does not appear before the first call.
  name = build ([.5 .25], [], 'delay', 'single', 0, octave);
  cleanup = onCleanup (@() close_system (name, 0));
  set_param ([name '/A1/Out1'], 'InitialOutput', '4');
  out = sim (name);
  t = (0:16).'/8;
  expected = expected_output ([.5 .25], [], 'delay', 'single', t);
  assert (isequal (out.yout, expected));
  clear cleanup;
  % In sim the calls count from time zero, not from the start of the run.
  cases = {[.5 0], [], 'delay', 'single', .25
           [.5 .25], [], 'count', 'split', .875};
  for k = 1:size (cases, 1)
    name = build (cases{k,:}, octave);
    cleanup = onCleanup (@() close_system (name, 0));
    t = cases{k,5} + (0:16).'/8;
    expected = expected_output (cases{k,1:4}, t);
    out = sim (name);
    assert (max (abs (out.yout(:) - expected(:))) < 1e-12);
    clear cleanup;
  end
end

function check_solver (octave)
  % A variable-step solver stops at every call. The integral of the held
  % count checks that the body does not run between them.
  name = build ([.5 .25], [], 'count', 'single', 0, octave);
  cleanup = onCleanup (@() close_system (name, 0));
  delete_line (name, 'A1/1', 'Y1/1');
  add_block ('simulink/Continuous/Integrator', [name '/Area']);
  add_line (name, 'A1/1', 'Area/1');
  add_line (name, 'Area/1', 'Y1/1');
  set_param (name, 'Solver', 'ode45', 'RelTol', '1e-8', 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', '0:.25:2');
  out = sim (name);
  % Counts 1.25, 2, 3.25 and 5 start at .25, .75, 1.25 and 1.75 s.
  area = [0; 0; .3125; .625; 1.125; 1.625; 2.4375; 3.25; 4.5];
  assert (max (abs (out.yout - area)) < 1e-9);
end

function check_iterations (octave)
  % Repeated calls at one time change nothing in a body without states.
  name = build ([.5 0], [], 'gain', 'split', 0, octave);
  cleanup = onCleanup (@() close_system (name, 0));
  once = sim (name);
  once = once.yout;
  set_param ([name '/Caller'], 'NumberOfIterations', '3');
  out = sim (name);
  assert (isequal (out.yout, once));
end

function check_rejections (octave)
  % Both products refuse these diagrams.
  kinds = {'branch', 'ob_simulink:FunctionCallConnection'
           'target', 'ob_simulink:FunctionCallConnection'
           'source', 'ob_simulink:FunctionCallConnection'
           'loop', 'ob_simulink:FunctionCallLoop'
           'self', 'ob_simulink:FunctionCallLoop'
           'group', 'ob_simulink:FunctionCallLoop'
           'clock', 'ob_simulink:ActionSampleTime'
           'integrator', 'ob_simulink:ActionSampleTime'
           'time', 'ob_simulink:ActionSampleTime'
           'merge', 'ob_simulink:ActionConnection'};
  for k = 1:size (kinds, 1)
    [name, identifier] = refused (kinds{k,1}, octave);
    close_system (name, 0);
    assert (~isempty (identifier));
    if octave, assert (strcmp (identifier, kinds{k,2})); end
  end
end

function [name, identifier] = refused (kind, octave)
  lib = 'simulink/Ports & Subsystems/';
  wiring = 'single';
  if any (strcmp (kind, {'group', 'merge'})), wiring = 'split'; end
  name = build ([.5 0], [], 'delay', wiring, 0, octave);
  identifier = '';
  try
    switch kind
      case 'branch'
        add_body (name, 'A2', 'gain', 2);
        add_line (name, 'Time/1', 'A2/1');
        add_line (name, 'Caller/1', 'A2/Trigger');
      case 'target'
        delete_line (name, 'Caller/1', 'A1/Trigger');
        delete_block ([name '/A1']);
        add_block ('simulink/Math Operations/Gain', [name '/K']);
        add_line (name, 'Caller/1', 'K/1');
      case 'source'
        delete_line (name, 'Caller/1', 'A1/Trigger');
        add_line (name, 'Time/1', 'A1/Trigger');
      case 'self'
        delete_line (name, 'Time/1', 'A1/1');
        add_line (name, 'A1/1', 'A1/1');
      case 'loop'
        delete_line (name, 'Time/1', 'A1/1');
        add_block ('simulink/Math Operations/Gain', [name '/K']);
        add_line (name, 'A1/1', 'K/1');
        add_line (name, 'K/1', 'A1/1');
      case 'group'
        delete_line (name, 'Time/1', 'A2/1');
        add_block ('simulink/Math Operations/Gain', [name '/K']);
        add_line (name, 'A1/1', 'K/1');
        add_line (name, 'K/1', 'A2/1');
      case 'clock'
        set_param ([name '/A1/F'], 'SampleTime', '.5');
      case {'integrator', 'time'}
        delete_line ([name '/A1'], 'In1/1', 'F/1');
        delete_line ([name '/A1'], 'F/1', 'Out1/1');
        delete_block ([name '/A1/F']);
        if strcmp (kind, 'time')
          add_block ('simulink/Sources/Clock', [name '/A1/F']);
        else
          add_block ('simulink/Continuous/Integrator', [name '/A1/F']);
          add_line ([name '/A1'], 'In1/1', 'F/1');
        end
        add_line ([name '/A1'], 'F/1', 'Out1/1');
      case 'merge'
        delete_line (name, 'A1/1', 'Y1/1');
        delete_line (name, 'A2/1', 'Y2/1');
        add_block ([lib(1:9) 'Signal Routing/Merge'], [name '/M']);
        add_line (name, 'A1/1', 'M/1');
        add_line (name, 'A2/1', 'M/2');
        add_line (name, 'M/1', 'Y1/1');
        delete_block ([name '/Y2']);
    end
    sim (name);
  catch err
    identifier = err.identifier;
  end
end

function check_unsupported ()
  % Simulink runs these diagrams. Refuse them instead of approximating.
  settings = {'order', 'split', {}
              'single', 'single', {'/Caller', 'NumberOfIterations', '2'}
              'single', 'single', {'/Caller', 'ShowEnablePort', 'on'}
              'single', 'single', {'/A1/Trigger', 'SampleTimeType', 'periodic'}
              'single', 'single', {'/A1', 'TreatAsAtomicUnit', 'on', 'SystemSampleTime', '.5'}
              'solver', 'single', {'/Caller', 'SampleTime', '-1'}
              'counter', 'single', {}};
  for k = 1:size (settings, 1)
    name = build ([.5 0], [], 'delay', settings{k,2}, 0, true);
    cleanup = onCleanup (@() close_system (name, 0));
    change = settings{k,3};
    switch settings{k,1}
      case 'order'
        delete_line (name, 'Time/1', 'A1/1');
        add_line (name, 'A2/1', 'A1/1');
      case 'solver', set_param (name, 'Solver', 'ode45');
      case 'counter'
        delete_line ([name '/A1'], 'F/1', 'Out1/1');
        add_block ('simulink/Discontinuities/Rate Limiter', [name '/A1/Limit']);
        add_line ([name '/A1'], 'F/1', 'Limit/1');
        add_line ([name '/A1'], 'Limit/1', 'Out1/1');
    end
    identifier = '';
    try
      if ~isempty (change), set_param ([name change{1}], change{2:end}); end
      sim (name);
    catch err
      identifier = err.identifier;
    end
    assert (strcmp (identifier, 'ob_simulink:UnsupportedFeature'));
    clear cleanup;
  end
end

function check_api ()
  name = build ([.5 .25], [], 'delay', 'split', 0, true);
  cleanup = onCleanup (@() close_system (name, 0));
  assert (isequal (get_param ([name '/Caller'], 'Ports'), [0 1 0 0 0 0 0 0 0 0]));
  assert (isequal (get_param ([name '/Split'], 'Ports'), [1 2 0 0 0 0 0 0 0 0]));
  assert (isequal (get_param ([name '/A1'], 'Ports'), [1 1 0 1 0 0 0 0 0 0]));
  for path = {'/Caller', '/Split', '/A1', '/A2/F'}
    assert (isequal (get_param ([name path{1}], 'CompiledSampleTime'), [.5 .25]));
  end
  assert (strcmp (get_param ([name '/Caller'], 'sample_time'), '[0.5 0.25]'));
  add_block ([name '/A1'], [name '/Copy']);
  assert (isequal (get_param ([name '/Copy'], 'Ports'), [1 1 0 1 0 0 0 0 0 0]));
  % The copy has no caller, so it never runs.
  identifier = '';
  set_param (name, 'UnconnectedInputMsg', 'error');
  try
    sim (name);
  catch err
    identifier = err.identifier;
  end
  assert (strcmp (identifier, 'ob_simulink:InputNotConnected'));
  set_param (name, 'UnconnectedInputMsg', 'none');
  sim (name);
end

function check_refused_file ()
  % A diagram that sim refuses can be saved and loaded again without a
  % change, but the file does not run with other results.
  name = 'ob_call_refused';
  new_system (name);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Clock', [name '/Time']);
  add_block ('simulink/Ports & Subsystems/Function-Call Generator', [name '/Caller'], 'SampleTime', '-1');
  add_block ('simulink/Ports & Subsystems/Function-Call Subsystem', [name '/Task']);
  add_block ('simulink/Sinks/Out1', [name '/Y']);
  add_line (name, 'Time/1', 'Task/1');
  add_line (name, 'Caller/1', 'Task/Trigger');
  add_line (name, 'Task/1', 'Y/1');
  set_param (name, 'Solver', 'ode45');
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  for action = {@() sim(name), @() ob_run(ob_load_model (file), 0:.5:1)}
    failed = false;
    try
      action{1} ();
    catch
      failed = true;
    end
    assert (failed);
  end
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup_copy = onCleanup (@() close_system (copy, 0));
  assert (numel (find_system (copy)) == numel (find_system (name)));
  set_param ([copy '/Caller'], 'SampleTime', '.5');
  save_system (copy, file);
  result = ob_run (ob_load_model (file), 0:.25:1);
  assert (isequal ([result.values{:,4}], [0 0 .5 .5 1]));
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
