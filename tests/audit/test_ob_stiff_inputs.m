function test_ob_stiff_inputs ()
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
  if evalin ('base','exist(''ob_stiff_gate'',''var'')')
    saved = {evalin('base','ob_stiff_gate')};
  end
  name = 'ob_stiff_inputs';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name,saved,octave,previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[name '/' id],varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/From Workspace','X','VariableName','ob_stiff_gate', ...
       'SampleTime','0','Interpolate','off','OutputAfterFinalValue','Holding final value');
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
  set_param (name,'StopTime','2','MaxStep','.31','Solver','ode15s','SaveFormat','Array');
  if ~octave, set_param (name,'SolverType','Variable-step','SaveOutput','on','ReturnWorkspaceOutputs','on'); end
  % t + X changes sign at both jumps, then crosses smoothly at 1.25.
  assignin ('base','ob_stiff_gate',[0 -1;.375 -.25;.625 -1.25;2 -1.25]);
  check_trace (name,[.375 .625 1.25]);
  % The state crosses at .4 and a new sample reverses it at .43.
  % Resolve the short excursion independently with a fine reference.
  if ~octave, set_param (name,'MaxStep','.01'); end
  assignin ('base','ob_stiff_gate',[0 -.4;.43 -1.25;2 -1.25]);
  check_trace (name,[.4 .43 1.25]);
  if ~octave, set_param (name,'MaxStep','.31'); end
  set_param ([name '/X'],'OutputAfterFinalValue','Setting to zero');
  assignin ('base','ob_stiff_gate',[0 -1.25;.625 -1.25]);
  check_trace (name,.625);
  % A held signal changes at the next sample, never halfway between.
  delete_line (name,'Guard/1','Body/Trigger');
  wire ('X/1','Body/Trigger');
  set_param ([name '/X'],'OutputAfterFinalValue','Holding final value');
  assignin ('base','ob_stiff_gate',[0 -1;.375 1;.625 -1;1.25 1]);
  check_trace (name,[.375 .625 1.25]);
  set_param ([name '/Body/Trigger'],'TriggerType','rising');
  check_trace (name,[.375 1.25]);
  set_param ([name '/Body/Trigger'],'TriggerType','falling');
  check_trace (name,.625);
  % The short low interval must rearm a rising-only trigger. At .4
  % the last of the repeated rows supplies the new held value.
  if ~octave, set_param (name,'MaxStep','.005'); end
  set_param ([name '/Body/Trigger'],'TriggerType','rising');
  assignin ('base','ob_stiff_gate',[0 -1;.375 1;.4 1;.4 -1;.425 1;2 1]);
  check_trace (name,[.375 .425]);
  set_param ([name '/X'],'Interpolate','on');
  set_param ([name '/Body/Trigger'],'TriggerType','either');
  set_param (name,'MaxStep','.31');
  assignin ('base','ob_stiff_gate',[0 -1;.75 1;1.75 -1;2 -1]);
  check_trace (name,[.375 1.25]);
  assignin ('base','ob_stiff_gate',[0 -1;.375 0;.625 0;1 1;2 1]);
  check_trace (name,[.375 .625]);
  disp ('Stiff workspace controls passed');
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
  if isempty (saved), evalin ('base','clear ob_stiff_gate');
  else, assignin ('base','ob_stiff_gate',saved{1}); end
  if octave, ob_simulink ('compatibility',previous); end
end
