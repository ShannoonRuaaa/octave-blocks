function test_ob_solver_dispatch ()
  m = ob_example ();
  m.blocks(1).type = 'Integrator'; m.blocks(1).value = 1;
  m.blocks(2).value = -1;
  m.edges = [1 2; 2 1; 1 3];
  t = 0:.2:1;
  % Simulink R2026b, x' = -x, x(0) = 1. Variable step uses MaxStep .2.
  reference = [.32768000000000003 .37073984319999986 .36773548430569447 ...
               .36787948667802495 .36787943473197598];
  names = {'ode1','ode2','ode3','ode5','ode23'};
  for k = 1:numel (names)
    opt = struct ('solver',names{k},'reltol',1e-8,'abstol',1e-10);
    r = ob_run (m,t,opt);
    tol = 1e-14;
    if (k == 5), tol = 1e-8; endif
    assert (abs (r.values{end,3}-reference(k)) < tol);
    opt.accelerate = 'octave';
    interpreted = ob_run (m,t,opt);
    assert (isequal (interpreted.values,r.values) && strcmp (interpreted.solver,names{k}));
    opt.accelerate = 'engine';
    rejected (@() ob_accelerate (m,t,opt),'octave_blocks:accelerate_unsupported');
    opt.accelerate = true;
    if (k == 5)
      c = ob_accelerate (m,t,opt);
      assert (strcmp (c.solver,'ode23') && c.integration_steps == r.integration_steps);
      assert (max (abs (cell2mat (c.values(:,3))-cell2mat (r.values(:,3)))) < 1e-12);
    else
      rejected (@() ob_codegen (m,[tempname() '.c'],[0 1 .2],opt),'ob_codegen:Unsupported');
      rejected (@() ob_accelerate (m,t,opt),'octave_blocks:accelerate_unsupported');
      opt.accelerate = 'auto';
      fallback = ob_run (m,t,opt);
      assert (isequal (fallback.values,r.values) && strcmp (fallback.solver,names{k}));
    endif
  endfor
  disp ('Solver dispatch checks passed');
endfunction

function rejected (callback,id)
  try
    callback ();
  catch err
    assert (strcmp (err.identifier,id),'Unexpected failure: %s',err.message);
    return;
  end_try_catch
  error ('Expected %s',id);
endfunction
