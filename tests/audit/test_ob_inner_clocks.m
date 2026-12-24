function test_ob_inner_clocks ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  if octave, ob_simulink_setup (); else, load_system ('simulink'); end
  for kind = {'Enabled','Resettable'}
    name = 'ob_inner_rates';
    new_system (name);
    cleanup = onCleanup (@() close_system (name, 0));
    add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
    wire = @(a,b) add_line (name,a,b);
    add (['Ports & Subsystems/' kind{1} ' Subsystem'],'Body');
    sub = [name '/Body'];
    delete_line (sub,'In1/1','Out1/1');
    add ('Signal Attributes/Rate Transition','Body/Transfer','OutPortSampleTime','.25', ...
         'InitialCondition','5','Integrity','on','Deterministic','on');
    if octave, set_param ([sub '/Transfer'],'OctaveInputSampleTime','auto'); end
    add ('Ports & Subsystems/Subsystem','Body/Pass');
    add_line (sub,'In1/1','Pass/1');
    add_line (sub,'Pass/1','Transfer/1');
    add_line (sub,'Transfer/1','Out1/1');
    add ('Sources/Clock','Time');
    add ('Discrete/Zero-Order Hold','Data','SampleTime','.5');
    add ('Sources/Constant','Gate','Value','1');
    add ('Sinks/Out1','Y');
    wire ('Time/1','Data/1');
    wire ('Data/1','Body/1');
    if strcmp (kind{1},'Enabled')
      control_name = 'Enable';
      wire ('Gate/1','Body/Enable');
    else
      set_param ([name '/Gate'],'Value','0');
      control_name = 'Reset';
      wire ('Gate/1','Body/Reset');
    end
    wire ('Body/1','Y/1');
    set_param (name,'StopTime','3','Solver','ode4','FixedStep','.25','SaveFormat','Array');
    if ~octave, set_param (name,'SolverType','Fixed-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
    for period = [.5 .75]
      set_param ([name '/Data'],'SampleTime',num2str (period));
      out = sim (name);
      t = (0:.25:3)';
      expected = period*(floor(t/period)-1);
      expected(t < period) = 5;
      assert (isequal (out.yout,expected));
      if octave
        check_compiled (name,t,expected);
      else
        feval (name,[],[],[],'compile');
        stop = onCleanup (@() feval (name,[],[],[],'term'));
      end
      assert (isequal (get_param ([sub '/Transfer'],'CompiledSampleTime'),{[.25 0];[period 0]}));
      if ~octave, clear stop; end
    end
    delete_line (name,'Gate/1',['Body/' control_name]);
    add ('Sources/Step','Change','Time','1','Before','0','After','1');
    wire ('Change/1',['Body/' control_name]);
    out = sim (name);
    % The control changes between slow hits. The next slow hit at 1.5
    % publishes the initial condition, retaining the global clock phase.
    expected = [0;0;0;0;0;0;5;5;5;1.5;1.5;1.5;2.25];
    if strcmp (kind{1},'Resettable'), expected(1:3) = 5; end
    assert (isequal (out.yout,expected));
    if octave, check_compiled (name,t,expected); end
    % Reverse the rate relationship without rebuilding the subsystem.
    set_param ([name '/Data'],'SampleTime','.25');
    set_param ([sub '/Transfer'],'OutPortSampleTime','.75');
    out = sim (name);
    expected = .75*floor (t/.75);
    if strcmp (kind{1},'Enabled'), expected(t < 1.5) = 0; end
    assert (isequal (out.yout,expected));
    if octave, check_compiled (name,t,expected); end
    clear cleanup;
  end
  disp ('Conditional input clock checks passed');
end

function check_compiled (name,t,expected)
  model = ob_simulink ('get_model',name);
  result = ob_accelerate (model,t');
  sink = find (strcmp ({model.blocks.type}, 'Outport'));
  assert (isequal (cell2mat (result.values(:,sink)),expected));
end
