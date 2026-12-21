function test_ob_patch_builders ()
  cleanup = ob_test_setup ();
  B = @(type, value) struct ('type', type, 'name', type, 'value', value, 'x', .5, 'y', .5);
  [scaled, transposed, energy] = ob_demo_multi_function ([1 2 3; 4 5 6]);
  assert (scaled, [2 4 6; 8 10 12]);
  assert (transposed, [1 4; 2 5; 3 6]);
  assert (energy, 91);
  m.blocks = [B('Time',[]), B('Subsystem',[]), B('Scope',[])];
  m.edges = [1 2; 2 3];
  for kind = {'clip','linear'}
    m.blocks(2).value = ob_lookup_table_1d ([0 1 2], [1e16 1 2], kind{1});
    r = ob_run (m, [0 1 1.5 2 3]);
    assert (ob_scope_data (r,3)', [1e16 1 1.5 2 2+strcmp(kind{1},'linear')]);
  endfor
  m.blocks(2).value = ob_lookup_table_1d ([0 1 2], [0 1e308 1], 'clip');
  assert (ob_scope_data (ob_run (m, [0 1 2 3]),3)', [0 1e308 1 1]);
  m.blocks(1) = B('Inport',1);
  m.inputs = {ob_input_signal(0:3,[1;0;-1;0])};
  m.blocks(2).value = ob_relay (1,-1,1,0,1);
  assert (ob_scope_data (ob_run (m, 0:3),3)', [1 1 0 0]);

  opts = struct ('domain','discrete','Ts',.05,'limits',[-1 1],'Kb',1);
  m = rmfield (m,'inputs');
  m.blocks(1) = B('Constant', .1);
  m.blocks(2).value = ob_pid_controller (2, 1, .1, 20, opts);
  y = ob_scope_data (ob_run (m, 0:.05:3), 3);
  assert (all (isfinite (y)) && all (y > 0) && all (y < 1));
  assert (diff (y(end-10:end)), .005 * ones (10,1), 1e-12);

  limit = struct ('initial', .999999, 'lower', 0, 'upper', 1, 'reset', 'none');
  m = struct ();
  m.blocks = [B('Limited Integrator',limit), B('Gain',-1), B('Outport',1)];
  m.edges = [1 2; 2 1; 1 3];
  for method = {'central','v5'}
    sys = ob_linearize (m, 'Method',method{1});
    assert (sys.A,-1,1e-9); assert (sys.C,1,1e-9);
  endfor
  assert (size (ob_edges (struct ('edges', []))), [0 4]);
endfunction
