function test_ob_pid_states ()
  % Initial states, controller types and anti-windup of the PID Controller
  % blocks. The expected values come from the forward Euler recursion in
  % expected_output, which ode1 also follows for a continuous controller.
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
  check_settings (octave);
  check_two_inputs (octave);
  check_vectors (octave);
  check_variable_step (octave);
  check_rejections ();
  if octave, check_saved (); check_generated_code (); check_builder (); end
  disp ('PID states passed');
end

function check_settings (octave)
  % Every controller type, form and anti-windup mode, in both time domains.
  base = settings ();
  for discrete = [false true]
    for form = {'Parallel', 'Ideal'}
      for type = {'PID', 'PI', 'PD', 'P', 'I'}
        for windup = {'off', 'none', 'back-calculation', 'clamping'}
          if ~strcmp (type{1}, 'PID') && any (strcmp (windup{1}, {'off', 'none'})), continue; end
          s = base;
          s.Form = form{1};
          s.Controller = type{1};
          if ~strcmp (windup{1}, 'off'), s.Limits = [-1 3.5]; s.AntiWindupMode = windup{1}; end
          check_run (s, discrete, false, octave);
        end
      end
    end
    % A zero gain keeps its state, and a zero P removes everything in ideal form.
    s = base; s.I = 0; s.D = 0; check_run (s, discrete, false, octave);
    s.P = 0; s.Form = 'Ideal'; check_run (s, discrete, false, octave);
    % Anti-windup is not used without output limits.
    s = base; s.AntiWindupMode = 'clamping'; s.InitialConditionForIntegrator = 20;
    check_run (s, discrete, false, octave);
    % Nor is the state of a term that the controller leaves out checked.
    s.Controller = 'PD'; s.Limits = [-1 3.5]; check_run (s, discrete, false, octave);
    % A negative integral gain clamps on the other side.
    s = base; s.I = -3; s.Limits = [-1 3.5]; s.AntiWindupMode = 'clamping';
    check_run (s, discrete, false, octave);
    s = base; s.P = -2; s.Form = 'Ideal'; s.Limits = [-1 3.5]; s.AntiWindupMode = 'clamping';
    check_run (s, discrete, false, octave);
  end
end

function check_two_inputs (octave)
  for discrete = [false true]
    for windup = {'back-calculation', 'clamping'}
      for form = {'Parallel', 'Ideal'}
        s = settings ();
        s.Form = form{1}; s.Limits = [-1 3.5]; s.AntiWindupMode = windup{1};
        check_run (s, discrete, true, octave);
      end
    end
  end
end

function check_vectors (octave)
  % One controller with three states and a scalar input.
  for discrete = [false true]
    s = settings ();
    s.InitialConditionForIntegrator = [1 2 3];
    s.InitialConditionForFilter = [.1 .2 .3];
    check_run (s, discrete, false, octave);
    s.Limits = [-1 3.5];
    for windup = {'back-calculation', 'clamping'}
      s.AntiWindupMode = windup{1};
      check_run (s, discrete, false, octave);
    end
    % Only one of the states is a vector.
    s.InitialConditionForIntegrator = 2;
    check_run (s, discrete, false, octave);
  end
end

function check_variable_step (octave)
  % x' = 2-t reaches the limit 1 at t = 2-sqrt(2), and stays there until the
  % input changes sign at t = 2. Without clamping it returns to 1 later.
  t = (0:12).'/4;
  free = 2*t - t.^2/2;
  held = free;
  held(t > 2-sqrt (2)) = 1;
  held(t > 2) = 1 - (t(t > 2)-2).^2/2;
  modes = {'clamping', 'none'};
  expected = [held, min(free, 1)];
  for k = 1:2
    name = new_model (octave);
    cleanup = onCleanup (@() close_system (name, 0));
    add_block ('simulink/Sources/Clock', [name '/Time']);
    add_block ('simulink/Math Operations/Bias', [name '/Input'], 'Bias', '-2');
    add_block ('simulink/Math Operations/Gain', [name '/Sign'], 'Gain', '-1');
    add_block ('simulink/Continuous/PID Controller', [name '/Block'], 'Controller', 'I', ...
               'LimitOutput', 'on', 'UpperSaturationLimit', '1', 'LowerSaturationLimit', '-1');
    set_param ([name '/Block'], 'AntiWindupMode', modes{k});
    add_block ('simulink/Sinks/Out1', [name '/Out']);
    add_line (name, 'Time/1', 'Input/1'); add_line (name, 'Input/1', 'Sign/1');
    add_line (name, 'Sign/1', 'Block/1'); add_line (name, 'Block/1', 'Out/1');
    if ~octave, set_param (name, 'SolverType', 'Variable-step'); end
    set_param (name, 'Solver', 'ode45', 'RelTol', '1e-8', 'AbsTol', '1e-9', 'StopTime', '3', ...
               'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', '0:.25:3');
    % Simulink clamps one step late, so its error is about one step long.
    limit = 1e-5;
    if ~octave, set_param (name, 'MaxStep', '.001'); limit = 3e-3; end
    out = sim (name);
    assert (max (abs (out.yout - expected(:,k))) < limit);
    clear cleanup;
  end
end

function check_rejections ()
  name = new_model (exist ('OCTAVE_VERSION', 'builtin') ~= 0);
  cleanup = onCleanup (@() close_system (name, 0));
  limits = {'LimitOutput', 'on', 'UpperSaturationLimit', '3.5', 'LowerSaturationLimit', '-1'};
  edits = {[limits {'InitialConditionForIntegrator', '4'}]
           [limits {'InitialConditionForFilter', '-2'}]
           {'InitialConditionForIntegrator', 'NaN'}
           {'InitialConditionForFilter', '1i'}
           {'AntiWindupMode', 'other'}
           {'Controller', 'ID'}
           {'TimeDomain', 'Discrete-time', 'SampleTime', '[.25 .125]'}};
  add_block ('simulink/Sources/Clock', [name '/Time']);
  add_block ('simulink/Sinks/Out1', [name '/Out']);
  blocks = {'simulink/Continuous/PID Controller', 'simulink/Continuous/PID Controller (2DOF)'};
  blocks = blocks([ones(1, numel (edits)) 2]);
  edits{end+1} = {'Controller', 'I'};
  for k = 1:numel (edits)
    failed = false;
    try
      add_block (blocks{k}, [name '/Block']);
      set_param ([name '/Block'], edits{k}{:});
      add_line (name, 'Time/1', 'Block/1'); add_line (name, 'Block/1', 'Out/1');
      sim (name);
    catch
      failed = true;
    end
    assert (failed);
    try, delete_line (name, 'Time/1', 'Block/1'); catch, end
    try, delete_line (name, 'Block/1', 'Out/1'); catch, end
    delete_block ([name '/Block']);
  end
end

function check_saved ()
  % The settings survive saving, and a block saved without them has the defaults.
  s = settings ();
  s.Limits = [-1 3.5]; s.AntiWindupMode = 'clamping';
  name = pid_model (s, false, false, true);
  file = [tempname() '.mat'];
  remove = onCleanup (@() delete (file));
  expected = sim (name).yout;
  save_system (name, file);
  close_system (name, 0);
  loaded = load_system (file);
  loaded = get_param (loaded, 'Name');
  cleanup = onCleanup (@() close_system (loaded, 0));
  assert (strcmp (get_param ([loaded '/Block'], 'AntiWindupMode'), 'clamping'));
  assert (isequal (sim (loaded).yout, expected));
end

function check_generated_code ()
  % Interpreter, compiled model and exported C agree for every anti-windup mode.
  for discrete = [false true]
    for windup = {'back-calculation', 'clamping'}
      s = settings ();
      s.Limits = [-1 3.5]; s.AntiWindupMode = windup{1};
      name = pid_model (s, discrete, false, true);
      cleanup = onCleanup (@() close_system (name, 0));
      expected = expected_output (s, discrete, false);
      set_param (name, 'SimulationMode', 'accelerator');
      out = sim (name);
      assert (max (abs (out.yout - expected)) < 1e-12);
      [model, config, options] = ob_simulink ('get_model', name);
      check_c (model, config, options, expected);
      clear cleanup;
    end
  end
end

function check_c (model, config, options, expected)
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
  error_size = max (abs (values - repmat (expected, 1, size (values, 2))), [], 1);
  assert (any (error_size < 1e-9));
end

function check_builder ()
  % The options of ob_pid_controller; without them the model is unchanged.
  plain = ob_pid_controller (2, 0, 0, 2, struct ('x0_i', 5));
  kept = ob_pid_controller (2, 0, 0, 2, struct ('x0_i', 5, 'keep_states', true));
  assert (~any (strcmp ({plain.blocks.type}, 'Integrator')));
  assert (any (strcmp ({kept.blocks.type}, 'Integrator')));
  clamped = ob_pid_controller (2, 3, 0, 2, struct ('limits', [-1 1], 'Kb', 2, 'clamp', true));
  assert (any (strcmp ({clamped.blocks.name}, 'Clamp')) && ~any (strcmp ({clamped.blocks.name}, 'Kb')));
  for options = {struct('clamp', 2), struct('keep_states', 'on'), struct('x0_i', [1 2])}
    message = '';
    try, ob_pid_controller (1, 1, 1, 2, options{1}); catch err, message = err.message; end
    assert (strncmp (message, 'ob_pid_controller:', 18));
  end
end

function s = settings ()
  s = struct ('P', 2, 'I', 3, 'D', .5, 'N', 2, 'Form', 'Parallel', 'Controller', 'PID', 'AntiWindupMode', 'none', 'Kb', 2, ...
              'InitialConditionForIntegrator', 2, 'InitialConditionForFilter', .3, 'Limits', []);
end

function check_run (s, discrete, two, octave)
  name = pid_model (s, discrete, two, octave);
  cleanup = onCleanup (@() close_system (name, 0));
  out = sim (name);
  expected = expected_output (s, discrete, two);
  actual = out.yout;
  if ndims (actual) == 3, actual = reshape (actual, [], size (expected, 1)).'; end
  assert (isequal (size (actual), size (expected)));
  assert (max (abs (actual(:) - expected(:))) < 1e-11);
end

function [r, y] = inputs ()
  r = [1 -1 .5 2 1 -1 .5 2 -1 -1 -1 -1 2 -1 1 .5 2 1 1 -1].';
  y = repmat ([.25; .5; -.75], 7, 1);
  y = y(1:numel (r));
end

function name = pid_model (s, discrete, two, octave)
  name = new_model (octave);
  [r, y] = inputs ();
  if discrete, block = 'simulink/Discrete/Discrete PID Controller'; else, block = 'simulink/Continuous/PID Controller'; end
  if two, block = 'simulink/Continuous/PID Controller (2DOF)'; end
  add_block (block, [name '/Block']);
  s.Text = {};
  for field = {'P', 'I', 'D', 'N', 'Kb', 'InitialConditionForIntegrator', 'InitialConditionForFilter'}
    s.Text = [s.Text field {mat2str(s.(field{1}), 17)}];
  end
  if discrete, s.Text = [s.Text {'TimeDomain', 'Discrete-time', 'SampleTime', '.25'}]; end
  if two, s.Text = [s.Text {'b', '.5', 'c', '.2'}]; end
  if ~isempty (s.Limits)
    s.Text = [s.Text {'LimitOutput', 'on', 'UpperSaturationLimit', num2str(s.Limits(2)), 'LowerSaturationLimit', num2str(s.Limits(1))}];
  end
  set_param ([name '/Block'], s.Text{:}, 'Form', s.Form, 'Controller', s.Controller, 'AntiWindupMode', s.AntiWindupMode);
  add_block ('simulink/Sources/Repeating Sequence Stair', [name '/R'], 'OutValues', mat2str (r.'), 'tsamp', '.25');
  add_line (name, 'R/1', 'Block/1');
  if two
    add_block ('simulink/Sources/Repeating Sequence Stair', [name '/Y'], 'OutValues', mat2str (y.'), 'tsamp', '.25');
    add_line (name, 'Y/1', 'Block/2');
  end
  add_block ('simulink/Sinks/Out1', [name '/Out']);
  add_line (name, 'Block/1', 'Out/1');
end

function u = expected_output (s, discrete, two)
  % Forward Euler with period 1/4 of the parallel form.
  h = .25;
  [r, y] = inputs ();
  if two, ep = .5*r - y; ei = r - y; ed = .2*r - y; else, ep = r; ei = r; ed = r; end
  used = [any(s.Controller == 'P') any(s.Controller == 'I') any(s.Controller == 'D')];
  gains = [s.P s.I s.D] .* used;
  scale = 1;
  if strcmp (s.Form, 'Ideal') && used(1), scale = s.P; gains(2:3) = scale * gains(2:3); end
  x = scale * used(2) * s.InitialConditionForIntegrator;
  f = scale * used(3) * s.InitialConditionForFilter;
  limits = [-Inf Inf];
  if ~isempty (s.Limits), limits = s.Limits; end
  previous = 0;
  for k = 1:numel (r)
    derivative = s.N * (gains(3)*ed(k) - f);
    raw = gains(1)*ep(k) + x + derivative;
    u(k,:) = min (max (raw, limits(1)), limits(2));
    into = gains(2)*ei(k);
    push = (raw - u(k,:)) .* into;
    % Without P, the ideal form clamps for either sign of the input.
    if strcmp (s.Form, 'Ideal') && ~used(1), push = (raw - u(k,:)).^2; end
    if strcmp (s.AntiWindupMode, 'back-calculation') && ~isempty (s.Limits)
      into = into + scale * s.Kb * (u(k,:) - raw);
    elseif strcmp (s.AntiWindupMode, 'clamping') && ~isempty (s.Limits)
      % A continuous controller uses the condition of the step before.
      now = push;
      if ~discrete, now = previous; end
      into = into * (now <= 0);
      previous = push;
    end
    x = x + used(2)*h*into;
    f = f + h*derivative;
  end
end

function name = new_model (octave)
  name = sprintf ('ob_pid_%d', round (rand () * 1e8));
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
