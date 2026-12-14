function cases = ob_reset_child_cases ()
  % Simulink R2026b, reference_ob_reset_child_control, ode45 and ode15s.
  % The enable is positive from .625 to 2.125. The parent resets at 1.5.
  outer = ob_subsystem_template ();
  outer.execution = struct ('mode', 'reset_rising');
  outer.blocks(2).type = 'Subsystem';
  outer.blocks(4) = outer.blocks(1); outer.blocks(4).value = 2;
  outer.edges = [1 1 2 1; 4 1 2 2; 2 1 3 1];
  model = ob_conditional_example ();
  model.blocks(1).type = 'Constant'; model.blocks(1).value = 2;
  model.blocks(5) = model.blocks(2); model.blocks(5).value = 2;
  model.edges = [1 1 3 1; 2 1 3 2; 5 1 3 3; 3 1 4 1];
  model.inputs = {ob_input_signal([0 1.375 3], [-1.25;1.5;-1.75], [], 'linear'), ...
                  ob_input_signal([0 1.5], [0;1])};
  inner = ob_subsystem_template ();
  inner.blocks(2).type = 'Integrator'; inner.blocks(2).value = -3;
  traces = [-9 -9 -9 -2.75 -2.25 -1.75 -1.25 -.75 -.25  0  0  0  0;
            -9 -9 -9 -2.75 -2.25 -1.75 -1.25 -.75 -.25 -9 -9 -9 -9;
            -9 -9 -9 -2.75 -2.25 -1.75 -3 -2.5 -2 -1.75 -1.75 -1.75 -1.75;
            -9 -9 -9 -2.75 -2.25 -1.75 -3 -2.5 -2 -9 -9 -9 -9];
  cases = struct ('name',{},'model',{},'expected',{});
  for states = {'held','reset'}
    for outputs = {'held','reset'}
      inner.execution = struct ('mode','enabled','control','continuous','states',states{1}, ...
                                'outputs',outputs{1},'initial_outputs',{{-9}});
      outer.blocks(2).value = inner;
      model.blocks(3).value = outer;
      name = sprintf ('reset_child_%s_%s', states{1}, outputs{1});
      cases(end+1) = struct ('name',name,'model',model,'expected',traces(numel(cases)+1,:)');
    endfor
  endfor
  % Analytical checks for the other continuous control paths. The parent
  % crosses zero at 1.5625 while the child is enabled.
  ramp = cases(3).model;
  ramp.blocks(3).value.execution.control = 'continuous';
  ramp.inputs{2} = ob_input_signal ([0 3], [-1.5625;1.4375], [], 'linear');
  cases(end+1) = struct ('name','reset_child_ramp','model',ramp, ...
                         'expected',[-9 -9 -9 -2.75 -2.25 -1.75 -1.25 -2.625 -2.125 -1.875 -1.875 -1.875 -1.875]');
  % Either input can reset the integrator independently.
  inner.execution = struct ('mode','reset_either','control','continuous');
  outer.blocks(2).value = inner;
  model.blocks(3).value = outer;
  t = (0:.25:3)';
  elapsed = t;
  for at = [.625 1.5 2.125], elapsed(t >= at) = t(t >= at) - at; endfor
  cases(end+1) = struct ('name','reset_child_reset','model',model,'expected',-3 + 2 * elapsed);
  % Capture time at each trigger. The parent reset preserves the held value.
  model.blocks(1).type = 'Time'; model.blocks(1).value = [];
  inner.blocks(2).type = 'Gain'; inner.blocks(2).value = 1;
  inner.execution = struct ('mode','either','control','continuous','initial_control','compatibility');
  outer.blocks(2).value = inner;
  model.blocks(3).value = outer;
  captured = .625 * (t >= .625) + 1.5 * (t >= 2.125);
  cases(end+1) = struct ('name','reset_child_trigger','model',model,'expected',captured);
  outer.blocks(2).value.execution.mode = 'enabled_either';
  outer.blocks(5) = outer.blocks(1);
  outer.blocks(5).type = 'Constant'; outer.blocks(5).value = 1;
  outer.edges = [1 1 2 1; 5 1 2 2; 4 1 2 3; 2 1 3 1];
  model.blocks(3).value = outer;
  cases(end+1) = struct ('name','reset_child_combined','model',model,'expected',captured);
  % Enable rises at 1.25. Only the second trigger reaches the child.
  outer.blocks(5).type = 'Inport'; outer.blocks(5).value = 3;
  model.blocks(3).value = outer;
  model.blocks(6) = model.blocks(2); model.blocks(6).value = 3;
  model.edges = [1 1 3 1; 2 1 3 2; 6 1 3 3; 5 1 3 4; 3 1 4 1];
  model.inputs{3} = ob_input_signal ([0 3], [-1.25;1.75], [], 'linear');
  cases(end+1) = struct ('name','reset_child_switched','model',model,'expected',2.125 * (t >= 2.125));
  % Simulink R2026b ode45 and ode15s, reference_ob_reset_child_control
  % with 'Coincident'. Only the shared rising edge captures the clock.
  for polarity = [1 -1]
    model.inputs{3} = ob_input_signal ([0 1.375 3], polarity * [-1.25;1.5;-1.75], [], 'linear');
    for edge = {'rising','falling','either'}
      model.blocks(3).value.blocks(2).value.execution.mode = ['enabled_' edge{1}];
      accept = polarity == 1 && ! strcmp (edge{1}, 'falling');
      name = sprintf ('reset_child_coincident_%d_%s', polarity == 1, edge{1});
      cases(end+1) = struct ('name',name,'model',model,'expected',accept * .625 * (t >= .625));
    endfor
  endfor
  % The same six simulations with a quarter second at zero on each pass.
  w = [0 -1.25;.625 0;.875 0;1.375 1;2.125 0;2.375 0;3 -1.25];
  model.inputs{1} = ob_input_signal (w(:,1)', w(:,2), [], 'linear');
  for polarity = [1 -1]
    model.inputs{3} = ob_input_signal (w(:,1)', polarity * w(:,2), [], 'linear');
    for edge = {'rising','falling','either'}
      model.blocks(3).value.blocks(2).value.execution.mode = ['enabled_' edge{1}];
      expected = zeros (size (t));
      if (polarity == 1 && ! strcmp (edge{1}, 'falling')), expected(t > .875) = .875; endif
      if (polarity == -1 && ! strcmp (edge{1}, 'rising')), expected(t > 2.375) = 2.375; endif
      name = sprintf ('reset_child_coincident_plateau_%d_%s', polarity == 1, edge{1});
      cases(end+1) = struct ('name',name,'model',model,'expected',expected);
    endfor
  endfor
endfunction
