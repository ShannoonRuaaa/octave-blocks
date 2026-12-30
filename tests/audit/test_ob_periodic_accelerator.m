function test_ob_periodic_accelerator ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  name = 'ob_periodic_accelerator';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name,previous));
  add = @(lib,id,varargin) add_block (['simulink/' lib],[name '/' id],varargin{:});
  wire = @(a,b) add_line (name,a,b);
  add ('Sources/Clock','Time');
  add ('Discrete/Zero-Order Hold','Sample','SampleTime','.125');
  add ('Discrete/Unit Delay','Memory','SampleTime','.25','InitialCondition','-1');
  add ('Math Operations/Sum','Sum','Inputs','++');
  add ('Continuous/Integrator','Area');
  add ('Sinks/Out1','X'); add ('Sinks/Out1','Y'); add ('Sinks/Out1','Z');
  wire ('Time/1','Sample/1'); wire ('Time/1','Memory/1');
  wire ('Sample/1','Sum/1'); wire ('Memory/1','Sum/2');
  wire ('Sum/1','Area/1'); wire ('Area/1','X/1');
  wire ('Sample/1','Y/1'); wire ('Memory/1','Z/1');
  set_param (name,'StopTime','1.07','Solver','ode15s','MaxStep','.08','SaveFormat','Array');
  for rate = {[.125 .25],[.1 .3]}
    p = rate{1};
    set_param ([name '/Sample'],'SampleTime',num2str(p(1)));
    set_param ([name '/Memory'],'SampleTime',num2str(p(2)));
    ref = sim (name);
    for mode = {'accelerator','rapid-accelerator'}
      out = sim (name,'SimulationMode',mode{1});
      assert (out.SimulationMetadata.Accelerated);
      assert (isequal (ref.tout,out.tout) && isequal (ref.yout,out.yout));
      check (out.tout(:),out.yout,p,0);
    endfor
  endfor
  set_param ([name '/Sample'],'SampleTime','[.125 .0625]');
  set_param ([name '/Memory'],'SampleTime','.25');
  model = ob_simulink ('get_model',name);
  opt = struct ('solver','ode15s','maxstep',.08);
  r = ob_accelerate (model,[0 1.07],opt,8,true);
  ids = find (strcmp ({model.blocks.type},'Outport'));
  check (r.t,cell2mat (r.values(:,ids)),[.125 .25],.0625);
  assert (isequal (r.sample_hits{2},.0625:.125:1.07));
  assert (isequal (r.sample_hits{3},0:.25:1.07));
  set_param ([name '/Sample'],'SampleTime','.125');
  add ('Discrete/Discrete-Time Integrator','Counter','SampleTime','.25','InitialCondition','1');
  add ('Sinks/Out1','Count');
  wire ('Time/1','Counter/1'); wire ('Counter/1','Count/1');
  ref = sim (name);
  out = sim (name,'SimulationMode','accelerator');
  assert (out.SimulationMetadata.Accelerated);
  assert (isequal (ref.tout,out.tout) && isequal (ref.yout,out.yout));
  assert (out.yout(end,4)==1.375);
  disp ('Periodic IDA accelerator checks passed');
endfunction

function check (t,y,p,offset)
  assert (all (diff(t)>0) && t(1)==0 && t(end)==1.07);
  expected = zeros (size (y));
  for j = 1:2
    hits = (offset*(j==1)):p(j):t(end);
    levels = hits;
    if (j==2), levels = [-1 hits(1:end-1)]; endif
    for k = 1:numel (hits)
      expected(t>=hits(k)-1e-13,j+1) = levels(k);
      expected(:,1) += levels(k)*min (p(j),max (0,t-hits(k)));
    endfor
  endfor
  assert (max (abs (expected(:)-y(:))) < 1e-9);
endfunction

function finish_test (name,previous)
  close_system (name,0);
  ob_simulink ('compatibility',previous);
endfunction
