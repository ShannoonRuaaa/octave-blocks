function test_ob_fir_clocks ()
  % An inherited Discrete FIR Filter runs at the clock of its data input,
  % including the offset, and publishes zero before its first hit. The
  % expected values come from the filter equation, not from either product.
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
  % Data clocks, the inherited clock and the placement of the filter.
  cases = {{'.5'}, [.5 0], 'root'
           {'[.5 .25]'}, [.5 .25], 'root'
           {'.5','.25'}, [.25 0], 'root'
           {'[.5 .25]','.75'}, [.25 0], 'root'
           {'[.5 .25]'}, [.5 .25], 'explicit'
           {'[.5 .25]'}, [.5 .25], 'virtual'
           {'[.5 .25]'}, [.5 .25], 'enabled'
           {'[.5 .25]'}, [.5 .25], 'nested'};
  t = (0:24).'/8;
  for k = 1:size (cases, 1)
    name = build (cases{k,1}, cases{k,3}, octave);
    cleanup = onCleanup (@() close_system (name, 0));
    x = zeros (size (t));
    for j = 1:numel (cases{k,1})
      x = x + held (t, t, str2num (cases{k,1}{j})); %#ok<ST2NM>
    end
    gate = [];
    if any (strcmp (cases{k,3}, {'enabled','nested'}))
      gate = held (sin (4*t), t, .25) > 0;
    end
    expected = filtered (x, repmat ([1 2 3], numel (t), 1), t, cases{k,2}, gate);
    check (name, expected, octave);
    clear cleanup;
  end
  % The data input owns the clock. Slower weights are read at each hit,
  % and the next inherited block follows the data clock, not the weights.
  name = build ({'[.5 .25]'}, 'root', octave);
  cleanup = onCleanup (@() close_system (name, 0));
  set_param ([name '/F'], 'CoefSource', 'Input port');
  add_block ('simulink/Discrete/Zero-Order Hold', [name '/Slow'], 'SampleTime', '1');
  add_block ('simulink/Math Operations/Gain', [name '/B'], 'Gain', '[1 2 3]', ...
             'Multiplication', 'Element-wise(K.*u)');
  add_line (name, 'Time/1', 'Slow/1');
  add_line (name, 'Slow/1', 'B/1');
  add_line (name, 'B/1', 'F/2');
  x = held (t, t, [.5 .25]);
  weights = held (t, t, 1) * [1 2 3];
  check (name, filtered (x, weights, t, [.5 .25], []), octave);
  delete_line (name, 'F/1', 'Y/1');
  add_block ('simulink/Discrete/Unit Delay', [name '/Next'], 'InitialCondition', '4', 'SampleTime', '-1');
  add_line (name, 'F/1', 'Next/1');
  add_line (name, 'Next/1', 'Y/1');
  y = filtered (x, weights, t, [.5 .25], []);
  expected = [0; 0; 4*ones(4,1); y(3:end-4)];
  check (name, expected, octave);
  % Both products reject weights with a shorter period than the data, or
  % the same period and a smaller offset.
  ahead = {'.25', '.5'};
  for k = 1:2
    set_param ([name '/Slow'], 'SampleTime', ahead{k});
    identifier = '';
    try
      sim (name);
    catch err
      identifier = err.identifier;
    end
    assert (~isempty (identifier));
    if octave, assert (strcmp (identifier, 'ob_simulink:InconsistentSampleTimes')); end
  end
  clear cleanup;
  % A single tap has no history but still samples at the data clock.
  name = build ({'[.5 .25]'}, 'root', octave);
  cleanup = onCleanup (@() close_system (name, 0));
  set_param ([name '/F'], 'Coefficients', '2', 'InitialStates', '0');
  check (name, 2*held (t, t, [.5 .25]), octave);
  clear cleanup;  % compatibility can change only once every system is closed
  disp ('Inherited FIR clocks passed');
end

function name = build (rates, place, octave)
  name = 'ob_fir_clocks';
  new_system (name);
  add = @(lib,id,varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name, a, b);
  add ('Sources/Clock', 'Time');
  for j = 1:numel (rates)
    add ('Discrete/Zero-Order Hold', sprintf ('Z%d', j), 'SampleTime', rates{j});
    wire ('Time/1', sprintf ('Z%d/1', j));
  end
  source = 'Z1/1';
  if numel (rates) > 1
    add ('Math Operations/Add', 'Mix');
    wire ('Z1/1', 'Mix/1');
    wire ('Z2/1', 'Mix/2');
    source = 'Mix/1';
  end
  parent = name;
  period = '-1';
  if strcmp (place, 'explicit'), period = '[.5 .25]'; end
  gated = any (strcmp (place, {'enabled','nested'}));
  if gated || strcmp (place, 'virtual')
    kind = 'Subsystem';
    if gated, kind = 'Enabled Subsystem'; end
    add (['Ports & Subsystems/' kind], 'Body');
    parent = [name '/Body'];
    delete_line (parent, 'In1/1', 'Out1/1');
    wire (source, 'Body/1');
    if gated
      add ('Sources/Sine Wave', 'Wave', 'Frequency', '4');
      add ('Discrete/Zero-Order Hold', 'Gate', 'SampleTime', '.25');
      wire ('Wave/1', 'Gate/1');
      wire ('Gate/1', 'Body/Enable');
    end
    if strcmp (place, 'nested')
      add ('Ports & Subsystems/Enabled Subsystem', 'Body/Inner');
      add ('Sources/Constant', 'Body/On', 'Value', '1');
      add_line (parent, 'On/1', 'Inner/Enable');
      add_line (parent, 'In1/1', 'Inner/1');
      add_line (parent, 'Inner/1', 'Out1/1');
      parent = [parent '/Inner'];
      delete_line (parent, 'In1/1', 'Out1/1');
    end
  end
  add_block ('simulink/Discrete/Discrete FIR Filter', [parent '/F'], 'Coefficients', '[1 2 3]', ...
             'InitialStates', '[5 7]', 'SampleTime', period);
  add ('Sinks/Out1', 'Y');
  if strcmp (parent, name)
    wire (source, 'F/1');
    wire ('F/1', 'Y/1');
  else
    add_line (parent, 'In1/1', 'F/1');
    add_line (parent, 'F/1', 'Out1/1');
    wire ('Body/1', 'Y/1');
  end
  set_param (name, 'StopTime', '3', 'Solver', 'ode4', 'FixedStep', '.125', 'SaveFormat', 'Array');
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
end

function hit = hits (t, rate)
  if isscalar (rate), rate = [rate 0]; end
  phase = (t - rate(2)) / rate(1);
  hit = phase >= 0 & phase == round (phase);
end

function y = held (u, t, rate)
  % Sample U at the hits of RATE and hold, zero before the first hit.
  hit = hits (t, rate);
  y = zeros (size (u));
  value = 0;
  for k = 1:numel (t)
    if hit(k), value = u(k); end
    y(k) = value;
  end
end

function y = filtered (u, b, t, rate, gate)
  % y = b1*u[n] + b2*u[n-1] + b3*u[n-2] from past inputs 5 and 7. A gated
  % filter only advances at the hits where its subsystem is enabled.
  hit = hits (t, rate);
  if ~isempty (gate), hit = hit & gate; end
  past = [5 7];
  value = 0;
  y = zeros (size (t));
  for k = 1:numel (t)
    if hit(k)
      value = b(k,:) * [u(k) past].';
      past = [u(k) past(1)];
    end
    y(k) = value;
  end
end

function check (name, expected, octave)
  out = sim (name);
  assert (max (abs (out.yout - expected)) < 1e-12);
  if ~octave, return; end
  % Compiled output, also when requested between the hits, and a saved
  % model must keep the resolved period and offset.
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  models = {ob_simulink('get_model', name), ob_load_model(file)};
  idx = [1 2 3 6 7 12 20 25];
  for k = 1:2
    id = find (strcmp ({models{k}.blocks.type}, 'Outport'));
    for run = {@ob_run, @ob_accelerate}
      r = run{1} (models{k}, (idx-1)/8);
      assert (max (abs ([r.values{:,id}]' - expected(idx))) < 1e-12);
    end
  end
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
