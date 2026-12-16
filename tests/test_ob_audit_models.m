function test_ob_audit_models ()
  cleanup = ob_test_setup ();
  B = @(type, value) struct ('type', type, 'name', type, 'value', value, 'x', .5, 'y', .5);
  [scaled, transposed, energy] = ob_demo_multi_function ([1 2 3; 4 5 6]);
  assert (scaled, [2 4 6; 8 10 12]);
  assert (transposed, [1 4; 2 5; 3 6]);
  assert (energy, 91);
  assert (ob_edges (struct ('edges', [])), zeros (0,4));
  assert (ob_time_grid (1,1,.1), 1);
  assert (ob_time_grid (0,.1*3,.1), [0 .1 .2 .1*3]);
  assert (eval (ob_value_text ([pi, 2*pi, eps])), [pi, 2*pi, eps]);
  child.blocks = [B('Inport',1), B('Outport',1)];
  child.edges = [1 2]; child.execution.mode = 'enabled_rising';
  old = B('Subsystem',child);
  wires = [4 1 1 1; 2 1 1 2; 3 1 1 3];
  child.execution.mode = 'rising';
  assert (ob_remap_controls (wires,1,old,B('Subsystem',child)), [4 1 1 1; 3 1 1 2]);
  child.blocks(3) = B('Inport',2);
  child.execution.mode = 'enabled_rising';
  assert (ob_remap_controls (wires,1,old,B('Subsystem',child)), [4 1 1 1; 2 1 1 3; 3 1 1 4]);

  disabled.blocks = [B('Constant',1), B('Function',[]), B('Outport',1)];
  disabled.blocks(2).name = 'ob_audit_callback';
  disabled.edges = [1 2; 2 3];
  disabled.execution.mode = 'enabled';
  m.blocks = [B('Constant',0), B('Subsystem',disabled), B('Scope',[])];
  m.edges = [1 2; 2 3];
  unwind_protect
    ob_audit_callback (0, [], false);
    ob_run (m, 0:1);
    assert (ob_audit_callback (), 0);
  unwind_protect_cleanup
    clear ob_audit_callback;
  end_unwind_protect
  for mode = {true,'engine'}
    caught = false;
    try
      ob_runtime_init (m, 0, struct ('accelerate', mode{1}));
    catch err
      assert (err.identifier, 'octave_blocks:InvalidOption');
      caught = true;
    end_try_catch
    assert (caught);
  endfor

  m.blocks = [B('Time',[]), B('Subsystem',[]), B('Scope',[])];
  m.edges = [1 2; 2 3];
  for kind = {'clip','linear'}
    m.blocks(2).value = ob_lookup_table_1d ([0 1 2], [1e16 1 2], kind{1});
    r = ob_run (m, [0 1 1.5 2 3]);
    assert (ob_scope_data (r,3)', [1e16 1 1.5 2 2+strcmp(kind{1},'linear')]);
  endfor
  m.blocks(1) = B('Inport',1);
  m.inputs = {ob_input_signal(0:3,[1;0;-1;0])};
  m.blocks(2).value = ob_relay (1,-1,1,0,1);
  assert (ob_scope_data (ob_run (m, 0:3),3)', [1 1 0 0]);

  limit = struct ('initial', .999999, 'lower', 0, 'upper', 1, 'reset', 'none');
  m = struct ();
  m.blocks = [B('Limited Integrator',limit), B('Gain',-1), B('Outport',1)];
  m.edges = [1 2; 2 1; 1 3];
  for method = {'central','v5'}
    sys = ob_linearize (m, 'Method',method{1});
    assert (sys.A,-1,1e-9); assert (sys.C,1,1e-9);
  endfor
  disp ('Editor wiring, time grid, parameter precision, relay, lookup and linearization passed');

  folder = tempname (); mkdir (folder);
  file = fullfile (folder, 'audit_saved.mat');
  api = @ob_simulink;
  unwind_protect
    api ('new_system','audit_saved');
    path = api ('add_block','simulink/Sources/Constant','audit_saved/old', ...
                'Name','u','Position',[100 100 130 130]);
    assert (path,'audit_saved/u');
    assert (api ('get_param',path,'Position'),[100 100 130 130]);
    api ('set_param','audit_saved','StartTime','0','StopTime','2*pi','Solver','ode23', ...
         'FixedStep','auto','LoadExternalInput','off','ExternalInput','[0 5; 1 8]', ...
         'SimulationMode','rapid-accelerator','SaveFormat','Dataset');
    api ('save_system','audit_saved',file);
    assert (isstruct (ob_load_model (file(1:end-4))));
    api ('close_system','audit_saved',0);
    api ('load_system',file);
    for pair = {'StopTime','2*pi'; 'Solver','ode23'; 'FixedStep','auto'; ...
                'ExternalInput','[0 5; 1 8]'; 'SimulationMode','rapid-accelerator'; 'SaveFormat','Dataset'}'
      assert (api ('get_param','audit_saved',pair{1}), pair{2});
    endfor
    api ('set_param','audit_saved','StartTime','1','StopTime','1','SimulationMode','normal');
    api ('save_system','audit_saved',file);
    api ('close_system','audit_saved',0);
    api ('load_system',file);
    [model, config] = api ('get_model','audit_saved');
    assert (config(1:2),[1 1]);
    assert (api ('sim','audit_saved').tout,1);
    api ('add_block','simulink/Sources/In1','audit_saved/input');
    api ('add_block','simulink/Sinks/Out1','audit_saved/output');
    api ('add_line','audit_saved','input/1','output/1');
    api ('set_param','audit_saved','StartTime','0','StopTime','1','Solver','ode4', ...
         'FixedStep','.5','LoadExternalInput','on','SaveFormat','Array');
    before = api ('sim','audit_saved');
    api ('save_system','audit_saved',file);
    api ('close_system','audit_saved',0);
    api ('load_system',file);
    assert (before.yout, [5; 6.5; 8]);
    assert (api ('sim','audit_saved').yout, before.yout);
  unwind_protect_cleanup
    api ('close_system','audit_saved',0);
    if (exist (file,'file')), unlink (file); endif
    rmdir (folder);
  end_unwind_protect
  disp ('Command API settings, single sample and extensionless loading passed');
endfunction
