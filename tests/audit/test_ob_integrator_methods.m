function test_ob_integrator_methods ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_integrator_methods';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Math Operations/Bias','Plus','Bias','1');
  wire ('Time/1','Plus/1');
  add ('Discrete/Zero-Order Hold','Sample');
  wire ('Plus/1','Sample/1');
  kinds = {'Integration: ','Accumulation: '};
  rules = {'Forward Euler','Backward Euler','Trapezoidal'};
  paths = cell (1,6);
  for k = 1:6
    id = ['X' num2str(k)];
    sink = ['Y' num2str(k)];
    paths{k} = [name '/' id];
    method = [kinds{1+(k>3)} rules{1+mod(k-1,3)}];
    add ('Discrete/Discrete-Time Integrator',id,'InitialCondition','4', ...
         'SampleTime','.5','IntegratorMethod',method);
    assert (strcmp (get_param (paths{k},'IntegratorMethod'),method));
    add ('Sinks/Out1',sink);
    wire ('Plus/1',[id '/1']);
    wire ([id '/1'],[sink '/1']);
  end
  set_param (name,'StopTime','2','Solver','ode4','FixedStep','.125','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  % Explicit, fixed-step continuous inheritance and discrete inheritance.
  for row = [4 0 0; 4 1 0; 1 0 1; 3 1 2]'
    rate = row(1:2)'/8;
    set_param ([name '/Sample'],'SampleTime',mat2str (rate));
    for k = 1:6
      if row(3) == 2
        dest = ['X' num2str(k) '/1'];
        delete_line (name,'Plus/1',dest);
        wire ('Sample/1',dest);
      end
      if row(3) == 0, timing = mat2str (rate); else, timing = '-1'; end
      set_param (paths{k},'SampleTime',timing);
    end
    out = sim (name);
    expected = zeros (17,6);
    for tick = row(2):16
      samples = 1 + (row(2):row(1):tick)/8;
      left = sum (samples(1:end-1));
      right = sum (samples);
      sums = [left right (left+right)/2];
      expected(tick+1,:) = 4 + [rate(1)*sums sums];
    end
    assert (max (abs (out.yout(:)-expected(:))) < 1e-10);
    if ~octave
      feval (name,[],[],[],'compile');
      stop = onCleanup (@() feval (name,[],[],[],'term'));
    end
    sinks = strcat ([name '/'],{'Y1','Y2','Y3','Y4','Y5','Y6'});
    clocks = get_param ([paths sinks],'CompiledSampleTime');
    for k = 1:12, assert (isequal (clocks{k},rate)); end
    if octave
      widths = get_param (paths,'CompiledPortWidths');
      for k = 1:6, assert (widths{k}.Outport == 1); end
      model = ob_simulink ('get_model',name);
      ids = find (strcmp ({model.blocks.type},'Outport'));
      idx = [1 2 4 7 11 16 17];
      target = expected(idx,:);
      for solver = {'rk4','ode45'}
        opts = struct ('solver',solver{1});
        r = ob_run (model,(idx-1)/8,opts);
        c = ob_accelerate (model,(idx-1)/8,opts);
        for result = {r,c}
          actual = cell2mat (result{1}.values(:,ids));
          assert (max (abs (actual(:)-target(:))) < 1e-10);
        end
      end
    else
      clear stop
    end
  end
  % A vector state must preserve both channels across the output hold.
  add ('Sources/Constant','Vector','Value','[2;-4]');
  add ('Discrete/Discrete-Time Integrator','VectorState','InitialCondition','[1;5]', ...
       'SampleTime','.5','IntegratorMethod','Integration: Trapezoidal');
  add ('Sinks/Out1','VectorOutput');
  wire ('Vector/1','VectorState/1');
  wire ('VectorState/1','VectorOutput/1');
  for offset = [0 .125]
    set_param ([name '/VectorState'],'SampleTime',mat2str ([.5 offset]));
    out = sim (name);
    t = (0:.125:2)';
    samples = floor ((t-offset)/.5);
    expected = [1 5] + (samples+.5)*[1 -2];
    expected(t<offset,:) = 0;
    assert (isequal (out.yout(:,end-1:end),expected));
    if octave
      widths = get_param ([name '/VectorState'],'CompiledPortWidths');
      assert (widths.Outport == 2);
      model = ob_simulink ('get_model',name);
      id = find (strcmp ({model.blocks.type},'Outport'),1,'last');
      c = ob_accelerate (model,t');
      assert (isequal (cell2mat (c.values(:,id)')',expected));
    end
  end
  disp ('Integration and accumulation method checks passed');
end

function finish_test (name, octave, previous)
  close_system (name,0);
  if octave, ob_simulink ('compatibility',previous); end
end
