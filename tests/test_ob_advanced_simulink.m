function cases = test_ob_advanced_simulink (on_checked = [])
  test_path_cleanup = ob_test_setup ();
% TEST_OB_ADVANCED_SIMULINK  Verify Simulink-referenced advanced builders.
%   Tests ob_pid_controller, ob_zero_pole, ob_discrete_state_space,
%   ob_discrete_transfer_function, ob_c2d_state_space, ob_lookup_table_1d,
%   ob_rate_limiter, ob_relay, and ob_atomic_feedthrough against exact
%   analytical solutions.

  % 1. Continuous PID with filtered derivative on unit step:
  %    e(t) = 1 => u(t) = P + I*t + D*N*exp(-N*t)
  pid = ob_pid_controller (2, 3, 0.5, 10);
  m = wrap_step_model (pid, [0 1 1]);
  t = [0:0.1:1];
  res = ob_run (m, t, struct ('solver', 'ode45', 'reltol', 1e-8, 'abstol', 1e-10));
  y = ob_scope_data (res, 3);
  expected = 2 + 3 * t(:) + 0.5 * 10 * exp (-10 * t(:));
  assert (max (abs (y - expected)) < 1e-5, 'Continuous PID analytical mismatch');

  % 2. Saturated PID with anti-windup stays bounded within limits
  pid_aw = ob_pid_controller (2, 5, 0, 100, struct ('limits', [-1 3], 'Kb', 2));
  m_aw = wrap_step_model (pid_aw, [0 1 1]);
  res_aw = ob_run (m_aw, [0:0.1:2], struct ('solver', 'rk4', 'zero_crossings', true));
  y_aw = ob_scope_data (res_aw, 3);
  assert (all (y_aw >= -1 - 1e-12 & y_aw <= 3 + 1e-12), 'PID saturation bounds violated');

  % 3. Zero-Pole SISO: H(s) = 4 / (s + 2) -> step response 2*(1 - exp(-2*t))
  zp = ob_zero_pole ([], -2, 4);
  m_zp = wrap_step_model (zp, [0 1 1]);
  res_zp = ob_run (m_zp, t, struct ('solver', 'ode45', 'reltol', 1e-8, 'abstol', 1e-10));
  y_zp = ob_scope_data (res_zp, 3);
  assert (max (abs (y_zp - 2 * (1 - exp (-2 * t(:))))) < 1e-6, 'Zero-Pole SISO mismatch');

  % 4. Discrete State-Space via ZOH discretization of x' = -2*x + 4*u, y = x
  [Ad, Bd, Cd, Dd] = ob_c2d_state_space (-2, 4, 1, 0, 0.1, 'zoh');
  dss = ob_discrete_state_space (Ad, Bd, Cd, Dd, 0.1);
  m_dss = wrap_step_model (dss, [0 1 1]);
  res_dss = ob_run (m_dss, t, struct ('solver', 'rk4'));
  y_dss = ob_scope_data (res_dss, 3);
  assert (max (abs (y_dss - 2 * (1 - exp (-2 * t(:))))) < 1e-12, 'ZOH discrete state-space mismatch');

  % 5. Discrete Transfer Function: H(z) = 1 / (z - 0.5), Ts = 0.5
  dtf = ob_discrete_transfer_function (1, [1 -0.5], 0.5);
  m_dtf = wrap_step_model (dtf, [0 1 1]);
  res_dtf = ob_run (m_dtf, [0 0.5 1.0 1.5], struct ('solver', 'rk4'));
  y_dtf = ob_scope_data (res_dtf, 3);
  assert (max (abs (y_dtf - [0; 1; 1.5; 1.75])) < 1e-12, 'Discrete TF impulse/step mismatch');

  % 6. 1-D Lookup Table (clip mode) driven by Time block on [0, 4]
  lut = ob_lookup_table_1d ([1 2 3], [10 20 15], 'clip');
  m_lut = wrap_time_model (lut);
  res_lut = ob_run (m_lut, [0 0.5 1 1.5 2 2.5 3 4], struct ('solver', 'rk4', 'zero_crossings', true));
  y_lut = ob_scope_data (res_lut, 3);
  assert (max (abs (y_lut - [10; 10; 10; 15; 20; 17.5; 15; 15])) < 1e-12, '1-D LUT clip mismatch');

  % 7. Rate Limiter: R = 2, F = -1, Ts = 0.5 => max step +1 per 0.5s
  rl = ob_rate_limiter (2, -1, 0.5, 0);
  m_rl = wrap_step_model (rl, [0 5 5]);
  res_rl = ob_run (m_rl, [0 0.5 1.0 1.5], struct ('solver', 'rk4'));
  y_rl = ob_scope_data (res_rl, 3);
  assert (max (abs (y_rl - [1; 2; 3; 4])) < 1e-12, 'Rate limiter mismatch');

  % 8. Atomic direct-feedthrough analysis
  [ft_pid, any_pid] = ob_atomic_feedthrough (pid);
  assert (ft_pid == true && any_pid == true, 'PID with P=2 must have direct feedthrough');
  [ft_zp, any_zp] = ob_atomic_feedthrough (zp);
  assert (ft_zp == false && any_zp == false, 'Strictly proper Zero-Pole must be state-broken');

  cases = struct('name',{},'model',{},'config',{},'options',{});
  fine=(0:.02:1)';
  add('advanced_pid',m,[0 1 .02],struct(),2+3*fine+5*exp(-10*fine),5e-5);
  add('advanced_pid_antiwindup',m_aw,[0 2 .1],struct('zero_crossings',true),y_aw,1e-10);
  add('advanced_zero_pole',m_zp,[0 1 .02],struct(),2*(1-exp(-2*fine)),1e-6);
  add('advanced_discrete_state',m_dss,[0 1 .1],struct(),y_dss,1e-12);
  add('advanced_discrete_tf',m_dtf,[0 1.5 .5],struct(),[0;1;1.5;1.75],1e-12);
  add('advanced_lut',m_lut,[0 4 .5],struct('zero_crossings',true),[10;10;10;15;20;17.5;15;15;15],1e-12);
  add('advanced_rate_limiter',m_rl,[0 1.5 .25],struct(),[1;1;2;2;3;3;4],1e-12);
  add('advanced_relay',wrap_signal(ob_relay(1,-1,4,-2,.5,.25),[-2;2;0;0;-2;-2;2;2]), ...
      [0 1.75 .25],struct(),[-2;4;4;4;4;-2;-2;4],1e-12);
  add('advanced_discrete_pid',wrap_time_model(ob_pid_controller(2,0,0,10,struct('domain','discrete','Ts',.5,'offset',.25))), ...
      [0 1 .25],struct(),[0;.5;.5;1.5;1.5],1e-12);
  pid_two = ob_pid_controller(2,3,0,10,struct('two_dof',true,'form','ideal','b',.5, ...
                              'domain','discrete','Ts',.5));
  two = wrap_step_model(pid_two,[0 3 3]);
  two.blocks(4)=two.blocks(1); two.blocks(4).type='Constant'; two.blocks(4).value=1;
  two.edges(end+1,:)=[4 1 2 2];
  add('advanced_two_dof_pid',two,[0 1 .25],struct(),[1;1;7;7;13],1e-12);
  simo = wrap_step_model(ob_zero_pole([0 -1],-2,[2 3]),[0 1 1]);
  add('advanced_simo',simo,[0 1 .02],struct(),[2*exp(-2*fine),1.5+1.5*exp(-2*fine)],1e-6);
  add('advanced_direct_transfer',wrap_time_model(ob_discrete_transfer_function(2,1,.5)), ...
      [0 1 .25],struct(),[0;0;1;1;2],1e-12);
  matrix_lut=wrap_signal(ob_lookup_table_1d([1 2 3],[10 20 15],'linear'),[0 1 2 4]);
  matrix_lut.inputs{1}=ob_input_signal(0,[0 1 2 4],[2 2]);
  for zc = [false true]
    add(sprintf('advanced_linear_matrix_%d',zc),matrix_lut,[0 .5 .5],struct('zero_crossings',zc), ...
        [0 10 20 10;0 10 20 10],1e-12);
  endfor
  [at,bt,ct,dt] = ob_c2d_state_space(-2,4,1,0,.5,'tustin');
  assert(dt+ct*((1-at)\bt),2,1e-12);
  assert(at,1/3,1e-12);

  child=ob_subsystem_template();
  child.blocks(2).type='Discrete Integrator'; child.blocks(2).value=0;
  for mode = {'reset_rising','reset_falling','reset_either'}
    child.execution = struct('mode',mode{1},'initial_control',-1);
    model = wrap_step_model(child,[0 1 1]);
    model.blocks(4)=model.blocks(1); model.blocks(4).type='Inport'; model.blocks(4).value=1;
    model.inputs = {ob_input_signal(0:5,[-1;-1;1;1;-1;-1])};
    model.edges(end+1,:) = [4 1 2 2];
    switch mode{1}
      case 'reset_rising', trace=[0;1;0;1;2;3];
      case 'reset_falling', trace=[0;1;2;3;0;1];
      otherwise, trace=[0;1;0;1;0;1];
    endswitch
    for zc = [false true]
      add(sprintf('advanced_%s_%d',mode{1},zc),model,[0 5 1],struct('zero_crossings',zc),trace,1e-12);
    endfor
    model.sample_times=zeros(4,2); model.sample_times(2,:)=[1 0];
    held_trace = repelem(trace,2);
    for zc = [false true]
      add(sprintf('advanced_clocked_%s_%d',mode{1},zc),model,[0 5 .5], ...
          struct('zero_crossings',zc),held_trace(1:11),1e-12);
    endfor
    % The integrator runs twice per parent hit. A change on a child-only
    % hit must wait for the parent's reset port sample at 2 or 4 seconds.
    model.inputs = {ob_input_signal([0 1.5 3.5], [-1;1;-1])};
    model.blocks(2).value.sample_times = [0 0; .5 0; 0 0];
    t = (0:.5:5)';
    expected = t;
    if (! strcmp (mode{1}, 'reset_falling')), expected(t >= 2) = t(t >= 2) - 2; endif
    if (! strcmp (mode{1}, 'reset_rising')), expected(t >= 4) = t(t >= 4) - 4; endif
    for zc = [false true]
      add(sprintf('advanced_inner_%s_%d',mode{1},zc),model,[0 5 .5], ...
          struct('zero_crossings',zc),expected,1e-12);
    endfor
  endfor
  % Simulink R2026b, reference_ob_reset_enabled. The parent resets at
  % 2 (enabled) or 4 (disabled). Each pair of rows varies the reset time.
  inner = ob_subsystem_template ();
  inner.blocks(2).type = 'Unit Delay'; inner.blocks(2).value = -5;
  outer = ob_subsystem_template ();
  outer.execution = struct ('mode', 'reset_rising');
  outer.blocks(2).type = 'Subsystem';
  outer.blocks(4) = outer.blocks(1); outer.blocks(4).value = 2;
  outer.edges = [1 1 2 1; 4 1 2 2; 2 1 3 1];
  traces = [-5 10 11 11 11 12 15 16 17;
            -5 10 11 11 11 12 15 16 17;
            -5 10 11 -9 -9 12 15 16 17;
            -5 10 11 -9 -9 12 15 16 17;
            -5 10 -5 -5 -5 -5 15 16 17;
            -5 10 11 11 11 -5 15 16 17;
            -5 10 -5 -9 -9 -5 15 16 17;
            -5 10 11 -9 -9 -5 15 16 17];
  slow = [-5 -5 10 10 10 10 12 12 16;
          -5 -5 10 10 10 10 12 12 16;
          -5 -5 10 10 -9 -9 12 12 16;
          -5 -5 10 10 -9 -9 12 12 16;
          -5 -5 -5 -5 -5 -5 -5 -5 16;
          -5 -5 10 10 10 10 -5 -5 16;
          -5 -5 -5 -5 -9 -9 -5 -5 16;
          -5 -5 10 10 -9 -9 -5 -5 16];
  shifted = [0 -5 -5 -5 -5 11 11 15 15;
             0 -5 -5 -9 -9 11 11 15 15;
             0 -5 -5 -5 -5 -5 -5 15 15;
             0 -5 -5 -9 -9 -5 -5 15 15];
  k = 0;
  for states = {'held','reset'}
    for outputs = {'held','reset'}
      inner.execution = struct ('mode','enabled','states',states{1}, ...
                                'outputs',outputs{1},'initial_outputs',{{-9}});
      outer.blocks(2).value = inner;
      model = wrap_step_model (outer, [0 0 0]);
      model.blocks(1).type = 'Inport'; model.blocks(1).value = 1;
      model.blocks(4) = model.blocks(1); model.blocks(4).value = 2;
      model.blocks(5) = model.blocks(1); model.blocks(5).value = 3;
      model.edges = [1 1 2 1; 4 1 2 2; 5 1 2 3; 2 1 3 1];
      for at = [2 4]
        k += 1;
        model.inputs = {ob_input_signal(0:8,(10:18)'), ob_input_signal([0 3 5],[1;0;1]), ...
                        ob_input_signal([0 at],[0;1])};
        for zc = [false true]
          add (sprintf('nested_reset_%s_%s_%d_%d',states{1},outputs{1},at,zc), ...
               model, [0 8 1], struct('zero_crossings',zc), traces(k,:)', 0);
          timed = model;
          timed.blocks(2).value.blocks(2).value.sample_times = [0 0; 2 0; 0 0];
          add (sprintf('nested_slow_%d_%d',k,zc), timed, [0 8 1], ...
               struct('zero_crossings',zc), slow(k,:)', 0);
          timed.blocks(2).value.blocks(2).value.sample_times(2,2) = 1;
          add (sprintf('nested_shifted_%d_%d',k,zc), timed, [0 8 1], ...
               struct('zero_crossings',zc), shifted(ceil(k/2),:)', 0);
          % reference_ob_reset_enabled('[2 1]', 'Enable', 'nested') and
          % '2' give the same traces through a held, always-on wrapper.
          [deep, wrapper] = enabled_wrapper (timed, 'held');
          add (sprintf('nested_deep_shifted_%d_%d',k,zc), deep, [0 8 1], ...
               struct('zero_crossings',zc), shifted(ceil(k/2),:)', 0);
          deep.blocks(2).value.blocks(2).value.blocks(2).value.sample_times(2,2) = 0;
          add (sprintf('nested_deep_slow_%d_%d',k,zc), deep, [0 8 1], ...
               struct('zero_crossings',zc), slow(k,:)', 0);
          % reference_ob_reset_enabled('[2 1]', 'Enable', 2) and '2'.
          % The parent Gain scales the child's sample, not the parent's IC.
          scaled = timed;
          body = scaled.blocks(2).value;
          body.blocks(5) = body.blocks(1);
          body.blocks(5).type = 'Gain'; body.blocks(5).value = 2;
          body.edges = [1 1 2 1; 4 1 2 2; 2 1 5 1; 5 1 3 1];
          scaled.blocks(2).value = body;
          add (sprintf('nested_gain_shifted_%d_%d',k,zc), scaled, [0 8 1], ...
               struct('zero_crossings',zc), 2 * shifted(ceil(k/2),:)', 0);
          scaled.blocks(2).value.blocks(2).value.sample_times(2,2) = 0;
          add (sprintf('nested_gain_slow_%d_%d',k,zc), scaled, [0 8 1], ...
               struct('zero_crossings',zc), 2 * slow(k,:)', 0);
          if (k == 3)
            % Analytical check: disable the wrapper at t=2. Its output
            % resets at the next descendant hit (t=3), then resumes at 5.
            disabled = timed;
            wrapper.execution.outputs = 'reset';
            disabled.blocks(2).value = wrapper;
            disabled.inputs{2} = ob_input_signal (0, 1);
            disabled.inputs{3} = ob_input_signal ([0 2 5], [1;0;1]);
            add (sprintf ('nested_wrapper_disable_%d',zc), disabled, [0 8 1], ...
                 struct ('zero_crossings',zc), [-13 -5 -5 -13 -13 11 11 15 15]', 0);
            % Held state, reset output, parent reset at t=2 (between hits).
            [sums, expected] = nested_sums (timed);
            for j = 1:numel (sums)
              add (sprintf ('nested_sum_%d_%d',j,zc), sums{j}, [0 8 1], ...
                   struct ('zero_crossings',zc), expected(j,:)', 0);
            endfor
          endif
        endfor
      endfor
    endfor
  endfor
  % Same parent and data ramp as above. Simulink R2026b reference from
  % reference_ob_reset_enabled('-1', 'Trigger') and the 'Reset' variant.
  % Each edge type spans a parent reset at 3, 4 or 5 seconds.
  triggered = [0 -5 -5 -5 -5 -5 13 13 16;
               0 -5 -5 11 11 11 -5 -5 16;
               0 -5 -5 11 11 11 -5 -5 16;
               0  0 -5 -5 -5 -5 -5 15 15;
               0  0 -5 -5 -5 -5 -5 15 15;
               0  0 -5 -5 -5 -5 -5 15 15;
               0 -5 11 -5 -5 13 15 16 17;
               0 -5 11 12 12 -5 15 16 17;
               0 -5 11 12 12 -5 15 16 17];
  reset = [-5 -5 11 -5 13 14 -5 16 -5;
           -5 -5 11 -5 -5 14 -5 16 -5;
           -5 -5 11 -5 13 -5 -5 16 -5;
           -5 10 -5 -5 13 -5 15 -5 17;
           -5 10 -5 12 -5 -5 15 -5 17;
           -5 10 -5 12 13 -5 15 -5 17;
           -5 -5 -5 -5 13 -5 -5 -5 -5;
           -5 -5 -5 -5 -5 -5 -5 -5 -5;
           -5 -5 -5 -5 13 -5 -5 -5 -5];
  % reference_ob_reset_enabled('-1', port, 'nested', 'held'). Rows
  % are rising, falling and either; all three parent reset times agree.
  held_trigger = [0 -5 -5 11 11 11 13 13 16;
                  0  0 -5 -5 -5 12 12 15 15;
                  0 -5 11 12 12 13 15 16 17];
  held_reset = [-5 -5 11 -5 13 14 -5 16 -5;
                -5 10 -5 12 13 -5 15 -5 17;
                -5 -5 -5 -5 13 -5 -5 -5 -5];
  % reference_ob_reset_enabled('-1', port, 'switched', policy).
  % A reset at 3, 4 or 5 yields the same trace. Keep one per edge and
  % policy in the C export suite. Rows 1:3 held, 4:6 reset.
  switched_trigger = [0 -5 -5 -5 -5 -5 11 11 16;
                      0  0 -5 -5 -5 -5 -5 12 12;
                      0 -5 11 11 11 11 12 16 17;
                      0 -5 -5 -5 -5 -5 -5 -5 16;
                      0  0 -5 -5 -5 -5 -5 -5 -5;
                      0 -5 11 11 11 11 -5 16 17];
  switched_reset = [-5 -5 11 11 11 11 -5 16 -5;
                    -5 10 -5 -5 -5 -5 12 -5 17;
                    -5 -5 -5 -5 -5 -5 -5 -5 -5;
                    -5 -5 11 11 11 11 -5 16 -5;
                    -5 10 -5 -5 -5 -5 -5 -5 17;
                    -5 -5 -5 -5 -5 -5 -5 -5 -5];
  model.inputs{2} = ob_input_signal ([0 1 2 3 5 6 7 8], [-1;1;-1;1;-1;1;-1;1]);
  k = 0;
  for edge = {'rising','falling','either'}
    for at = 3:5
      k += 1;
      model.inputs{3} = ob_input_signal ([0 at], [0;1]);
      for zc = [false true]
        opts = struct ('zero_crossings', zc);
        model.blocks(2).value.blocks(2).value.execution = struct ('mode',edge{1},'initial_control','compatibility');
        add (sprintf('trigger_in_reset_%d_%d',k,zc), model, [0 8 1], opts, triggered(k,:)', 0);
        % With 'reset', Simulink reproduces the direct child's trace.
        add (sprintf('wrapped_trigger_held_%d_%d',k,zc), enabled_wrapper(model,'held'), ...
             [0 8 1], opts, held_trigger(ceil(k/3),:)', 0);
        add (sprintf('wrapped_trigger_reset_%d_%d',k,zc), enabled_wrapper(model,'reset'), ...
             [0 8 1], opts, triggered(k,:)', 0);
        if (at == 4)
          add_switched (model, 'trigger', ceil(k/3), opts, switched_trigger);
        endif
        model.blocks(2).value.blocks(2).value.execution = struct ('mode',['reset_' edge{1}]);
        add (sprintf('reset_in_reset_%d_%d',k,zc), model, [0 8 1], opts, reset(k,:)', 0);
        add (sprintf('wrapped_reset_held_%d_%d',k,zc), enabled_wrapper(model,'held'), ...
             [0 8 1], opts, held_reset(ceil(k/3),:)', 0);
        add (sprintf('wrapped_reset_reset_%d_%d',k,zc), enabled_wrapper(model,'reset'), ...
             [0 8 1], opts, reset(k,:)', 0);
        if (at == 4)
          add_switched (model, 'reset', ceil(k/3), opts, switched_reset);
        endif
        % The only two slow reference traces with a noninitial sample.
        % A parent reset must leave the global phase of the inner clock intact.
        if (k == 1 || k == 6)
          timed = model;
          timed.blocks(2).value.blocks(2).value.sample_times = [0 0; 2 (k == 1); 0 0];
          if (k == 1), expected = [0 -5 -5 -5 -5 13 13 -5 -5];
          else expected = [-5 -5 -5 -5 12 12 -5 -5 -5]; endif
          add (sprintf('slow_reset_in_reset_%d_%d',k,zc), timed, [0 8 1], opts, expected', 0);
        endif
      endfor
    endfor
  endfor
  nested=wrap_time_model(ob_state_space(-2,4,1,0));
  nested.blocks(1).type='Inport'; nested.blocks(1).value=1;
  nested.blocks(2).value.execution=struct('mode','enabled');
  nested.blocks(3).type='Outport'; nested.blocks(3).value=1;
  nested.blocks(4)=nested.blocks(1); nested.blocks(4).value=2;
  nested.edges(end+1,:)=[4 1 2 2];
  [ft,direct]=ob_atomic_feedthrough(nested);
  assert(ft,logical([0;1])); assert(direct);

  fprintf ('advanced subsystem extensions: %d trace cases passed\n',numel(cases));

  function add_switched (source, kind, row, settings, expected)
    for policy = {'held','reset'}
      switched = enabled_wrapper (source, policy{1});
      switched.blocks(2).value.blocks(5).type = 'Inport';
      switched.blocks(2).value.blocks(5).value = 3;
      switched.blocks(6) = switched.blocks(5); switched.blocks(6).value = 4;
      switched.edges = [1 1 2 1; 4 1 2 2; 5 1 2 3; 6 1 2 4; 2 1 3 1];
      switched.inputs{4} = source.inputs{3};
      switched.inputs{3} = ob_input_signal ([0 3 6], [1;0;1]);
      label = sprintf ('switched_%s_%s_%d_%d', kind, policy{1}, row, settings.zero_crossings);
      index = row + 3 * strcmp (policy{1}, 'reset');
      add (label, switched, [0 8 1], settings, expected(index,:)', 0);
      if (strcmp (kind, 'reset') && row == 2)
        % Falling reset. The wrapper's reset output follows the delay clock
        % even when the parent resets while the wrapper is disabled.
        % reference_ob_reset_enabled(period,'Reset','switched',policy,'reset')(:,5)
        clock_body = switched.blocks(2).value.blocks(2).value;
        clock_body.execution.outputs = 'reset';
        rates = [2 0; 2 1; 3 0];
        clock_traces = [-5 -5 -5  -5 -13 -13  -5  -5 -5;
                   0 -5 -5 -13 -13 -13 -13  -5 -5;
                  -5 -5 -5 -13 -13 -13  -5  -5 -5];
        if (strcmp (policy{1}, 'held')), clock_traces(1,7:8) = 12; endif
        for rate_id = 1:rows (rates)
          rate = rates(rate_id,:);
          clock_body.blocks(2).value.sample_times = [0 0; rate; 0 0];
          switched.blocks(2).value.blocks(2).value = clock_body;
          clock_label = sprintf ('%s_output_reset_%d_%d', label, rate(1), rate(2));
          add (clock_label, switched, [0 8 1], settings, clock_traces(rate_id,:)', 0);
        endfor
      endif
    endfor
  endfunction

  function add (name, model, config, options, want, tol)
    result = ob_run(model,ob_time_grid(config(1),config(2),config(3)),options);
    samples=ob_signal_values(result,3);
    rows=cellfun(@(v) v(:)',samples(:),'uniformoutput',false);
    got=vertcat(rows{:});
    if (!isequal(size(got),size(want)) || max(abs(got(:)-want(:))) > tol)
      error('advanced extension %s: got %s, expected %s',name,mat2str(got),mat2str(want));
    endif
    cases(end+1) = struct('name',name,'model',model,'config',config,'options',options);
    % Stream the checked trace to the exporter before discarding its history.
    if (! isempty (on_checked)), on_checked (cases(end), result); endif
  endfunction
endfunction

function [model, wrapper] = enabled_wrapper (model, policy)
  body = model.blocks(2).value;
  wrapper = body;
  wrapper.execution = struct ('mode','enabled','states',policy,'initial_outputs',{{-13}});
  body.blocks(2).value = wrapper;
  body.blocks(5) = body.blocks(1);
  body.blocks(5).type = 'Constant'; body.blocks(5).value = 1;
  body.edges = [1 1 2 1; 4 1 2 2; 5 1 2 3; 2 1 3 1];
  model.blocks(2).value = body;
endfunction

function [models, expected] = nested_sums (model)
  % Column 3 of reference_ob_reset_enabled('[2 1]', 'Enable', operand)
  % for 'constant', 'input', '[2 1]', '2', '[4 1]' and '1'.
  expected = [  0  -2  -2  -6  -6  14  14  18  18;
                1   6   3   4   5  26  27  32  33;
                0 -12 -12 -16 -16  22  22  30  30;
              -16 -12   1   1   1  21  23  27  31;
                0 -12 -12 -16 -16  22  22  26  26;
              -16   5   2   2   2  23  26  31  32];
  rates = [2 1; 2 0; 4 1; 1 0];
  models = cell (1, rows (expected));
  for j = 1:numel (models)
    body = model.blocks(2).value;
    body.blocks(5) = body.blocks(1);
    body.blocks(5).type = 'Sum'; body.blocks(5).value = [];
    body.edges = [1 1 2 1; 4 1 2 2; 2 1 5 1; 5 1 3 1];
    if (j == 1)
      body.blocks(6) = body.blocks(1);
      body.blocks(6).type = 'Constant'; body.blocks(6).value = 3;
      body.edges(end+1,:) = [6 1 5 2];
    elseif (j == 2)
      body.edges(end+1,:) = [1 1 5 2];
    else
      other = body.blocks(2).value;
      other.blocks(2).value = -7;
      other.execution.outputs = 'held'; other.execution.initial_outputs = {-11};
      other.sample_times(2,:) = rates(j-2,:);
      body.blocks(6) = body.blocks(2); body.blocks(6).value = other;
      body.edges = [body.edges; 1 1 6 1; 4 1 6 2; 6 1 5 2];
    endif
    models{j} = model;
    models{j}.blocks(2).value = body;
  endfor
endfunction

function model = wrap_signal (sub, values)
  model = wrap_step_model(sub,[0 0 0]);
  model.blocks(1).type='Inport'; model.blocks(1).value=1;
  model.inputs={ob_input_signal((0:numel(values)-1)*.25,values(:))};
endfunction

function model = wrap_step_model (sub, step_val)
  model.blocks = struct ( ...
    'type', {'Step', 'Subsystem', 'Scope'}, ...
    'value', {step_val, sub, []}, ...
    'name', {'Step', 'DUT', 'Scope'}, ...
    'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
  model.edges = [1 1 2 1; 2 1 3 1];
endfunction

function model = wrap_time_model (sub)
  model.blocks = struct ( ...
    'type', {'Time', 'Subsystem', 'Scope'}, ...
    'value', {[], sub, []}, ...
    'name', {'Time', 'DUT', 'Scope'}, ...
    'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
  model.edges = [1 1 2 1; 2 1 3 1];
endfunction
