function test_ob_stiff_input_clocks ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  name = 'ob_stiff_input_clocks';
  new_system (name);
  saved = {};
  if (evalin ('base','exist(''ob_ida_drive'',''var'')'))
    saved = {evalin('base','ob_ida_drive')};
  endif
  cleanup = onCleanup (@() finish_test (name,previous,saved));
  data = [0 2; .133 -2; .25 3; .371 8; .5 1; .713 5; .75 -1; 1 0];
  assignin ('base','ob_ida_drive',data);
  add = @(lib,id,varargin) add_block (['simulink/' lib],[name '/' id],varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/From Workspace','Drive','VariableName','ob_ida_drive', ...
       'Interpolate','on','SampleTime','.25','OutputAfterFinalValue','Holding final value');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','X'); add ('Sinks/Out1','U');
  wire ('Drive/1','Area/1'); wire ('Area/1','X/1'); wire ('Drive/1','U/1');
  set_param (name,'StopTime','1','MaxStep','.08','Solver','ode15s','SaveFormat','Array');
  for mixed = [false true]
    if (mixed)
      % A separate continuous port must still restart at its own knots.
      add ('Sources/From Workspace','Continuous','VariableName','[0 1; .3125 2; 1 4]', ...
           'Interpolate','on','SampleTime','0','OutputAfterFinalValue','Holding final value');
      add ('Continuous/Integrator','Other');
      add ('Sinks/Out1','Y');
      wire ('Continuous/1','Other/1'); wire ('Other/1','Y/1');
    endif
    ref = sim (name);
    for mode = {'accelerator','rapid-accelerator'}
      out = sim (name,'SimulationMode',mode{1});
      assert (strcmp (out.result.compiled_mesh,'ode15s'));
      assert (isequal (ref.tout,out.tout) && isequal (ref.yout,out.yout));
      assert (ref.SimulationMetadata.IntegrationSteps==out.SimulationMetadata.IntegrationSteps);
      t = out.tout(:);
      assert (! any (ismember ([.133 .371 .713],t)));
      if (mixed), assert (any (t==.3125)); endif
      exact = 2*t + max (0,t-.25) - 2*max (0,t-.5) - 2*max (0,t-.75);
      assert (max (abs (out.yout(:,1)-exact)) < 1e-9);
    endfor
  endfor
  % A hold on one branch must not hide the direct path from that port.
  add ('Discrete/Zero-Order Hold','Hold','SampleTime','.25');
  add ('Sinks/Out1','Held');
  wire ('Continuous/1','Hold/1'); wire ('Hold/1','Held/1');
  ref = sim (name);
  out = sim (name,'SimulationMode','accelerator');
  assert (strcmp (out.result.compiled_mesh,'ode15s') && any (out.tout==.3125));
  assert (isequal (ref.tout,out.tout) && isequal (ref.yout,out.yout));
  disp ('Stiff input clock checks passed');
endfunction

function finish_test (name,previous,saved)
  close_system (name,0);
  ob_simulink ('compatibility',previous);
  if (isempty (saved)), evalin ('base','clear ob_ida_drive');
  else assignin ('base','ob_ida_drive',saved{1}); endif
endfunction
