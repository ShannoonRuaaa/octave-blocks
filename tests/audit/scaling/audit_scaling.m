function stats = audit_scaling(reference, repeats)
% AUDIT_SCALING Compare warm simulation latency and complete clock/gain traces.
% Run in MATLAB first with a new reference path, then Octave with that path.
% In Octave only, pass '' to run against the analytical solution alone.
% Columns are gains, steps, median/min/max seconds, peak analytical error
% and peak MATLAB error (NaN if unavailable). See README.md.
  if nargin < 2, repeats = 3; end
  assert(isscalar(repeats) && isfinite(repeats) && repeats >= 1 && repeats == fix(repeats));
  octave = exist('OCTAVE_VERSION','builtin') ~= 0;
  cases = [4 128; 16 128; 64 128; 16 32; 16 512];
  traces = cell(size(cases,1),1);
  stats = nan(size(cases,1),7);
  if octave && ~isempty(reference)
    ref = load(reference);
    assert(isequal(cases,ref.cases));
  elseif ~octave
    assert(~isempty(reference) && ~exist(reference,'file'), 'Use a new .mat reference path');
    load_system('simulink');
  end
  fprintf('gains steps median_s min_s max_s analytic_error matlab_error\n');
  for i = 1:size(cases,1)
    n = cases(i,1);
    steps = cases(i,2);
    t = (0:steps)' / 128;
    gain = 1.0078125;
    if octave
      model = make_chain(n,gain);
      run = @() ob_run(model,t);
    else
      [~,name] = fileparts(tempname);
      name = ['ob_' regexprep(name,'[^a-zA-Z0-9]','_')];
      new_system(name);
      cleanup = onCleanup(@() close_system(name,0));
      configure_chain(name,n,gain,t(end));
      run = @() sim(name);
    end
    elapsed = zeros(repeats,1);
    worst = 0;
    peer = NaN;
    if octave && ~isempty(reference), peer = 0; end
    for j = 0:repeats
      start = tic;
      out = run();
      seconds = toc(start);
      if j > 0, elapsed(j) = seconds; end
      if octave
        actual = [out.t ob_scope_data(out,n+2)];
      else
        actual = [out.tout out.yout];
      end
      assert(isequal(size(actual),[steps+1 2]) && all(isfinite(actual(:))));
      assert(isequal(actual(:,1),t));
      worst = max(worst,max(abs(actual(:,2) - t .* gain^n)));
      assert(worst < 1e-12, 'Analytical trajectory mismatch');
      if octave && ~isempty(reference)
        expected = ref.traces{i};
        assert(isequal(size(expected),size(actual)) && all(isfinite(expected(:))));
        assert(isequal(expected(:,1),t));
        peer = max(peer,max(abs(actual(:,2)-expected(:,2))));
        assert(peer < 1e-12, 'MATLAB trajectory mismatch');
      end
    end
    traces{i} = actual;
    stats(i,:) = [n steps median(elapsed) min(elapsed) max(elapsed) worst peer];
    fprintf('%d %d %.6g %.6g %.6g %.5g %.5g\n',stats(i,:));
    if ~octave, clear cleanup; end
  end
  fprintf('Endpoint log slopes (gains, steps): %.3f %.3f\n', ...
          log(stats(3,3)/stats(1,3))/log(16),log(stats(5,3)/stats(4,3))/log(16));
  if ~octave
    matlab_version = version;
    save(reference,'cases','traces','stats','matlab_version','-v7');
  end
end

function model = make_chain(n,gain)
  blocks = repmat(struct('type','Gain','value',gain,'name','','x',0,'y',0.5),1,n+2);
  for i = 1:n+2
    blocks(i).name = sprintf('B%d',i);
    blocks(i).x = i/(n+3);
  end
  blocks(1).type = 'Time';
  blocks(1).value = [];
  blocks(end).type = 'Scope';
  blocks(end).value = [];
  model.blocks = blocks;
  ports = ones(n+1,1);
  model.edges = [(1:n+1)' ports (2:n+2)' ports];
end

function configure_chain(name,n,gain,stop)
  add_block('simulink/Sources/Clock',[name '/B1']);
  for i = 2:n+1
    add_block('simulink/Math Operations/Gain',sprintf('%s/B%d',name,i), ...
              'Gain',sprintf('%.17g',gain));
  end
  add_block('simulink/Sinks/Out1',sprintf('%s/B%d',name,n+2));
  for i = 1:n+1
    add_line(name,sprintf('B%d/1',i),sprintf('B%d/1',i+1));
  end
  set_param(name,'SolverType','Fixed-step','Solver','ode4','FixedStep','1/128', ...
            'StopTime',num2str(stop),'SaveTime','on','SaveOutput','on', ...
            'SaveFormat','Array','ReturnWorkspaceOutputs','on');
end
