function test_ob_workspace_jumps ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_workspace_jumps';
  new_system (name);
  saved = {};
  if evalin ('base','exist(''ob_jump_input'',''var'')')
    saved = {evalin('base','ob_jump_input')};
  end
  cleanup = onCleanup (@() finish_test (name, octave, previous, saved));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name,a,b);
  data = [0 2; .5 2; .5 4; 1.125 4; 1.125 -1; 2 -1];
  assignin ('base','ob_jump_input',data);
  add ('Sources/From Workspace','Input','VariableName','ob_jump_input', ...
       'OutputAfterFinalValue','Holding final value','SampleTime','.5');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('Input/1','Area/1'); wire ('Area/1','Y/1'); wire ('Input/1','Z/1');
  set_param (name,'StopTime','2','MaxStep','.3','Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  h = .8*(1e-3)^.2*1e-3/2;
  start = [0 cumsum(h*5.^(0:4))];
  start(end+1) = start(end)+.3;
  for rate = {'.5','[.5 .125]','0'}
    for interp = {'off','on'}
      set_param ([name '/Input'],'SampleTime',rate{1},'Interpolate',interp{1});
      out = sim (name);
      t = out.tout(:);
      if strcmp (rate{1},'.5')
        mesh = [start .5 .8 1 1.3 1.5 1.8 2];
        expected = 2 + 2*(t >= .5) - 5*(t >= 1.5);
      elseif strcmp (rate{1},'[.5 .125]')
        mesh = [0 .125 .425 .625 .925 1.125 1.425 1.625 1.925 2];
        expected = 2*(t >= .125) + 2*(t >= .625) - 5*(t >= 1.125);
      else
        expected = 2 + 2*(t >= .5) - 5*(t >= 1.125);
        if strcmp (interp{1},'on')
          mesh = [start .5 .5 .5 .8 1.1 1.125 1.125 1.125 1.425 1.725 2];
          check_jump (t,.5); check_jump (t,1.125);
        else
          % No jump location with interpolation off. R2026b stage samples
          % can miss a discontinuity and deviate from the exact integral.
          mesh = [start .613520010982 .848568689843 1.00902282621 ...
                  1.16947696258 1.3060065629 1.6060065629 1.9060065629 2];
          assert (abs (out.yout(end,1)-2.46767199577966) < 1e-9);
        end
      end
      check_mesh (t,mesh);
      assert (isequal (out.yout(:,2),expected));
      if ~strcmp (rate{1},'0') || strcmp (interp{1},'on')
        area = [0; cumsum(diff(t).*expected(1:end-1))];
        assert (max (abs (out.yout(:,1)-area)) < 1e-10);
      end
      if octave
        fast = sim (name,'SimulationMode','accelerator');
        assert (fast.SimulationMetadata.Accelerated && strcmp (fast.result.compiled_mesh,'ode45'));
        assert (isequal (fast.tout,t) && max (abs (fast.yout(:)-out.yout(:))) < 1e-9);
      end
    end
  end
  add ('Discrete/Zero-Order Hold','Held','SampleTime','.5');
  add ('Sinks/Out1','W');
  wire ('Input/1','Held/1'); wire ('Held/1','W/1');
  % R2026b output times after a jump coincident with the first hold hit.
  periods = [.5 .6 .75 .8 1];
  tails = {[.62152866788 .743057335759 1 1.3 1.5 1.8 2], ...
           [.82152866788 1.04305733576 1.2 1.5 1.8 2], ...
           [.82152866788 .893057335759 1.03611467152 1.32222934304 1.5 1.8 2], ...
           [.92152866788 1.04305733576 1.28611467152 1.58611467152 1.6 1.66942664241 1.96942664241 2], ...
           [1.02152866788 1.04305733576 1.08611467152 1.17222934304 1.34445868607 1.64445868607 1.94445868607 2]};
  for k = 1:numel (periods)
    jump = periods(k);
    assignin ('base','ob_jump_input',[0 2; jump 2; jump 4; 2 4]);
    set_param ([name '/Held'],'SampleTime',num2str (jump));
    out = sim (name);
    t = out.tout(:);
    check_mesh (t,[start (start(end)+.3):.3:jump jump jump jump tails{k}]);
    check_jump (t,jump);
    assert (max (abs (out.yout(:,1)-2*t-2*max (0,t-jump))) < 1e-10);
    assert (isequal (out.yout(:,2),2+2*(t >= jump)));
    assert (isequal (out.yout(:,3),out.yout(:,2)));
    if octave
      fast = sim (name,'SimulationMode','accelerator');
      assert (fast.SimulationMetadata.Accelerated && strcmp (fast.result.compiled_mesh,'ode45'));
      assert (isequal (fast.tout,t) && max (abs (fast.yout(:)-out.yout(:))) < 1e-9);
    end
  end
  assignin ('base','ob_jump_input',[0 2; .5 3; .5 4; 1.125 5; 1.125 -1; 2 1]);
  set_param ([name '/Held'],'SampleTime','.5');
  out = sim (name);
  t = out.tout(:);
  check_jump (t,.5); check_jump (t,1.125);
  x = max (0,t-.5); z = max (0,t-1.125);
  area = 2*t + t.^2 + x - .2*x.^2 - 6*z + (1/.875-.8)*z.^2;
  assert (max (abs (out.yout(:,1)-area)) < 1e-10);
  assert (abs (out.yout(t == 1.125,3)-4.8) < 1e-12);
  % The third tick can round to either side of the input jump.
  for j = [.9 .3]
    assignin ('base','ob_jump_input',[0 2; j 2; j 4; 2 4]);
    set_param ([name '/Held'],'SampleTime',num2str (j/3));
    out = sim (name);
    idx = find (abs (out.tout-j) < 1e-6);
    assert (numel (idx) == 2 && out.tout(idx(1)) < j && out.tout(idx(2)) > j);
    assert (isequal (out.yout(idx,2),[2;4]));
    assert (out.yout(idx(2),3) == 2+2*(j == .3));
    if octave
      fast = sim (name,'SimulationMode','accelerator');
      assert (fast.SimulationMetadata.Accelerated && strcmp (fast.result.compiled_mesh,'ode45'));
      assert (isequal (fast.tout,out.tout) && max (abs (fast.yout(:)-out.yout(:))) < 1e-9);
    end
  end
  assignin ('base','ob_jump_input',[0 2; .5 3; .5 4; 1.125 5; 1.125 -1; 2 1]);
  set_param ([name '/Held'],'SampleTime','.5');
  delete_line (name,'Input/1','Area/1'); delete_line (name,'Input/1','Z/1');
  delete_line (name,'Input/1','Held/1'); delete_block ([name '/Input']);
  add ('Sources/In1','Input');
  wire ('Input/1','Area/1'); wire ('Input/1','Z/1'); wire ('Input/1','Held/1');
  set_param (name,'LoadExternalInput','on','ExternalInput','ob_jump_input');
  out = sim (name);
  check_mesh (out.tout(:),[start .466720788340334 .5 .531254380816587 .687526284899521 ...
      .987526284899521 1 1.0623685755024 1.3623685755024 1.5 1.8 2]);
  assert (out.yout(out.tout == .5,2) == 4);
  disp ('Repeated workspace times passed');
end

function check_jump (t,jump)
  k = find (t == jump);
  assert (isscalar (k) && t(k-1) < jump && t(k+1) > jump);
  assert (max (abs (t(k-1:k+1)-jump)) <= 64*eps (jump));
end

function check_mesh (t,mesh)
  assert (all (diff (t) > 0) && numel (t) == numel (mesh));
  assert (max (abs (t-mesh(:))) < 1e-9);
end

function finish_test (name, octave, previous, saved)
  close_system (name,0);
  if isempty (saved), evalin ('base','clear ob_jump_input');
  else, assignin ('base','ob_jump_input',saved{1}); end
  if octave, ob_simulink ('compatibility',previous); end
end
