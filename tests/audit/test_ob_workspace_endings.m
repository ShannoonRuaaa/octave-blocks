function test_ob_workspace_endings ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup (); previous = ob_simulink ('compatibility'); ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_end_mesh';
  new_system (name);
  saved = {};
  if evalin ('base','exist(''ob_mesh_data'',''var'')')
    saved = {evalin('base','ob_mesh_data')};
  end
  cleanup = onCleanup (@() finish_test (name,octave,previous,saved));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/From Workspace','Input','VariableName','ob_mesh_data', ...
       'Interpolate','off','OutputAfterFinalValue','Setting to zero','SampleTime','.5');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('Input/1','Area/1'); wire ('Area/1','Y/1'); wire ('Input/1','Z/1');
  set_param (name,'StopTime','2','MaxStep','.3','Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  % Timed ZOH, timed linear, untimed zero fill and untimed repetition.
  for k = 1:4
    data = [0 2;.5 -1;1 4];
    policy = 'Setting to zero';
    interp = 'off';
    if k == 2, interp = 'on'; end
    if k >= 3
      data = struct('time',[],'signals',struct('values',data(:,2),'dimensions',1));
      if k == 4, policy = 'Cyclic repetition'; end
    end
    assignin('base','ob_mesh_data',data);
    for rate = {'.5','[.5 .125]','0'}
      if k >= 3 && strcmp(rate{1},'0'), continue; end
      set_param([name '/Input'],'SampleTime',rate{1},'Interpolate',interp,'OutputAfterFinalValue',policy);
      out = sim (name);
      t = out.tout(:);
      h = .8*(1e-3)^.2*1e-3/2;
      start = [0 cumsum(h*5.^(0:4))];
      start(end+1) = start(end)+.3;
      sampled = ~strcmp (rate{1},'0');
      if sampled
        if strcmp (rate{1},'.5')
          mesh = [start .5 .8 1 1.3 1.5 1.8 2];
          hits = 0:.5:2;
          levels = [2 -1 4 0 0];
          if k == 4, levels = [2 -1 4 2 -1]; end
        else
          mesh = [0 .125 .425 .625 .925 1.125 1.425 1.625 1.925 2];
          hits = .125:.5:2;
          % Only untimed data shifts its final row with the clock.
          rows = [2 -1 0 0; 1.25 .25 0 0; 2 -1 4 0; 2 -1 4 2];
          levels = rows(k,:);
        end
        area = zeros (size (t)); signal = area;
        for j = 1:numel (hits)
          signal(t >= hits(j)) = levels(j);
          area = area + levels(j)*min (.5,max (0,t-hits(j)));
        end
      else
        % Recorded R2026b dense output at the located event. Integrating
        % only as far as the final knot gives a different state.
        if k == 1
          mesh = [start .475579622385976 .572687912651593 .667084057040904 ...
                  .967084057040904 1 1 1 1.10985718602845 1.21971437205689 ...
                  1.43942874411377 1.73942874411377 2];
          area = [2*start .951159244771953 .88060400262584 .78620785823653 ...
                  .48620785823653 repmat(.462446097380822,1,8)];
          signal = interp1 (data(:,1),data(:,2),t,'previous',0);
        else
          mesh = [start start(end)+.3 start(end)+.6 1 1 1 1.11270215754982 ...
                  1.22540431509962 1.45080863019922 1.75080863019922 2];
          area = [2*start-3*start.^2 .233790150920371 .919204147281448 ...
                  repmat(.964703157839078,1,8)];
          signal = interp1 (data(:,1),data(:,2),t,'linear',0);
        end
        idx = find (t == 1);
        assert (isscalar (idx) && t(idx-1) < 1 && t(idx+1) > 1);
      end
      assert (numel (t) == numel (mesh) && max (abs (t-mesh(:))) < 1e-9);
      assert (max (abs (out.yout(:,1)-area(:))) < 1e-9);
      assert (max (abs (out.yout(:,2)-signal)) < 1e-9);
      if octave
        fast = sim (name,'SimulationMode','accelerator');
        assert (fast.SimulationMetadata.Accelerated && strcmp (fast.result.compiled_mesh,'ode45'));
        assert (isequal (fast.tout,t) && max (abs (fast.yout(:)-out.yout(:))) < 1e-9);
      end
    end
  end
  disp ('Adaptive workspace endings passed (10 traces)');
end

function finish_test (name,octave,previous,saved)
  close_system (name,0);
  if isempty (saved), evalin ('base','clear ob_mesh_data');
  else, assignin ('base','ob_mesh_data',saved{1}); end
  if octave, ob_simulink ('compatibility',previous); end
end
