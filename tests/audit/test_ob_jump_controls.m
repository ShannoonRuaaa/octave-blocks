function test_ob_jump_controls ()
  octave = exist ('OCTAVE_VERSION','builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility','R2026b');
  else
    load_system ('simulink');
  end
  saved = {};
  if evalin ('base','exist(''ob_jump_guard'',''var'')')
    saved = {evalin('base','ob_jump_guard')};
  end
  name = 'ob_jump_controls';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name,saved,octave,previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[name '/' id],varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/From Workspace','X','VariableName','ob_jump_guard', ...
       'SampleTime','0','Interpolate','on','OutputAfterFinalValue','Holding final value');
  add ('Sources/Clock','Time');
  add ('Sources/Constant','One','Value','1');
  add ('Continuous/Integrator','State');
  add ('Math Operations/Sum','Guard','Inputs','++');
  add ('Ports & Subsystems/Triggered Subsystem','Body');
  set_param ([name '/Body/Trigger'],'TriggerType','either');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('One/1','State/1'); wire ('State/1','Guard/1'); wire ('X/1','Guard/2');
  wire ('Guard/1','Body/Trigger'); wire ('Time/1','Body/1');
  wire ('Body/1','Y/1'); wire ('Body/1','Area/1'); wire ('Area/1','Z/1');
  set_param (name,'StopTime','2','MaxStep','.31','Solver','ode45','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  % t + X changes sign at both jumps, then crosses smoothly at 1.25.
  assignin ('base','ob_jump_guard',[0 -1;.375 -1;.375 -.25;.625 -.25;.625 -1.25;2 -1.25]);
  check_trace (name,[.375 .625 1.25]);
  set_param ([name '/X'],'OutputAfterFinalValue','Setting to zero');
  assignin ('base','ob_jump_guard',[0 -1.25;.625 -1.25]);
  check_trace (name,.625);
  % Direct controls use the precomputed linear roots and the same jumps.
  delete_line (name,'Guard/1','Body/Trigger');
  wire ('X/1','Body/Trigger');
  set_param ([name '/X'],'OutputAfterFinalValue','Holding final value');
  assignin ('base','ob_jump_guard',[0 -1;.375 -1;.375 1;.625 1;.625 -1;1.875 1]);
  check_trace (name,[.375 .625 1.25]);
  disp ('Workspace jump controls passed');
end

function check_trace (name,hits)
  out = sim (name);
  t = out.tout(:); y = out.yout(:,1);
  idx = find (abs (diff (y)) > 1e-8)+1;
  assert (numel (idx) == numel (hits));
  assert (max (abs (t(idx)-hits(:))) < 1e-8);
  assert (max (abs (y(idx)-hits(:))) < 1e-8);
  area = zeros (size (t)); stops = [hits 2];
  for j = 1:numel (hits)
    area = area + hits(j)*max (0,min (t,stops(j+1))-hits(j));
  end
  assert (max (abs (out.yout(:,2)-area)) < 1e-8);
end

function finish_test (name,saved,octave,previous)
  close_system (name,0);
  if isempty (saved), evalin ('base','clear ob_jump_guard');
  else, assignin ('base','ob_jump_guard',saved{1}); end
  if octave, ob_simulink ('compatibility',previous); end
end
