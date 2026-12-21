function test_ob_codegen_audit ()
  cleanup = ob_test_setup ();
  B = @(type, value) struct ('type', type, 'name', type, 'value', value, 'x', .5, 'y', .5);
  m.blocks = [B('Integrator',1), B('Gain',-1), B('Scope',[])];
  m.edges = [1 2; 2 1; 1 3];
  opt = struct ('maxstep', .1);
  ref = ob_run (m, [0 1], opt);
  assert (ref.integration_steps, 10);
  opt.accelerate = true;
  fast = ob_run (m,[0 1],opt);
  assert (fast.integration_steps, ref.integration_steps);
  assert (ob_scope_data (fast, 3), ob_scope_data (ref, 3), 1e-14);
  child.blocks = [B('Step', [.33 0 1]), B('Outport', 1)];
  child.edges = [1 2];
  child.execution.mode = 'enabled';
  m.blocks(4:5) = [B('Constant', 1), B('Subsystem', child)];
  m.edges(end+1,:) = [4 5];
  ref = ob_run (m, 0:.5:1);
  fast = ob_run (m, 0:.5:1, struct ('accelerate', true));
  assert (ref.integration_steps, 3);
  assert (ob_scope_data (fast, 3), ob_scope_data (ref, 3), 1e-14);
  opt = struct ('maxstep',.125);
  ref = ob_run (m, [0 1], opt);
  opt.accelerate = true;
  fast = ob_run (m, [0 1], opt);
  assert (ref.integration_steps, 9);
  assert (fast.integration_steps, ref.integration_steps);
  assert (ob_scope_data (fast,3), ob_scope_data (ref,3), 1e-14);
  % The gate enables its sole continuous state only between .2 and .7.
  [gate, opts] = ob_continuous_control_example ();
  for solver = {'rk4', 'ode45'}
    opts.solver = solver{1};
    opts.accelerate = false;
    slow = ob_run (gate, 0:.1:2, opts);
    opts.accelerate = true;
    compiled = ob_run (gate, 0:.1:2, opts);
    if (strcmp (solver{1}, 'rk4')), assert (slow.integration_steps, 5); endif
    assert (compiled.integration_steps, slow.integration_steps);
    assert (ob_scope_data (compiled, 6), ob_scope_data (slow, 6), 1e-10);
  endfor
  file = [tempname() '.c'];
  unwind_protect
    build = struct ('standalone', false, 'count_steps', true);
    ob_codegen (m, file, [0 1 .5], struct (), build);
    text = fileread (file);
    assert (isempty (strfind (text, 'int main(')));
    assert (! isempty (strfind (text, 'double integration_steps;')));
    build.capacity_scale = 2;
    try
      ob_codegen (m, file, [0 1 .5], struct (), build);
      error ('unexpected success');
    catch err
      assert (err.identifier, 'ob_codegen:InvalidOption');
    end_try_catch
  unwind_protect_cleanup
    if (exist (file, 'file')), unlink (file); endif
  end_unwind_protect
  disp ('Conditional Step boundaries and build options passed');

  large.blocks = [B('Constant',ones(200)), B('Gain',2), B('Scope',[])];
  large.edges = [1 2; 2 3];
  [r, info] = ob_accelerate (large, [0 1]);
  assert (r.flat_values{end,2}, 2*ones(200));
  assert (!isempty (strfind (fileread (info.source), 'return OB_NO_MEMORY')));
  test_callbacks (B);
endfunction

function test_callbacks (B)
  m.blocks = [B('Time',[]), B('Function',[]), B('Scope',[])];
  m.blocks(2).name = 'ob_audit_callback';
  m.edges = [1 2; 2 3];
  unwind_protect
    for mode = {true}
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
