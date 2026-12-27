function test_ob_compiled_delay_mesh ()
  ob_simulink_setup ();
  previous = ob_simulink ('compatibility');
  ob_simulink ('compatibility','R2026b');
  name = 'ob_compiled_delay';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, previous));
  add_block ('simulink/Continuous/Integrator',[name '/X'],'InitialCondition','1');
  add_block ('simulink/Continuous/Transport Delay',[name '/D'],'InitialOutput','1');
  add_block ('simulink/Math Operations/Gain',[name '/G'],'Gain','-1');
  add_block ('simulink/Sinks/Out1',[name '/Y']);
  add_block ('simulink/Sinks/Out1',[name '/History']);
  add_line (name,'X/1','D/1');
  add_line (name,'D/1','G/1');
  add_line (name,'G/1','X/1');
  add_line (name,'X/1','Y/1');
  add_line (name,'D/1','History/1');
  set_param (name,'StopTime','1','MaxStep','.1','AbsTol','1e-8','SaveFormat','Array');
  % Same R2026b references as the interpreted ode23 and ode45 delay audits.
  cases = {'ode23','.2','1e-4',13,.284759223630957;
           'ode45','.23','1e-6',14,.270290166280584};
  for k = 1:rows (cases)
    set_param (name,'Solver',cases{k,1},'RelTol',cases{k,3});
    set_param ([name '/D'],'DelayTime',cases{k,2});
    ref = sim (name);
    out = sim (name,'SimulationMode','accelerator');
    assert (out.SimulationMetadata.Accelerated && strcmp (out.result.compiled_mesh,cases{k,1}));
    assert (numel (out.tout), cases{k,4});
    assert (out.SimulationMetadata.IntegrationSteps, cases{k,4}-1);
    assert (out.tout, ref.tout, 2e-12);
    assert (out.yout, ref.yout, 2e-12);
    assert (out.yout(end,1), cases{k,5}, 2e-12);
  endfor

  % A small bound fills the first history allocation. Rerunning with a
  % larger buffer must discard all partially logged rows.
  model = ob_example ();
  model.blocks(1).type = 'Integrator';
  model.blocks(1).value = [1;-2];
  model.blocks(2).value = -1;
  model.blocks(4) = model.blocks(1);
  model.blocks(4).type = 'Transport Delay';
  model.blocks(4).name = 'History';
  model.blocks(4).value = struct ('delay',.2,'initial',[1;-2]);
  model.edges = [1 4;4 2;2 1;1 3];
  opt = struct ('solver','ode23','maxstep',.003,'reltol',1e-4,'abstol',1e-8);
  [r,info] = ob_accelerate (model,[0 2],opt,8,true);
  assert (info.capacity_retries > 0 && all (diff (r.t)>0));
  assert (numel (r.t), r.integration_steps+1);
  assert (r.t(end), 2);
  for id = [1 4]
    values = horzcat (r.values{:,id});
    assert (values(2,:), -2*values(1,:), 1e-12);
  endfor
  model.blocks(4).value.initial = [0;0];
  try
    ob_accelerate (model,[0 1],opt,8,true);
    error ('Unexpected acceptance of discontinuous history');
  catch err
    assert (strcmp (err.identifier,'octave_blocks:accelerate_unsupported'),err.message);
  end_try_catch
  disp ('Compiled adaptive delay history, capacity retries and vector states passed');
endfunction

function finish_test (name, previous)
  close_system (name,0);
  ob_simulink ('compatibility',previous);
endfunction
