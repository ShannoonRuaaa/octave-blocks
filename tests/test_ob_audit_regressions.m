function test_ob_audit_regressions ()
  cleanup = ob_test_setup ();
  B = @(type, value) struct ('type', type, 'name', type, 'value', value, 'x', .5, 'y', .5);
  m.blocks = [B('Step', [.3 0 1]), B('Integrator', 0), B('Scope', [])];
  m.edges = [1 2; 2 3];
  t = 0:.1:1;
  for source = 1:2
    if (source == 2)
      m.blocks(1) = B('Inport', 1);
      m.inputs = {ob_input_signal([0 .3], [0; 1])};
    endif
    r = ob_run (m, t, struct ('solver','ode15s'));
    assert (ob_scope_data (r, 3)', max (0, t-.3), 1e-7);
  endfor
  r = ob_run (ob_algebraic_example (), 0:.05:5, struct ('solver','ode15s'));
  assert (r.t(end), 5);
  disp ('IDA Step, input and algebraic grids passed');

  m = rmfield (m, 'inputs');
  m.blocks(1) = B('Step', [.5 0 1]);
  for endpoint = [false true]
    m.step_endpoint = endpoint;
    for solver = {'rk4', 'ode45'}
      opt = struct ('solver', solver{1});
      ref = ob_run (m, [0 .5 1], opt);
      opt.accelerate = 'octave';
      [fast, info] = ob_run (m, [0 .5 1], opt);
      assert (strcmp (info.mode, 'octave'), info.reason);
      assert (fast.values, ref.values);
    endfor
  endfor
  disp ('Generated Step endpoints passed');

  m.blocks = [B('Integrator', 1), B('Gain', -1), B('Scope', [])];
  m.edges = [1 2; 2 1; 1 3];
  opt = struct ('maxstep', .1);
  ref = ob_run (m, [0 1], opt);
  assert (ref.integration_steps, 10);
  for mode = {'octave', true, 'engine', false}
    opt.accelerate = mode{1};
    opt.zero_crossings = isequal (mode{1}, false);
    [fast, info] = ob_run (m, [0 1], opt);
    if (ischar (mode{1})), assert (strcmp (info.mode, mode{1})); endif
    assert (fast.integration_steps, ref.integration_steps);
    assert (ob_scope_data (fast, 3), ob_scope_data (ref, 3), 1e-14);
  endfor
  disp ('Bounded RK4 passed');

  child.blocks = [B('Step', [.33 0 1]), B('Outport', 1)];
  child.edges = [1 2];
  child.execution.mode = 'enabled';
  m.blocks(4:5) = [B('Constant', 1), B('Subsystem', child)];
  m.edges(end+1,:) = [4 5];
  ref = ob_run (m, 0:.5:1);
  fast = ob_run (m, 0:.5:1, struct ('accelerate', true));
  assert (ref.integration_steps, 3);
  assert (ob_scope_data (fast, 3), ob_scope_data (ref, 3), 1e-14);
  disp ('Conditional Step boundaries passed');

  child.blocks = [B('Inport',1), B('Unit Delay',-2), B('Sum',[]), B('Outport',1)];
  child.edges = [1 2; 1 3; 2 3; 3 4];
  child.sample_times = [0 0; .25 0; 0 0; 0 0];
  child.execution.initial_outputs = {-9};
  m.blocks = [B('Constant',5), B('Step',[.375 0 1]), B('Subsystem',child), B('Scope',[])];
  m.edges = [1 3; 2 3; 3 4];
  m.sample_times = [0 0; 0 0; .125 0; 0 0];
  wrap.blocks = [B('Constant',5), B('Outport',1)]; wrap.edges = [1 2];
  for version = 1:3
    if (version == 2), m.blocks(1) = B('Subsystem', wrap); endif
    if (version == 3)
      m.blocks(1) = B('Constant',5); m.blocks(5) = B('Gain',1);
      m.edges(1,1) = 5; m.edges(end+1,:) = [1 5]; m.sample_times(5,:) = [0 0];
    endif
    for mode = [false true]
      r = ob_run (m, 0:.125:1, struct ('accelerate', mode));
      assert (ob_scope_data (r,4)', [-9 -9 -9 -9 3 3 10 10 10]);
    endfor
  endfor
  disp ('Constant propagation passed');

  cases = ob_engine_cases ('stage2');
  for name = {'input_repeat_ode45','delay_repeat_input_rk4'}
    c = cases(strcmp ({cases.name}, name{1}));
    assert (numel (c), 1);
    ref = ob_run (c.model, c.t, c.options);
    for mode = {true,'engine'}
      opt = c.options; opt.accelerate = mode{1};
      fast = ob_run (c.model, c.t, opt);
      assert (fast.integration_steps, ref.integration_steps);
      assert (fast.values, ref.values, 1e-11);
    endfor
  endfor
  disp ('Repeat input boundaries passed');
  test_callbacks (B);
endfunction

function test_callbacks (B)
  m.blocks = [B('Time',[]), B('Function',[]), B('Scope',[])];
  m.blocks(2).name = 'ob_audit_callback';
  m.edges = [1 2; 2 3];
  unwind_protect
    for mode = {true,'engine'}
      ob_audit_callback (0, m, mode{1});
      options = struct ('accelerate',mode{1});
      r = ob_run (m, [0 .5 .75], options);
      assert (ob_scope_data (r,3)', [0 1 .75]);
      caught = false;
      try
        ob_run (m, [0 1], options);
      catch err
        assert (err.identifier, 'octave_blocks:accelerate_runtime');
        assert (! isempty (strfind (err.message, 'first invocation failed')));
        caught = true;
      end_try_catch
      assert (caught && ob_audit_callback () == 1);
    endfor
  unwind_protect_cleanup
    clear ob_audit_callback;
  end_unwind_protect
  disp ('Reentrant and failing user Functions passed');
endfunction
