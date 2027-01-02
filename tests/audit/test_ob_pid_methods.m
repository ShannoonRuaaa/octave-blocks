function test_ob_pid_methods ()
  % Integration and filter methods, unfiltered derivative, external reset and
  % tracking of the PID Controller blocks. The expected values come from the
  % recursion in expected_output, in both products.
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
  check_methods (octave);
  check_features (octave);
  check_two_inputs (octave);
  check_continuous (octave);
  check_vectors (octave);
  check_clocks (octave);
  check_rejections (octave);
  check_loop (octave);
  check_ports (octave);
  if octave, check_bodies (); check_reload (); check_generated_code (); check_builder (); end
  disp ('PID methods passed');
end

function check_methods (octave)
  % The methods with each controller type and anti-windup mode, in both forms.
  methods = {'Forward Euler', 'Backward Euler', 'Trapezoidal'};
  forms = {'Parallel', 'Ideal'};
  cases = {};
  for windup = {'off', 'none', 'back-calculation', 'clamping'}
    for a = 1:3
      for type = {'PID', 'PI', 'I'}
        s = settings (windup{1});
        s.Form = forms{1+mod(numel (cases),2)}; s.Controller = type{1};
        s.IntegratorMethod = methods{a};
        s.FilterMethod = methods{1+mod(a+numel (cases),3)};
        cases{end+1} = s;
      end
    end
  end
  for form = forms
    for a = 1:3
      s = settings ('none'); s.Form = form{1}; s.Controller = 'PD'; s.FilterMethod = methods{a};
      cases{end+1} = s;
    end
    s.Controller = 'P'; cases{end+1} = s;
    % A zero gain keeps its state and its anti-windup signal.
    s = settings ('back-calculation'); s.Form = form{1}; s.I = 0; s.IntegratorMethod = methods{2};
    cases{end+1} = s;
  end
  check_run (cases, 2, octave);
end

function check_features (octave)
  % Reset, tracking and the unfiltered derivative in discrete time.
  methods = {'Forward Euler', 'Backward Euler', 'Trapezoidal'};
  resets = {'rising', 'falling', 'either', 'level'};
  windups = {'off', 'none', 'back-calculation', 'clamping'};
  types = {'PID', 'PI', 'PD', 'I'};
  forms = {'Parallel', 'Ideal'};
  cases = {};
  for r = 1:4
    for k = 1:4
      for a = 1+mod (r+k+[0 1],3)
        s = settings (windups{k});
        s.ExternalReset = resets{r};
        s.Controller = types{1+mod(r+k,4)};
        if strcmp (s.Controller, 'PD') && k > 2, s.Controller = 'PID'; end
        s.Form = forms{1+mod(a+k,2)};
        s.IntegratorMethod = methods{a};
        s.FilterMethod = methods{1+mod(a+k,3)};
        if k == r, s.UseFilter = 'off'; end
        if mod (a+k, 2) && any (s.Controller == 'I'), s.TrackingMode = 'on'; end
        cases{end+1} = s;
      end
    end
  end
  for a = 1:3
    for k = 1:4
      s = settings (windups{k});
      s.IntegratorMethod = methods{a}; s.Form = forms{1+mod(a+k,2)};
      if mod (k, 2), s.UseFilter = 'off'; else, s.TrackingMode = 'on'; end
      cases{end+1} = s;
    end
  end
  check_run (cases, 2, octave);
end

function check_two_inputs (octave)
  cases = {};
  for windup = {'off', 'back-calculation', 'clamping'}
    for method = {'Backward Euler', 'Trapezoidal'}
      s = settings (windup{1});
      s.IntegratorMethod = method{1}; s.FilterMethod = method{1};
      s.ExternalReset = 'rising'; s.TrackingMode = 'on';
      if strcmp (method{1}, 'Trapezoidal'), s.Form = 'Ideal'; end
      cases{end+1} = s;
    end
  end
  s.UseFilter = 'off'; s.ExternalReset = 'none';
  cases{end+1} = s;
  check_run (cases, 4, octave);
  s = settings ('clamping'); s.ExternalReset = 'either'; s.TrackingMode = 'on';
  check_run ({s}, 3, octave);
end

function check_continuous (octave)
  % Reset and tracking. The methods and UseFilter have no effect here.
  cases = {};
  for reset = {'rising', 'either', 'level'}
    for windup = {'off', 'back-calculation', 'clamping'}
      for form = {'Parallel', 'Ideal'}
        s = settings (windup{1});
        s.ExternalReset = reset{1}; s.Form = form{1};
        if strcmp (form{1}, 'Ideal'), s.TrackingMode = 'on'; end
        cases{end+1} = s;
      end
    end
  end
  s = settings ('clamping'); s.Controller = 'I'; s.ExternalReset = 'falling'; cases{end+1} = s;
  s.Form = 'Ideal'; cases{end+1} = s;
  s = settings ('off'); s.Controller = 'PD'; s.ExternalReset = 'either'; cases{end+1} = s;
  s = settings ('off'); s.UseFilter = 'off'; s.IntegratorMethod = 'Trapezoidal'; s.FilterMethod = 'Backward Euler';
  cases{end+1} = s;
  s = settings ('back-calculation'); s.TrackingMode = 'on'; cases{end+1} = s;
  check_run (cases, 1, octave);
end

function s = settings (windup)
  s = struct ('P', 2, 'I', 3, 'D', .5, 'N', 2, 'Form', 'Parallel', 'Controller', 'PID', ...
              'IntegratorMethod', 'Forward Euler', 'FilterMethod', 'Forward Euler', 'UseFilter', 'on', ...
              'InitialConditionForIntegrator', 2, 'InitialConditionForFilter', .3, ...
              'DifferentiatorICPrevScaledInput', .7, 'ExternalReset', 'none', 'TrackingMode', 'off', 'Kt', 1.5, ...
              'LimitOutput', 'on', 'UpperSaturationLimit', 3.5, 'LowerSaturationLimit', -1, ...
              'AntiWindupMode', windup, 'Kb', 2);
  if strcmp (windup, 'off'), s.LimitOutput = 'off'; s.AntiWindupMode = 'none'; end
end

function check_run (cases, kind, octave)
  % Octave Blocks checks the whole model for each new line, so several small
  % models are faster than a large one.
  while ~isempty (cases)
    part = cases(1:min (end, 5));
    cases(1:numel (part)) = [];
    name = pid_model (part, kind, octave);
    cleanup = onCleanup (@() close_system (name, 0));
    out = sim (name);
    check_outputs (out.yout, part, kind, 1e-11);
    clear cleanup;
  end
end

function check_outputs (actual, cases, kind, limit)
  for k = 1:numel (cases)
    expected = expected_output (cases{k}, kind);
    assert (max (abs (actual(:,k) - expected)) < limit, sprintf ('case %d of kind %d', k, kind));
  end
end

function name = pid_model (cases, kind, octave)
  % KIND is 1 for a continuous controller and 2 for a discrete one, plus 2
  % for the block with two inputs. The blocks share their input signals.
  name = new_model (octave);
  add_signals (name, {'U', 'Y', 'R', 'W'});
  for k = 1:numel (cases)
    add_controller (name, k, cases{k}, kind);
    connect (name, k, cases{k}, kind);
  end
end

function v = inputs ()
  % The reset signal passes through zero in both directions.
  v.U = [1 -1 .5 2 1 -1 .5 2 -1 -1 -1 -1 2 -1 1 .5 2 1 1 -1];
  v.Y = [.25 .5 -.75 .25 .5 -.75 .25 .5 -.75 .25 .5 -.75 .25 .5 -.75 .25 .5 -.75 .25 .5];
  v.R = [0 0 1 1 0 0 -1 -1 0 2 -1 1 1 3 0 -2 2 0 0 1];
  v.W = [.5 1 1 -2 3 0 .5 .5 2 -1 -1 0 4 1 1 -.5 2 0 1 1];
end

function u = expected_output (s, kind, scale)
  h = .25;
  v = inputs ();
  if nargin > 2, v.U = scale * v.U; end
  continuous = mod (kind, 2) == 1;
  if kind > 2, ep = .5*v.U - v.Y; ei = v.U - v.Y; ed = .2*v.U - v.Y; else, ep = v.U; ei = v.U; ed = v.U; end
  used = [any(s.Controller == 'P') any(s.Controller == 'I') any(s.Controller == 'D')];
  gains = [s.P s.I s.D] .* used;
  scale = 1;
  if strcmp (s.Form, 'Ideal') && used(1), scale = s.P; gains(2:3) = scale * gains(2:3); end
  limits = [-Inf Inf];
  if strcmp (s.LimitOutput, 'on'), limits = [s.LowerSaturationLimit s.UpperSaturationLimit]; end
  back = scale * s.Kb * strcmp (s.AntiWindupMode, 'back-calculation');
  track = scale * s.Kt * strcmp (s.TrackingMode, 'on');
  % The part of a step that an input counts in the output at its start.
  shares = struct ('F', 0, 'B', h, 'T', h/2);
  ahead = [shares.(s.IntegratorMethod(1)) shares.(s.FilterMethod(1))];
  filtered = strcmp (s.UseFilter, 'on') || continuous;
  if continuous, ahead = [0 0]; end
  slope = s.N / (1 + s.N*ahead(2));
  x0 = scale * used(2) * s.InitialConditionForIntegrator;
  d0 = scale * used(3) * s.InitialConditionForFilter;
  if ahead(2) > 0, d0 = d0 * h*slope; end
  if ~filtered, d0 = scale * used(3) * s.DifferentiatorICPrevScaledInput; end
  % An integrator that is not sampled at each step and a delay have another
  % rule for zero than a discrete integrator.
  hits = [reset_hits(v.R, s.ExternalReset, continuous)
          reset_hits(v.R, s.ExternalReset, continuous || ahead(2) > 0 || ~filtered)];
  x = x0; d = d0; held = 0;
  u = zeros (numel (ep), 1);
  for k = 1:numel (ep)
    before = x;
    if hits(1,k), x = x0; end
    if hits(2,k), d = d0; end
    if filtered
      derivative = slope * (gains(3)*ed(k) - d);
      d = d + h*derivative;
    else
      derivative = gains(3)*ed(k)/h - d;
      d = gains(3)*ed(k)/h;
    end
    % An output that depends on the integrator input cannot be fed back to
    % it, so the state before this hit and its reset is used.
    if ahead(1) == 0, before = x; end
    raw = gains(1)*ep(k) + before + derivative;
    limited = min (max (raw, limits(1)), limits(2));
    into = gains(2)*ei(k) + track*(v.W(k) - limited);
    push = (raw - limited) * into;
    if strcmp (s.Form, 'Ideal') && ~used(1), push = -push; end
    into = into + back*(limited - raw);
    if strcmp (s.AntiWindupMode, 'clamping')
      % A continuous controller uses the condition of the step before.
      now = push;
      if continuous, now = held; end
      if now > 0, into = 0; end
      held = push;
    end
    into = used(2) * into;
    u(k) = min (max (gains(1)*ep(k) + x + ahead(1)*into + derivative, limits(1)), limits(2));
    x = x + h*into;
  end
end

function hit = reset_hits (r, mode, edges)
  previous = [r(1) r(1:end-1)];
  if strcmp (mode, 'level'), hit = r ~= 0 | previous ~= 0; return; end
  up = r > 0 & previous <= 0;
  down = r <= 0 & previous > 0;
  if edges
    up = (previous < 0 & r >= 0) | (previous == 0 & r > 0);
    down = (previous > 0 & r <= 0) | (previous == 0 & r < 0);
    for k = 2:numel (r)
      up(k) = up(k) && ~up(k-1);
      down(k) = down(k) && ~down(k-1);
    end
  end
  hit = (up & any (strcmp (mode, {'rising', 'either'}))) | (down & any (strcmp (mode, {'falling', 'either'})));
end

function check_vectors (octave)
  % A vector input with scalar settings runs one controller per element. A
  % vector of initial conditions does too, but for the discrete filters
  % other than forward Euler the input must then be a vector as well.
  for kind = [1 2]
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_signals (name, {'U', 'R', 'W'});
    gains = [1 2 -.5];
    add_block ('simulink/Math Operations/Gain', [name '/Wide'], 'Gain', mat2str (gains));
    add_line (name, 'U/1', 'Wide/1');
    s = settings ('clamping');
    s.ExternalReset = 'either'; s.TrackingMode = 'on';
    s.IntegratorMethod = 'Trapezoidal'; s.FilterMethod = 'Backward Euler';
    cases = {s};
    s.InitialConditionForIntegrator = [1 2 3]; s.InitialConditionForFilter = [.1 .2 .3];
    s.AntiWindupMode = 'back-calculation';
    cases{end+1} = s;
    s.FilterMethod = 'Forward Euler'; s.AntiWindupMode = 'clamping';
    cases{end+1} = s;
    s.UseFilter = 'off'; s.DifferentiatorICPrevScaledInput = [.5 -.5 0];
    cases{end+1} = s;
    wide = [1 1 0 0];
    for k = 1:numel (cases)
      add_controller (name, k, cases{k}, kind, true);
      data = 'U/1'; if wide(k), data = 'Wide/1'; end
      add_line (name, data, sprintf ('B%d/1', k));
      add_line (name, 'R/1', sprintf ('B%d/2', k));
      add_line (name, 'W/1', sprintf ('B%d/3', k));
    end
    out = sim (name);
    for k = 1:numel (cases)
      for element = 1:3
        s = cases{k};
        for field = {'InitialConditionForIntegrator', 'InitialConditionForFilter', 'DifferentiatorICPrevScaledInput'}
          value = s.(field{1}) .* ones (1, 3);
          s.(field{1}) = value(element);
        end
        scale = 1; if wide(k), scale = gains(element); end
        expected = expected_output (s, kind, scale);
        assert (max (abs (out.yout(:,3*k-3+element) - expected)) < 1e-11);
      end
    end
    if octave && kind == 2, check_copy (name, out.yout); end
    clear cleanup;
  end
end

function add_controller (name, k, s, kind, vector)
  library = 'simulink/Continuous/PID Controller';
  if kind > 2, library = [library ' (2DOF)']; end
  block = sprintf ('%s/B%d', name, k);
  add_block (library, block);
  if kind > 2, set_param (block, 'b', '.5', 'c', '.2'); end
  if mod (kind, 2) == 0, set_param (block, 'TimeDomain', 'Discrete-time', 'SampleTime', '.25'); end
  text = {};
  for field = fieldnames(s).'
    value = s.(field{1});
    if ~ischar (value), value = mat2str (value, 17); end
    text = [text field {value}];
  end
  set_param (block, text{:});
  add_block ('simulink/Sinks/Out1', sprintf ('%s/Y%d', name, k));
  source = sprintf ('B%d', k);
  if nargin > 4 && vector
    % Several outputs in one array must be vectors, not columns.
    add_block ('simulink/Math Operations/Reshape', sprintf ('%s/V%d', name, k));
    add_line (name, [source '/1'], sprintf ('V%d/1', k));
    source = sprintf ('V%d', k);
  end
  add_line (name, [source '/1'], sprintf ('Y%d/1', k));
end

function check_clocks (octave)
  % Inherited sample times, and a controller slower than its inputs.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_signals (name, {'U', 'R', 'W'});
  methods = {'Forward Euler', 'Backward Euler', 'Trapezoidal', 'Trapezoidal'};
  cases = {};
  for k = 1:4
    s = settings ('clamping');
    s.ExternalReset = 'rising'; s.TrackingMode = 'on';
    s.IntegratorMethod = methods{k}; s.FilterMethod = methods{k};
    if k == 4, s.UseFilter = 'off'; end
    cases{k} = s;
    add_controller (name, k, s, 2);
    set_param (sprintf ('%s/B%d', name, k), 'SampleTime', '-1');
    connect (name, k, s, 2);
  end
  set_param (name, 'FixedStep', '.125');
  out = sim (name);
  check_outputs (out.yout(1:2:end,:), cases, 2, 1e-11);
  assert (isequal (out.yout(2:2:end,:), out.yout(1:2:end-1,:)));
  assert (isequal (get_param ([name '/B2'], 'CompiledSampleTime'), [.25 0]) || ~octave);
  if octave, check_copy (name, out.yout); end
  % Both products refuse filters that are slower than their reset signal.
  set_param ([name '/U'], 'tsamp', '.5');
  failed = false;
  try, sim (name); catch, failed = true; end
  assert (failed);
end

function check_rejections (octave)
  % Settings that both products refuse. Simulink also takes a vector Kt.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  add_block ('simulink/Sources/Repeating Sequence Stair', [name '/U'], 'OutValues', '[1 -1]', 'tsamp', '.25');
  add_block ('simulink/Math Operations/Gain', [name '/Wide'], 'Gain', '[1;2;3]');
  add_line (name, 'U/1', 'Wide/1');
  add_block ('simulink/Sinks/Out1', [name '/Out']);
  limits = {'LimitOutput', 'on', 'UpperSaturationLimit', '3.5', 'LowerSaturationLimit', '-1'};
  discrete = {'TimeDomain', 'Discrete-time', 'SampleTime', '.25', 'D', '1'};
  backward = {'FilterMethod', 'Backward Euler'};
  edits = {{'IntegratorMethod', 'Integration: Trapezoidal'}
           {'FilterMethod', 'other'}
           {'UseFilter', 'maybe'}
           {'TrackingMode', 'maybe'}
           {'ExternalReset', 'level hold'}
           {'Kt', 'NaN'}
           {'Kb', 'Inf'}
           {'TrackingMode', 'on', 'Kt', '1i'}
           [limits {'DifferentiatorICPrevScaledInput', '9', 'UseFilter', 'off'}]
           [limits backward {'InitialConditionForFilter', '-2'}]
           [backward {'InitialConditionForFilter', '[1 2 3]'}]
           [backward {'SampleTime', '[.25 .125]'}]
           [backward {'SampleTime', '0'}]
           [backward {'ExternalReset', 'rising'}]};
  for k = 1:numel (edits)
    failed = false;
    add_block ('simulink/Continuous/PID Controller', [name '/Block'], discrete{:});
    try
      set_param ([name '/Block'], edits{k}{:});
      add_line (name, 'U/1', 'Block/1'); add_line (name, 'Block/1', 'Out/1');
      if k == numel (edits), add_line (name, 'Wide/1', 'Block/2'); end
      sim (name);
    catch
      failed = true;
    end
    assert (failed, edits{k}{1});
    for line = {'U/1', 'Block/1'; 'Wide/1', 'Block/2'; 'Block/1', 'Out/1'}.'
      try, delete_line (name, line{:}); catch, end
    end
    delete_block ([name '/Block']);
  end
  % A limit on the wrong state is not checked: only the one in use is.
  add_block ('simulink/Continuous/PID Controller', [name '/Block'], discrete{:});
  set_param ([name '/Block'], limits{:}, 'UseFilter', 'off', 'InitialConditionForFilter', '9');
  add_line (name, 'U/1', 'Block/1'); add_line (name, 'Block/1', 'Out/1');
  sim (name);
end

function check_copy (name, expected)
  % Saving keeps the results, the blocks and the wires, and the copy can
  % still be edited.
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  save_system (name, file);
  load_system (file);
  [~, copy] = fileparts (file);
  cleanup = onCleanup (@() close_system (copy, 0));
  assert (isequal (sort (strrep (find_system (copy), copy, '')), sort (strrep (find_system (name), name, ''))));
  first = ob_simulink ('get_model', name); second = ob_simulink ('get_model', copy);
  assert (isequal (sortrows (first.edges), sortrows (second.edges)));
  out = sim (copy);
  assert (isequal (out.yout, expected));
  set_param ([copy '/B1'], 'P', '5');
  assert (~isequal (sim (copy).yout, expected));
  set_param ([copy '/B1'], 'P', '2');
  assert (isequal (sim (copy).yout, expected));
end

function check_bodies ()
  % Octave Blocks refuses these settings in a function-call subsystem, and a
  % continuous reset in an enabled one.
  kinds = {'Function-Call Subsystem', {'TimeDomain', 'Discrete-time', 'SampleTime', '-1', 'IntegratorMethod', 'Trapezoidal'}, ...
           'ob_simulink:UnsupportedFeature'
           'Enabled Subsystem', {'ExternalReset', 'rising'}, 'octave_blocks:unsupported_block'};
  for k = 1:2
    name = new_model (true);
    cleanup = onCleanup (@() close_system (name, 0));
    body = [name '/Body'];
    add_block (['simulink/Ports & Subsystems/' kinds{k,1}], body);
    if k == 1
      add_block ('simulink/Ports & Subsystems/Function-Call Generator', [name '/Control'], 'SampleTime', '.25');
      add_line (name, 'Control/1', 'Body/Trigger');
    else
      add_block ('simulink/Sources/Constant', [name '/Control']);
      add_line (name, 'Control/1', 'Body/Enable');
    end
    add_block ('simulink/Continuous/PID Controller', [body '/PID'], kinds{k,2}{:});
    delete_line (body, 'In1/1', 'Out1/1');
    add_line (body, 'In1/1', 'PID/1'); add_line (body, 'PID/1', 'Out1/1');
    if k == 2, add_line (body, 'In1/1', 'PID/2'); end
    add_block ('simulink/Sources/Constant', [name '/U']);
    add_line (name, 'U/1', 'Body/1');
    identifier = '';
    try, sim (name); catch err, identifier = err.identifier; end
    assert (strcmp (identifier, kinds{k,3}), identifier);
    clear cleanup;
  end
end

function check_reload ()
  % A saved model keeps its controllers, and their ports and wires.
  for kind = [1 4]
    name = pid_model (feature_cases (), kind, true);
    cleanup = onCleanup (@() close_system (name, 0));
    out = sim (name);
    check_copy (name, out.yout);
    clear cleanup;
  end
end

function cases = feature_cases ()
  cases = {};
  methods = {'Backward Euler', 'Trapezoidal', 'Forward Euler', 'Trapezoidal'};
  resets = {'rising', 'falling', 'either', 'level'};
  windups = {'clamping', 'back-calculation', 'clamping', 'off'};
  for k = 1:4
    s = settings (windups{k});
    s.IntegratorMethod = methods{k}; s.FilterMethod = methods{5-k};
    s.ExternalReset = resets{k}; s.TrackingMode = 'on';
    if k == 3, s.Form = 'Ideal'; s.UseFilter = 'off'; end
    cases{k} = s;
  end
end

function check_generated_code ()
  % Interpreter, compiled model and exported C agree.
  for kind = [1 2]
    cases = feature_cases ();
    name = pid_model (cases, kind, true);
    cleanup = onCleanup (@() close_system (name, 0));
    expected = sim (name).yout;
    set_param (name, 'SimulationMode', 'accelerator');
    actual = sim (name).yout;
    assert (max (abs (actual(:) - expected(:))) < 1e-12);
    [model, config, options] = ob_simulink ('get_model', name);
    values = run_c (model, config, options);
    for k = 1:numel (cases)
      difference = max (abs (values - repmat (expected(:,k), 1, size (values, 2))), [], 1);
      assert (any (difference < 1e-9));
    end
    clear cleanup;
  end
end

function values = run_c (model, config, options)
  folder = tempname ();
  mkdir (folder);
  remove = onCleanup (@() remove_folder (folder));
  source = fullfile (folder, 'pid.c');
  binary = fullfile (folder, 'pid.exe');
  ob_codegen (model, source, config, options, struct ('standalone', true));
  [status, text] = system (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE "%s" -lm -o "%s"', source, binary));
  assert (status == 0, text);
  [status, text] = system (['"' binary '"']);
  assert (status == 0);
  lines = strsplit (strtrim (text), sprintf ('\n'));
  lines = lines(~cellfun (@isempty, regexp (lines, '^[-+0-9.]')));
  values = str2num (strjoin (lines, ';'));
end

function check_ports (octave)
  % The tracking wire stays with its signal when the reset port goes away.
  name = new_model (octave);
  cleanup = onCleanup (@() close_system (name, 0));
  s = settings ('clamping');
  s.ExternalReset = 'rising'; s.TrackingMode = 'on'; s.IntegratorMethod = 'Trapezoidal';
  add_signals (name, {'U', 'R', 'W'});
  add_controller (name, 1, s, 2);
  connect (name, 1, s, 2);
  other = s; other.ExternalReset = 'none';
  set_param ([name '/B1'], 'ExternalReset', 'none');
  out = sim (name);
  check_outputs (out.yout, {other}, 2, 1e-11);
  % Simulink keeps the loose end of the old wire.
  if ~octave, delete_line (find_system (name, 'FindAll', 'on', 'Type', 'line', 'Connected', 'off')); end
  set_param ([name '/B1'], 'ExternalReset', 'rising');
  add_line (name, 'R/1', 'B1/2');
  out = sim (name);
  check_outputs (out.yout, {s}, 2, 1e-11);
end

function check_loop (octave)
  % Around a gain of one an integrator closes an algebraic loop unless its
  % method is forward Euler. Simulink solves it and Octave Blocks refuses it.
  methods = {'Forward Euler', 'Backward Euler', 'Trapezoidal'};
  first = [1 2/3 .8]; ratio = [.5 2/3 .6];
  for k = 1:3
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Constant', [name '/Target']);
    add_block ('simulink/Math Operations/Sum', [name '/Error'], 'Inputs', '+-');
    add_block ('simulink/Continuous/PID Controller', [name '/B1'], 'Controller', 'I', 'I', '2', ...
               'TimeDomain', 'Discrete-time', 'SampleTime', '.25', 'IntegratorMethod', methods{k});
    add_block ('simulink/Sinks/Out1', [name '/Y']);
    add_line (name, 'Target/1', 'Error/1'); add_line (name, 'B1/1', 'Error/2');
    add_line (name, 'Error/1', 'B1/1'); add_line (name, 'B1/1', 'Y/1');
    if octave && k > 1
      identifier = '';
      try, sim (name); catch err, identifier = err.identifier; end
      assert (strcmp (identifier, 'ob_execution_order:AlgebraicLoop'));
    else
      out = sim (name);
      assert (max (abs (out.yout - (1 - first(k) * ratio(k).^(0:19).'))) < 1e-8);
    end
    clear cleanup;
  end
end

function check_builder ()
  % The options of ob_pid_controller itself.
  base = struct ('domain', 'discrete', 'Ts', .25);
  plain = ob_pid_controller (2, 3, 1, 2, base);
  same = base;
  same.integrator_method = 'forward euler'; same.filter_method = 'forward euler'; same.use_filter = true;
  same.external_reset = 'none'; same.tracking = false;
  assert (isequal (plain, ob_pid_controller (2, 3, 1, 2, same)));
  all = base;
  all.external_reset = 'rising'; all.tracking = true; all.Kt = 2; all.integrator_method = 'trapezoidal';
  ports = ob_pid_controller (2, 3, 1, 2, all).blocks;
  assert (isequal (sort ([ports(strcmp ({ports.type}, 'Inport')).value]), 1:3));
  bad = {'integrator_method', 'euler'; 'filter_method', 3; 'use_filter', 'on'; 'external_reset', 'up'; 'tracking', 2; 'Kt', NaN};
  for k = 1:size (bad, 1)
    options = all;
    options.(bad{k,1}) = bad{k,2};
    message = '';
    try, ob_pid_controller (1, 1, 1, 2, options); catch err, message = err.message; end
    assert (strncmp (message, 'ob_pid_controller:', 18), bad{k,1});
  end
  % The period takes part in the gains, so it cannot stay open here.
  all.Ts = -1;
  message = '';
  try, ob_pid_controller (1, 1, 1, 2, all); catch err, message = err.message; end
  assert (strncmp (message, 'ob_pid_controller:', 18));
end

function connect (name, k, s, kind)
  used = {'U'};
  if kind > 2, used = [used {'Y'}]; end
  if ~strcmp (s.ExternalReset, 'none') && ~strcmp (s.Controller, 'P'), used = [used {'R'}]; end
  if strcmp (s.TrackingMode, 'on') && any (s.Controller == 'I'), used = [used {'W'}]; end
  ports = get_param (sprintf ('%s/B%d', name, k), 'Ports');
  assert (ports(1) == numel (used));
  for port = 1:numel (used), add_line (name, [used{port} '/1'], sprintf ('B%d/%d', k, port)); end
end

function add_signals (name, fields)
  signals = inputs ();
  for k = 1:numel (fields)
    add_block ('simulink/Sources/Repeating Sequence Stair', [name '/' fields{k}], ...
               'OutValues', mat2str (signals.(fields{k})), 'tsamp', '.25');
  end
end

function name = new_model (octave)
  name = sprintf ('ob_pidm_%d', round (rand () * 1e8));
  new_system (name);
  if octave
    set_param (name, 'Solver', 'ode1');
  else
    set_param (name, 'SolverType', 'Fixed-step', 'Solver', 'ode1', 'SaveOutput', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
  set_param (name, 'FixedStep', '.25', 'StopTime', '4.75', 'SaveFormat', 'Array');
end

function remove_folder (folder)
  confirm_recursive_rmdir (false, 'local');
  rmdir (folder, 's');
end

function finish_test (octave, previous)
  if octave, ob_simulink ('compatibility', previous); end
end
