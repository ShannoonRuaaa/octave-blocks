function test_ob_delay_port_history ()
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_delay_ports';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Constant','Data','Value','[9;8]');
  add ('Sources/Constant','Seed','Value','[1 2 3;4 5 6]');
  add ('Sources/Constant','Length','Value','2');
  add ('Discrete/Delay','Fixed','InitialConditionSource','Input port', ...
       'DelayLength','3','SampleTime','[.5 .25]');
  add ('Discrete/Delay','Variable','InitialConditionSource','Input port', ...
       'DelayLengthSource','Input port','DelayLengthUpperLimit','3','SampleTime','[.5 .25]');
  add ('Sinks/Out1','Y');
  add ('Sinks/Out1','Z');
  wire ('Data/1','Fixed/1');
  wire ('Seed/1','Fixed/2');
  wire ('Data/1','Variable/1');
  wire ('Length/1','Variable/2');
  wire ('Seed/1','Variable/3');
  wire ('Fixed/1','Y/1');
  wire ('Variable/1','Z/1');
  set_param (name,'StopTime','2','Solver','ode4','FixedStep','.25','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  for pair = {[9;8], [1 2 3;4 5 6]; [9;8], 7; 9, [1 2 3;4 5 6]; ...
              9, [1 2 3]; 9, [1;2;3]}.'
    data = pair{1};
    seed = pair{2};
    set_param ([name '/Data'], 'Value', mat2str (data));
    set_param ([name '/Seed'], 'Value', mat2str (seed));
    if isscalar (seed)
      history = repmat (seed, numel (data), 3);
    elseif isvector (seed)
      history = seed(:)';
    else
      history = seed;
    end
    if isscalar (data), data = repmat (data, size (history, 1), 1); end
    fixed = [history data]';
    variable = [history(:,2:3) data data]';
    hits = [fixed variable];
    expected = [zeros(1,size(hits,2)); hits(ceil((1:8)/2),:)];
    out = sim (name);
    assert (isequal (out.yout, expected));
    if octave, check_compiled (name, expected); end
  end
  if octave
    set_param ([name '/Data'], 'Value', '[9;8]');
    set_param ([name '/Seed'], 'Value', '[1;4]');
    fail ('sim (name)', 'history column');
    set_param ([name '/Seed'], 'Value', '[1 2 3]');
    fail ('sim (name)', 'data channels');
  end
  % A changing history is sampled once, at the first offset hit.
  set_param ([name '/Data'], 'Value', '[9;8]');
  delete_line (name, 'Seed/1', 'Fixed/2');
  delete_line (name, 'Seed/1', 'Variable/3');
  delete_block ([name '/Seed']);
  add ('Sources/Clock', 'Clock');
  add ('Math Operations/Gain', 'History', 'Gain', '[4 8 12;16 20 24]', ...
       'Multiplication', 'Element-wise(K.*u)');
  wire ('Clock/1', 'History/1');
  wire ('History/1', 'Fixed/2');
  wire ('History/1', 'Variable/3');
  out = sim (name);
  hits = [1 4 2 5; 2 5 3 6; 3 6 9 8; 9 8 9 8];
  expected = [zeros(1,4); hits(ceil((1:8)/2),:)];
  assert (isequal (out.yout, expected));
  if octave, check_compiled (name, expected); end
  % Data may take longer to resolve than the initial input. State updates
  % have no direct feedthrough and can follow the first output evaluation.
  delete_line (name, 'Data/1', 'Fixed/1');
  delete_line (name, 'Data/1', 'Variable/1');
  source = 'Data/1';
  for k = 1:8
    id = sprintf ('Pass%d', k);
    add ('Math Operations/Gain', id, 'Gain', '1');
    wire (source, [id '/1']);
    source = [id '/1'];
  end
  wire (source, 'Fixed/1');
  wire (source, 'Variable/1');
  out = sim (name);
  assert (isequal (out.yout, expected));
  if octave, check_compiled (name, expected); end
  % Select a different history tap while the initial samples are shifting.
  delete_line (name, 'Length/1', 'Variable/2');
  add ('Sources/Step', 'Select', 'Time', '.75', 'Before', '1', 'After', '3');
  wire ('Select/1', 'Variable/2');
  hits = [1 4 3 6; 2 5 2 5; 3 6 3 6; 9 8 9 8];
  expected = [zeros(1,4); hits(ceil((1:8)/2),:)];
  out = sim (name);
  assert (isequal (out.yout, expected));
  if octave, check_compiled (name, expected); end
  if octave, check_growth (); end
  disp ('External delay histories passed');
end

function check_growth ()
  % Stored coefficients grow linearly with the capacity, and a long
  % history still leaves in order, for fixed and variable lengths.
  name = 'ob_delay_growth';
  counts = zeros (2, 2);
  lengths = [20 40];
  ids = {'Fixed','Variable'};
  for k = 1:2
    n = lengths(k);
    new_system (name);
    cleanup = onCleanup (@() close_system (name, 0));
    add = @(lib,id,varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
    add ('Sources/Constant', 'Data', 'Value', '-1');
    add ('Sources/Constant', 'Seed', 'Value', mat2str ([1:n; 101:100+n]));
    add ('Sources/Constant', 'Length', 'Value', num2str (n-5));
    add ('Discrete/Delay', 'Fixed', 'InitialConditionSource', 'Input port', ...
         'DelayLength', num2str (n), 'SampleTime', '1');
    add ('Discrete/Delay', 'Variable', 'InitialConditionSource', 'Input port', ...
         'DelayLengthSource', 'Input port', 'DelayLengthUpperLimit', num2str (n), 'SampleTime', '1');
    add ('Sinks/Out1', 'Y');
    add ('Sinks/Out1', 'Z');
    for pair = {'Data/1','Fixed/1'; 'Seed/1','Fixed/2'; 'Data/1','Variable/1'; ...
                'Length/1','Variable/2'; 'Seed/1','Variable/3'; 'Fixed/1','Y/1'; 'Variable/1','Z/1'}.'
      add_line (name, pair{1}, pair{2});
    end
    set_param (name, 'StopTime', num2str (n+1), 'Solver', 'ode4', 'FixedStep', '1', 'SaveFormat', 'Array');
    out = sim (name);
    fixed = [[1:n; 101:100+n], -ones(2,2)]';
    variable = [[6:n; 106:100+n], -ones(2,7)]';
    assert (isequal (out.yout, [fixed variable]));
    model = ob_simulink ('get_model', name);
    for j = 1:2
      block = model.blocks(strcmp ({model.blocks.name}, ids{j}));
      values = {block.value.blocks.value};
      counts(k,j) = sum (cellfun (@numel, values(cellfun (@isnumeric, values))));
    end
    clear cleanup;
  end
  assert (all (counts(2,:) < 2.1 * counts(1,:)));
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end

function check_compiled (name, expected)
  model = ob_simulink ('get_model', name);
  ids = find (strcmp ({model.blocks.type}, 'Outport'));
  idx = [1 2 4 6 8 9];
  for solver = {'rk4', 'ode45'}
    for run = {@ob_run, @ob_accelerate}
      r = run{1} (model, (idx-1)/4, struct ('solver', solver{1}));
      actual = [[r.values{:,ids(1)}]' [r.values{:,ids(2)}]'];
      assert (isequal (actual, expected(idx,:)));
    end
  end
  for id = {'Fixed','Variable'}
    widths = get_param ([name '/' id{1}], 'CompiledPortWidths');
    assert (widths.Outport == size (expected, 2) / 2);
  end
end
