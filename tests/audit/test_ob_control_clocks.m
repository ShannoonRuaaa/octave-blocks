function test_ob_control_clocks ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  if octave, ob_simulink_setup (); else, load_system ('simulink'); end
  for combined = [false true]
    name = 'ob_control_rates';
    new_system (name);
    cleanup = onCleanup (@() close_system (name, 0));
    add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
    wire = @(a,b) add_line (name,a,b);
    add ('Sources/Clock','Time');
    add ('Discrete/Zero-Order Hold','Data','SampleTime','.125');
    add ('Discrete/Zero-Order Hold','Gate','SampleTime','.25');
    if combined
      kind = 'Enabled and Triggered'; control = 'Trigger';
    else
      kind = 'Resettable'; control = 'Reset';
    end
    add (['Ports & Subsystems/' kind ' Subsystem'],'Body');
    add ('Sinks/Out1','Y');
    sub = [name '/Body'];
    delete_line (sub,'In1/1','Out1/1');
    add ('Math Operations/Gain','Body/Scale','Gain','2');
    add_line (sub,'In1/1','Scale/1');
    add_line (sub,'Scale/1','Out1/1');
    wire ('Time/1','Data/1');
    wire ('Time/1','Gate/1');
    wire ('Data/1','Body/1');
    wire ('Gate/1',['Body/' control]);
    wire ('Body/1','Y/1');
    paths = {'Body','Body/In1','Body/Scale','Body/Out1',['Body/' control],'Y'};
    if combined
      add ('Discrete/Zero-Order Hold','EnableSource','SampleTime','.125');
      wire ('Time/1','EnableSource/1');
      wire ('EnableSource/1','Body/Enable');
      paths{end+1} = 'Body/Enable';
    end
    set_param (name,'StopTime','1','Solver','ode4','FixedStep','.125','SaveFormat','Array');
    if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
    for period = {'.125','.5','.25'}
      set_param ([name '/Data'],'SampleTime',period{1});
      if ~octave
        feval (name,[],[],[],'compile');
        stop = onCleanup (@() feval (name,[],[],[],'term'));
      end
      actual = get_param (strcat ([name '/'],paths),'CompiledSampleTime');
      dt = str2double (period{1});
      data = [dt 0]; gate = [.25 0]; event = [-1 -1];
      if combined
        expected = {gate,event,event,event,event,gate,event};
      else
        body = unique ([data;gate],'rows');
        if size (body,1) > 1, body = num2cell (body,2); end
        expected = {body,data,data,data,gate,data};
      end
      for k = 1:numel (paths)
        assert (isequal (actual{k},expected{k}), paths{k});
      end
      if ~octave, clear stop; end
      out = sim (name);
      t = (0:.125:1)';
      y = 2*dt*floor (t/dt);
      if combined
        y(t < .25) = 0;
        y(t >= .25) = y(t == .25);
      end
      assert (isequal (out.yout,y));
    end
    if ~combined
      % Delay starts at 7. The rising reset at .25 must restore 7.
      delete_line (sub,'Scale/1','Out1/1');
      add ('Discrete/Unit Delay','Body/Memory','SampleTime','.25','InitialCondition','7');
      add_line (sub,'Scale/1','Memory/1');
      add_line (sub,'Memory/1','Out1/1');
      y = [7;7;7;7;.5;.5;1;1;1.5];
    end
    delete_line (name,'Body/1','Y/1');
    add ('Signal Attributes/Rate Transition','Transfer','OutPortSampleTime','.125', ...
         'InitialCondition','5','Integrity','on','Deterministic','on');
    if octave, set_param ([name '/Transfer'],'OctaveInputSampleTime','auto'); end
    wire ('Body/1','Transfer/1');
    wire ('Transfer/1','Y/1');
    out = sim (name);
    expected = [5;5;y(1:end-2)];
    assert (isequal (out.yout,expected));
    if octave
      m = ob_simulink ('get_model', name);
      r = ob_accelerate (m,t');
      assert (isequal (cell2mat (r.values(:,5)),out.yout));
    end
    clear cleanup;
  end
  disp ('Combined and reset clock checks passed');
end
