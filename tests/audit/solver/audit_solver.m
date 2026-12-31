function audit_solver (reference)
  % AUDIT_SOLVER  Cross-check closed-loop trajectories and RK4 convergence.
  % Run in fresh sessions from the repository root with a shared MAT path.
  % MATLAB: addpath('tests/audit/solver'); audit_solver('reference.mat')
  % Octave: ob_setup('simulink'); addpath('tests/audit/solver'); audit_solver('reference.mat')
  % Omitting the path in Octave runs only the analytical checks.
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  compare = octave && nargin == 1;
  if compare
    ref = load (reference, 'traces');
  end
  [~, model] = fileparts (tempname ());
  model = ['audit_' regexprep(model, '[^A-Za-z0-9_]', '_')];
  new_system (model);
  cleanup = onCleanup (@() close_system(model, 0));
  add_block ('simulink/Continuous/Integrator', [model '/X'], 'InitialCondition', '1');
  add_block ('simulink/Math Operations/Gain', [model '/K']);
  add_block ('simulink/Sinks/Out1', [model '/Out']);
  add_line (model, 'X/1', 'K/1');
  add_line (model, 'K/1', 'X/1');
  add_line (model, 'X/1', 'Out/1');
  set_param (model, 'SaveFormat', 'Array', 'StopTime', '1', 'ReturnWorkspaceOutputs', 'on');
  rates = [-2 -2 -2 1 0 -2 -100];
  ticks = [8 16 32 32 32 0 0];
  solvers = {'ode4','ode4','ode4','ode4','ode4','ode45','ode15s'};
  traces = cell (size (rates));
  errors = zeros (size (rates));
  for i = 1:numel (rates)
    set_param ([model '/K'], 'Gain', num2str(rates(i)));
    if ticks(i)
      set_param (model, 'Solver', solvers{i}, 'FixedStep', num2str(1/ticks(i), 17));
    else
      set_param (model, 'Solver', solvers{i}, 'RelTol', '1e-9', ...
                 'AbsTol', '1e-11', 'MaxStep', '0.02');
    end
    out = sim (model);
    t = out.tout(:);
    y = out.yout(:);
    assert (numel (t) == numel (y) && t(1) == 0 && abs (t(end)-1) < 1e-13);
    assert (all (diff (t) > 0) && all (isfinite (y)) && y(1) == 1);
    traces{i} = [t y];
    errors(i) = max (abs (y - exp (rates(i)*t)));
    fprintf ('%s K=%g samples=%d analytic_max=%.4g\n', solvers{i}, rates(i), numel(t), errors(i));
    if ticks(i)
      assert (isequal (t, (0:ticks(i))' / ticks(i)));
      z = rates(i) / ticks(i);
      step = 1 + z + z^2/2 + z^3/6 + z^4/24;
      assert (max (abs (y - step.^(0:ticks(i))')) < 1e-12);
    else
      assert (errors(i) < 2e-7);
    end
    if compare
      matlab_trace = ref.traces{i};
      if ticks(i)
        assert (isequal (t, matlab_trace(:,1)));
        delta = max (abs (y - matlab_trace(:,2)));
        fprintf ('  MATLAB trajectory max delta %.4g\n', delta);
        assert (delta < 1e-12);
      else
        % Adaptive grids differ. Check each trace on its own grid, then
        % compare both final states at t = 1 without interpolation.
        assert (max (abs (matlab_trace(:,2) - exp (rates(i)*matlab_trace(:,1)))) < 2e-7);
        delta = abs (y(end) - matlab_trace(end,2));
        fprintf ('  MATLAB endpoint delta %.4g\n', delta);
        assert (delta < 4e-7);
      end
    end
  end
  orders = log2 (errors(1:2) ./ errors(2:3));
  fprintf ('RK4 observed orders %.4f %.4f\n', orders);
  assert (all (orders > 3.8 & orders < 4.5));
  if ~octave && nargin == 1
    save (reference, 'traces', '-v7');
  end
end
