function cases = ob_reset_integrator_cases (continuous = false)
  % The first three traces match reference_ob_reset_integrator in Simulink.
  model = ob_conditional_example ();
  model.blocks(1).type = 'Constant'; model.blocks(1).value = 2;
  model.inputs = {ob_input_signal([0 1 2 3], [0;1;0;0])};
  rise = 1; fall = 2; control = 'sampled';
  if (continuous)
    model.inputs = {ob_input_signal([0 1.375 3], [-1.25;1.5;-1.75], [], 'linear')};
    rise = .625; fall = 2.125; control = 'continuous';
  endif
  model.blocks(3).value.blocks(2).type = 'Integrator';
  model.blocks(3).value.blocks(2).value = -3;
  t = (0:.25:3)';
  cases = struct ('name',{},'model',{},'expected',{});
  for mode = {'reset_rising','reset_falling','reset_either'}
    model.blocks(3).value.execution = struct ('mode', mode{1}, 'control', control);
    elapsed = t;
    if (! strcmp (mode{1}, 'reset_falling')), elapsed(t >= rise) = t(t >= rise) - rise; endif
    if (! strcmp (mode{1}, 'reset_rising')), elapsed(t >= fall) = t(t >= fall) - fall; endif
    cases(end+1) = struct ('name', ['integrator_' mode{1}], 'model', model, ...
                           'expected', -3 + 2 * elapsed);
  endfor
  if (continuous)
    % The rising edge resets the delay between hits. The falling edge is
    % observed but must neither reset the delay nor advance its clock.
    model = cases(1).model;
    model.blocks(1).type = 'Time'; model.blocks(1).value = [];
    model.blocks(3).value.blocks(2).type = 'Unit Delay';
    model.blocks(3).value.sample_times = [0 0; .5 0; 0 0];
    cases(end+1) = struct ('name','reset_clocked_delay','model',model, ...
                           'expected',[-3 -3 0 0 -3 -3 1 1 1.5 1.5 2 2 2.5]');
    return;
  endif
  % dx/dt = -x. The reset port samples half as often as the Scope.
  child = model.blocks(3).value;
  child.execution.mode = 'reset_rising';
  child.blocks(2).value = 1;
  child.blocks(4) = model.blocks(1);
  child.blocks(4).type = 'Gain'; child.blocks(4).value = -1;
  child.edges = [2 1 4 1; 4 1 2 1; 2 1 3 1];
  model.blocks(3).value = child;
  model.sample_times = [0 0;0 0;.5 0;0 0];
  cases(end+1) = struct ('name','reset_feedback','model',model, ...
                         'expected',exp (-(t - (t >= 1))));
  % A Step inside the resettable body splits a solver interval even
  % though neither a reset sample nor a Scope request falls at 1.375.
  model = cases(1).model;
  child = model.blocks(3).value;
  child.blocks(4) = model.blocks(1);
  child.blocks(4).type = 'Step'; child.blocks(4).value = [1.375 0 2];
  child.edges = [4 1 2 1; 2 1 3 1];
  model.blocks(3).value = child;
  cases(end+1) = struct ('name','reset_inner_step','model',model, ...
                         'expected',-3 + 2 * max (0, t - 1.375));
endfunction
