function test_ob_fixed_step_engine ()
  % Simulink R2026b reference for x' = -x from test_ob_solver_dispatch.
  terminal = [.32768000000000003 .37073984319999986 .36773548430569447 .36787948667802495];
  decay = ob_example ();
  decay.blocks(1).type = 'Integrator';
  decay.blocks(1).value = 1;
  decay.blocks(2).value = -1;
  decay.edges = [1 2; 2 1; 1 3];
  vector = decay;
  vector.blocks(1).value = [1; -2; 3];
  delayed = struct ('blocks', struct ( ...
    'type', {'Step','Limited Integrator','Transport Delay','Scope'}, ...
    'value', {[.13 0 2], struct('initial',0,'lower',-1,'upper',1,'reset','none'), [.15 0], 0}, ...
    'name', {'U','Lim','TD','Out'}, ...
    'x', {.1,.35,.6,.85}, 'y', {.5,.5,.5,.5}), ...
    'edges', [1 1 2 1; 2 1 3 1; 3 1 4 1]);
  methods = {'ode1','ode2','ode3','ode5'};
  models = {decay, vector, ob_oscillator(), delayed};
  t = 0:.2:1;
  engine = '';
  for k = 1:numel (methods)
    opt = struct ('solver', methods{k}, 'fixed_step_codegen', true);
    for j = 1:numel (models)
      if (j > 1), opt.maxstep = .06; endif
      opt.accelerate = false;
      ref = ob_run (models{j}, t, opt);
      opt.accelerate = true;
      compiled = ob_accelerate (models{j}, t, opt);
      opt.accelerate = 'engine';
      [result, info] = ob_accelerate (models{j}, t, opt);
      assert (strcmp (info.exporter, 'engine') && strcmp (result.solver, methods{k}));
      if (isempty (engine)), engine = info.mex; endif
      assert (strcmp (info.mex, engine));
      [ok, detail] = ob_engine_compare (compiled, result);
      assert (ok, '%s model %d: %s', methods{k}, j, detail);
      for i = 1:numel (ref.values)
        assert (result.values{i}, ref.values{i}, 1e-12);
      endfor
      if (j == 1), assert (result.values{end,3}, terminal(k), 1e-14); endif
      if (j == 4), assert (result.values{end,4}, 1, 1e-12); endif
    endfor
  endfor
  disp ('Fixed-step engine checks passed for four solvers and four models');
endfunction
