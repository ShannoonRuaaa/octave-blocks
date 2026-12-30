function test_ob_gated_clocks ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  if octave, ob_simulink_setup (); else, load_system ('simulink'); end
  for kind = {'Enabled','Triggered'}
    name = 'ob_gated_rates';
    new_system (name);
    cleanup = onCleanup (@() close_system (name, 0));
    add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
    wire = @(a,b) add_line (name, a, b);
    add ('Sources/Clock','Time');
    add ('Discrete/Zero-Order Hold','Data','SampleTime','0.5');
    add ('Discrete/Zero-Order Hold','Gate','SampleTime','0.25');
    add (['Ports & Subsystems/' kind{1} ' Subsystem'],'Body');
    add ('Math Operations/Gain','Body/Scale','Gain','2');
    add ('Sinks/Out1','Y');
    sub = [name '/Body'];
    delete_line (sub,'In1/1','Out1/1');
    add_line (sub,'In1/1','Scale/1');
    add_line (sub,'Scale/1','Out1/1');
    wire ('Time/1','Data/1');
    wire ('Time/1','Gate/1');
    wire ('Data/1','Body/1');
    control = 'Enable';
    if strcmp (kind{1},'Triggered'), control = 'Trigger'; end
    wire ('Gate/1',['Body/' control]);
    wire ('Body/1','Y/1');
    set_param (name,'StopTime','2','Solver','ode4','FixedStep','0.25','SaveFormat','Array');
    if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
    for period = {'0.5','0.25','0.125'}
      set_param ([name '/Data'],'SampleTime',period{1});
      if strcmp (period{1},'0.125'), set_param (name,'FixedStep','0.125'); end
      if ~octave
        feval (name,[],[],[],'compile');
        stop = onCleanup (@() feval (name,[],[],[],'term'));
      end
      dt = str2double (period{1});
      data = [dt 0];
      gate = [.25 0];
      if strcmp (kind{1}, 'Enabled')
        body = unique ([data;gate], 'rows');
        if size (body,1) > 1, body = num2cell (body,2); end
        expected = {body,data,data,data,gate,data};
      else
        event = [-1 -1];
        expected = {gate,event,event,event,event,gate};
      end
      paths = {'Body','Body/In1','Body/Scale','Body/Out1',['Body/' control],'Y'};
      actual = get_param (strcat ([name '/'], paths), 'CompiledSampleTime');
      for k = 1:numel (paths)
        assert (isequal (actual{k},expected{k}), paths{k});
      end
      if ~octave, clear stop; end
      out = sim (name);
      t = (0:min(.25,dt):2)';
      y = 2 * dt * floor (t / dt);
      y(t < .25) = 0;
      if strcmp (kind{1}, 'Triggered'), y(t >= .25) = y(t == .25); end
      assert (isequal (out.yout, y));
    end
    % The final data period is .125. The trigger remains at .25.
    % Only the triggered output therefore needs a slow-to-fast buffer.
    delete_line (name,'Body/1','Y/1');
    add ('Signal Attributes/Rate Transition','Transfer','OutPortSampleTime','0.125', ...
         'InitialCondition','5','Integrity','on','Deterministic','on');
    if octave, set_param ([name '/Transfer'],'OctaveInputSampleTime','auto'); end
    wire ('Body/1','Transfer/1');
    wire ('Transfer/1','Y/1');
    out = sim (name);
    if strcmp (kind{1}, 'Triggered'), y = [5;5;y(1:end-2)]; end
    assert (isequal (out.yout, y));
    if octave
      m = ob_simulink ('get_model',name);
      r = ob_accelerate (m,t');
      assert (isequal (cell2mat (r.values(:,5)), y));
    end
    clear cleanup;
  end
  disp ('Enabled and triggered clocks passed');
end
