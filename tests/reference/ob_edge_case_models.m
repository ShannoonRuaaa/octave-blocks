function varargout = ob_edge_case_models (varargin)
  % Shared edge-case models for the live Simulink accuracy check.  The same
  % construction code runs in MATLAB/Simulink (the producer
  % reference_ob_simulink_edge_cases.m) and in Octave Blocks
  % (test_ob_simulink_edge_cases.m), so nothing is transcribed by hand.
  % Written in the syntax both languages accept (end, ~, % comments, no
  % default arguments, no += or ++); Simulink-only calls sit in guarded
  % branches.
  %
  %   cases = ob_edge_case_models ()
  %       The case table, a struct array with fields
  %         id           case id (also the model name suffix)
  %         group        'A' ... 'M' (doc/REFERENCE_EVIDENCE.md lists them)
  %         description  what the case exercises
  %         hint         expected class before recording: 'N(tol)' agreement,
  %                      'D' documented difference, 'E' error parity, or a
  %                      combination such as 'E/D' when either is plausible
  %         action       'sim', 'linmod' or 'add_block' (the build alone)
  %         octave       'run', or 'skip' for Simulink-only cases (too
  %                      expensive in Octave, or not expressible there)
  %         ops          construction steps (see build below)
  %         config       model parameter/value pairs for set_param
  %         output_times specified output times ([] for the solver grid)
  %         timespan     a sim(model, timespan) argument ([] for none)
  %         linmod       {x, u} operating point for linmod ({} = default)
  %   settings = ob_edge_case_models ('build', id, model)
  %       Adds the blocks and lines of case id to the loaded, empty system
  %       model, sets its configuration (SaveFormat StructureWithTime,
  %       ReturnWorkspaceOutputs on, then the case's solver, step,
  %       tolerance and time settings; the default_ cases set only
  %       StopTime) and returns the settings sim needs (output_times,
  %       timespan, linmod, config).  Workspace data (ExternalInput, From
  %       Workspace) is assigned in the base workspace.
  %   r = ob_edge_case_models ('run', id)
  %       Creates the system obedge_<id>, builds it, runs the case's action
  %       and closes the system again (close_system (name, 0)).  r holds
  %       group, description, hint, action, model, solver (the case's
  %       Solver, or the solver the run reports when the case sets none),
  %       ok, error,
  %       identifier, causes, warnings, warning_ids, t, y (one column per
  %       output element: ports in order, a matrix port column-major),
  %       y_size (jsonencode flattens a vector), y_nonfinite (index: the
  %       column-major positions of NaN and Inf in y, which jsonencode
  %       writes as null; text: their values as %.17g), y_signbit (restores
  %       -0), y_class (classes of the ports), ports (width, dimensions,
  %       class per port), extra (linmod A/B/C/D; solver and fixed step
  %       reported by the run; in Octave, y_imag_text when the output is
  %       complex) and seconds.  Only non-finite elements are written as
  %       text, so ob_reference_drift compares every finite value with its
  %       numeric tolerance.
  %   d = ob_edge_case_models ('defaults', model)
  %       Dialog parameter values of five library blocks (Discrete/Delay,
  %       Commonly Used Blocks/Delay, Discrete/Memory, Sources/From
  %       Workspace, Discrete/Discrete FIR Filter) added to a scratch
  %       system named model.
  %
  % SaveFormat is StructureWithTime rather than Array because Simulink's
  % Array format cannot hold matrix-valued Out1 ports (doc/SIMULINK_API.md,
  % Differences from Simulink); the run flattens the structure into y.
  % Octave Blocks' sim rejects OutputOption/OutputTimes, so specified
  % output times are passed to sim as a time vector in Octave and set as
  % OutputTimes in Simulink. Simulink also requires explicit matrix Inport
  % dimensions and the Rounding Function block for round(u). The Simulink
  % Fcn syntax probe is retained in extra.fcn_probe for each round case.
  % Model names are fixed (obedge_<id>), so error messages are
  % stable.  To add a case, add it to the table below, rerun the producer in
  % MATLAB and add its expectation to test_ob_simulink_edge_cases.m
  % (CONTRIBUTING.md).
  if nargin == 0
    varargout{1} = case_table ();
    return;
  end
  switch varargin{1}
    case 'build'
      varargout{1} = build_case (find_case (varargin{2}), varargin{3});
    case 'run'
      c = find_case (varargin{2});
      r = run_case (c);
      if ~is_octave () && strncmp (c.id, 'math_round_', 11)
        % Keep the original Fcn parser result separate from the value check.
        c.ops{2} = B(lib('fcn'), 'Blk', 'Expr', 'round(u)');
        probe = run_case (c);
        r.extra.fcn_probe = struct ('ok', probe.ok, 'identifier', probe.identifier, ...
                                   'error', probe.error, 'y', probe.y, 'y_signbit', probe.y_signbit);
      end
      varargout{1} = r;
    case 'defaults'
      varargout{1} = library_defaults (varargin{2});
    case 'model'
      varargout{1} = model_name (varargin{2});
    otherwise
      error ('ob_edge_case_models:usage', ...
             'ob_edge_case_models: unknown mode "%s" (build, run, defaults or model)', varargin{1});
  end
end

% --- Case table ---------------------------------------------------------

function cases = case_table ()
  list = {};
  list = group_a (list);
  list = group_b (list);
  list = group_c (list);
  list = group_d (list);
  list = group_e (list);
  list = group_f (list);
  list = group_g (list);
  list = group_h (list);
  list = group_i (list);
  list = group_j (list);
  list = group_k (list);
  list = group_l (list);
  list = group_m (list);
  cases = [list{:}];
  ids = {cases.id};
  if numel (unique (ids)) ~= numel (ids)
    error ('ob_edge_case_models:duplicateId', 'ob_edge_case_models: duplicate case ids');
  end
end

function list = group_a (list)
  % A. Saturation, Dead Zone and Switch: limits, edges, signed zeros,
  % non-finite signals and zero crossings at sample instants.
  g = 'A';
  sat = lib ('sat');
  list{end+1} = mk ('sat_equal_limits', g, 'N(0)', 'Saturation with UpperLimit == LowerLimit (0.3) on a clock', ...
      {B(lib('clock'), 'Clk'); B(sat, 'Sat', 'UpperLimit', '0.3', 'LowerLimit', '0.3'); B(lib('out'), 'Out1'); ...
       L('Clk/1', 'Sat/1'); L('Sat/1', 'Out1/1')}, fixed (0.25, 0, 1.5));
  list{end+1} = mk ('sat_at_limits', g, 'N(0)', 'Ramp samples exactly at the limits -0.25 and 0.5', ...
      {B(lib('ramp'), 'Rmp', 'slope', '1', 'start', '0', 'InitialOutput', '-0.5'); ...
       B(sat, 'Sat', 'UpperLimit', '0.5', 'LowerLimit', '-0.25'); B(lib('out'), 'Out1'); B(lib('out'), 'Out2'); ...
       L('Rmp/1', 'Sat/1'); L('Sat/1', 'Out1/1'); L('Rmp/1', 'Out2/1')}, fixed (0.25, 0, 1.5));
  list{end+1} = mk ('sat_inf_upper', g, 'E/D', 'Saturation with UpperLimit inf', ...
      clock_through (B(sat, 'Blk', 'UpperLimit', 'inf', 'LowerLimit', '0.5')), fixed (0.25, 0, 1));
  list{end+1} = mk ('sat_neg_inf_lower', g, 'E/D', 'Saturation with LowerLimit -inf', ...
      clock_through (B(sat, 'Blk', 'UpperLimit', '0.5', 'LowerLimit', '-inf')), fixed (0.25, 0, 1));
  list{end+1} = mk ('sat_lower_gt_upper', g, 'E', 'Saturation with LowerLimit 1 > UpperLimit 0', ...
      clock_through (B(sat, 'Blk', 'UpperLimit', '0', 'LowerLimit', '1')), fixed (0.25, 0, 1));
  list{end+1} = mk ('sat_vector_limits', g, 'E/D', 'Vector input [-2 1 5] with vector limits', ...
      const_through ('[-2 1 5]', B(sat, 'Blk', 'UpperLimit', '[1 2 3]', 'LowerLimit', '[-1 0 1]')), fixed (0.5, 0, 1));
  list{end+1} = mk ('sat_vector_limits_scalar_in', g, 'E/D', 'Scalar clock input with vector limits', ...
      clock_through (B(sat, 'Blk', 'UpperLimit', '[0.5 1]', 'LowerLimit', '[0 0.25]')), fixed (0.25, 0, 1));

  dz = lib ('deadzone');
  ramp = B(lib('ramp'), 'Rmp', 'slope', '1', 'start', '0', 'InitialOutput', '-1');
  list{end+1} = mk ('dz_edges', g, 'N(0)', 'Ramp samples exactly at both Dead Zone edges -0.5 and 0.5', ...
      {ramp; B(dz, 'DZ', 'LowerValue', '-0.5', 'UpperValue', '0.5'); B(lib('out'), 'Out1'); B(lib('out'), 'Out2'); ...
       L('Rmp/1', 'DZ/1'); L('DZ/1', 'Out1/1'); L('Rmp/1', 'Out2/1')}, fixed (0.25, 0, 2));
  list{end+1} = mk ('dz_zero_width', g, 'N(0)', 'Dead Zone of zero width (LowerValue = UpperValue = 0)', ...
      {ramp; B(dz, 'DZ', 'LowerValue', '0', 'UpperValue', '0'); B(lib('out'), 'Out1'); ...
       L('Rmp/1', 'DZ/1'); L('DZ/1', 'Out1/1')}, fixed (0.25, 0, 2));
  list{end+1} = mk ('dz_inverted', g, 'E/D', 'Dead Zone with LowerValue 0.5 > UpperValue -0.5', ...
      {ramp; B(dz, 'DZ', 'LowerValue', '0.5', 'UpperValue', '-0.5'); B(lib('out'), 'Out1'); ...
       L('Rmp/1', 'DZ/1'); L('DZ/1', 'Out1/1')}, fixed (0.25, 0, 2));

  % Switch criteria grid: u1 = 1, u3 = 3, u2 in {-1, -0, 0, eps, 1},
  % Threshold in {0, 1}, three criteria.
  criteria = {'u2 >= Threshold', 'u2 > Threshold', 'u2 ~= 0'};
  criteria_ids = {'ge', 'gt', 'ne'};
  thresholds = {'0', '1'};
  controls = {'-1', '-0', '0', 'eps', '1'};
  control_ids = {'m1', 'mz', 'z', 'eps', 'p1'};
  for a = 1:numel (criteria)
    for b = 1:numel (thresholds)
      for k = 1:numel (controls)
        id = sprintf ('sw_%s_t%s_%s', criteria_ids{a}, thresholds{b}, control_ids{k});
        list{end+1} = mk (id, g, 'N(0)', sprintf ('Switch "%s", Threshold %s, u2 = %s', ...
                                                  criteria{a}, thresholds{b}, controls{k}), ...
            switch_ops (controls{k}, criteria{a}, thresholds{b}), fixed (0.5, 0, 1)); %#ok<AGROW>
      end
    end
  end
  list{end+1} = mk ('sw_vector_u2', g, 'N(0)', 'Switch u2 >= 0 with vector control [-1 0 1]', ...
      switch_ops ('[-1 0 1]', 'u2 >= Threshold', '0'), fixed (0.5, 0, 1));
  list{end+1} = mk ('sw_nan_threshold', g, 'E/D', 'Switch with Threshold NaN', ...
      switch_ops ('0', 'u2 >= Threshold', 'NaN'), fixed (0.5, 0, 1));

  % Vector signals: elementwise limits, edges and criteria (in Octave
  % Blocks these take the general evaluation path, not the scalar one).
  list{end+1} = mk ('sat_vector_in', g, 'N(0)', 'Vector [-2 -0.25 0 0.5 2] into Saturation(-0.25, 0.5)', ...
      const_through ('[-2 -0.25 0 0.5 2]', B(sat, 'Blk', 'UpperLimit', '0.5', 'LowerLimit', '-0.25')), fixed (0.5, 0, 1));
  list{end+1} = mk ('dz_vector_in', g, 'N(0)', 'Vector [-1 -0.5 0 0.5 1] into Dead Zone(-0.5, 0.5)', ...
      const_through ('[-1 -0.5 0 0.5 1]', B(dz, 'Blk', 'LowerValue', '-0.5', 'UpperValue', '0.5')), fixed (0.5, 0, 1));
  for a = 1:numel (criteria)
    list{end+1} = mk (sprintf ('sw_vec_%s', criteria_ids{a}), g, 'N(0)', ...
        sprintf ('Switch "%s", Threshold 0, vector data [1 2 3]/[4 5 6], vector control [-1 0 1]', criteria{a}), ...
        switch_vector_ops (criteria{a}), fixed (0.5, 0, 1)); %#ok<AGROW>
  end
  list{end+1} = with_times (mk ('zc_sat_vector_ode45', g, 'N(1e-9)', ...
      'Clock -> Gain [1;2] -> Saturation(-1, 0.5) -> Integrator, ode45 EnableAll (two crossings)', ...
      {B(lib('clock'), 'Clk'); B(lib('gain'), 'G', 'Gain', '[1;2]'); ...
       B(sat, 'Sat', 'UpperLimit', '0.5', 'LowerLimit', '-1'); B(lib('int'), 'Int', 'InitialCondition', '[0;0]'); ...
       B(lib('out'), 'Out1'); L('Clk/1', 'G/1'); L('G/1', 'Sat/1'); L('Sat/1', 'Int/1'); L('Int/1', 'Out1/1')}, ...
      variable ('ode45', 1e-10, 1e-12, 0, 1, 'EnableAll')), 0:0.1:1);

  % NaN and Inf produced inside the model (Constant NaN/Inf is not used).
  div00 = {B(lib('const'), 'Z1', 'Value', '0'); B(lib('const'), 'Z2', 'Value', '0'); B(lib('divide'), 'Src'); ...
           L('Z1/1', 'Src/1'); L('Z2/1', 'Src/2')};
  log0 = {B(lib('const'), 'Z1', 'Value', '0'); B(lib('math'), 'Src', 'Operator', 'log'); L('Z1/1', 'Src/1')};
  div10 = {B(lib('const'), 'Z1', 'Value', '1'); B(lib('const'), 'Z2', 'Value', '0'); B(lib('divide'), 'Src'); ...
           L('Z1/1', 'Src/1'); L('Z2/1', 'Src/2')};
  list{end+1} = mk ('nan_sat', g, 'E/D', 'NaN (0/0) into Saturation', ...
      source_into (div00, B(sat, 'Blk')), fixed (0.5, 0, 1));
  list{end+1} = mk ('nan_dz', g, 'E/D', 'NaN (0/0) into Dead Zone', ...
      source_into (div00, B(dz, 'Blk')), fixed (0.5, 0, 1));
  list{end+1} = mk ('nan_sw_data', g, 'E/D', 'NaN (0/0) on the Switch data input it passes', ...
      [div00; {B(lib('const'), 'U2', 'Value', '1'); B(lib('const'), 'U3', 'Value', '3'); ...
               B(lib('switch'), 'Sw', 'Criteria', 'u2 >= Threshold', 'Threshold', '0'); B(lib('out'), 'Out1'); ...
               L('Src/1', 'Sw/1'); L('U2/1', 'Sw/2'); L('U3/1', 'Sw/3'); L('Sw/1', 'Out1/1')}], fixed (0.5, 0, 1));
  list{end+1} = mk ('nan_sw_ctrl', g, 'E/D', 'NaN (0/0) as the Switch control', ...
      [div00; {B(lib('const'), 'U1', 'Value', '1'); B(lib('const'), 'U3', 'Value', '3'); ...
               B(lib('switch'), 'Sw', 'Criteria', 'u2 >= Threshold', 'Threshold', '0'); B(lib('out'), 'Out1'); ...
               L('U1/1', 'Sw/1'); L('Src/1', 'Sw/2'); L('U3/1', 'Sw/3'); L('Sw/1', 'Out1/1')}], fixed (0.5, 0, 1));
  list{end+1} = mk ('nan_inf_sat', g, 'E/D', '-Inf (log 0) into Saturation', ...
      source_into (log0, B(sat, 'Blk')), fixed (0.5, 0, 1));
  list{end+1} = mk ('nan_inf_dz', g, 'E/D', '-Inf (log 0) into Dead Zone', ...
      source_into (log0, B(dz, 'Blk')), fixed (0.5, 0, 1));
  list{end+1} = mk ('nan_inf_div_sat', g, 'E/D', 'Inf (1/0) into Saturation', ...
      source_into (div10, B(sat, 'Blk')), fixed (0.5, 0, 1));
  list{end+1} = mk ('nan_inf_sw_ctrl', g, 'E/D', '-Inf (log 0) as the Switch control', ...
      [log0; {B(lib('const'), 'U1', 'Value', '1'); B(lib('const'), 'U3', 'Value', '3'); ...
              B(lib('switch'), 'Sw', 'Criteria', 'u2 >= Threshold', 'Threshold', '0'); B(lib('out'), 'Out1'); ...
              L('U1/1', 'Sw/1'); L('Src/1', 'Sw/2'); L('U3/1', 'Sw/3'); L('Sw/1', 'Out1/1')}], fixed (0.5, 0, 1));

  % Zero crossings exactly at a sample instant (t = 0.5).
  zc_sat = {B(lib('clock'), 'Clk'); B(sat, 'Sat', 'UpperLimit', '0.5', 'LowerLimit', '-1'); ...
            B(lib('int'), 'Int', 'InitialCondition', '0'); B(lib('out'), 'Out1'); ...
            L('Clk/1', 'Sat/1'); L('Sat/1', 'Int/1'); L('Int/1', 'Out1/1')};
  zc_sw = {B(lib('clock'), 'Clk'); B(lib('const'), 'U1', 'Value', '1'); B(lib('const'), 'U3', 'Value', '0'); ...
           B(lib('switch'), 'Sw', 'Criteria', 'u2 >= Threshold', 'Threshold', '0.5'); ...
           B(lib('int'), 'Int', 'InitialCondition', '0'); B(lib('out'), 'Out1'); ...
           L('U1/1', 'Sw/1'); L('Clk/1', 'Sw/2'); L('U3/1', 'Sw/3'); L('Sw/1', 'Int/1'); L('Int/1', 'Out1/1')};
  list{end+1} = with_times (mk ('zc_sat_ode45', g, 'N(1e-9)', ...
      'Clock -> Saturation(-1, 0.5) -> Integrator, ode45 EnableAll; y(1) = 0.375', zc_sat, ...
      variable ('ode45', 1e-10, 1e-12, 0, 1, 'EnableAll')), 0:0.1:1);
  list{end+1} = with_times (mk ('zc_switch_ode45', g, 'N(1e-9)', ...
      'Clock -> Switch(Threshold 0.5) -> Integrator, ode45 EnableAll; y(1) = 0.5', zc_sw, ...
      variable ('ode45', 1e-10, 1e-12, 0, 1, 'EnableAll')), 0:0.1:1);
  list{end+1} = mk ('zc_sat_ode4', g, 'N(1e-12)', 'Clock -> Saturation(-1, 0.5) -> Integrator, ode4 h 0.1', ...
      zc_sat, fixed (0.1, 0, 1));
  list{end+1} = mk ('zc_switch_ode4', g, 'D', 'Clock -> Switch(Threshold 0.5) -> Integrator, ode4 h 0.1 (switch on the grid)', ...
      zc_sw, fixed (0.1, 0, 1));
end

function list = group_b (list)
  % B. Sources and the time grid.
  g = 'B';
  step_ops = @(time) {B(lib('step'), 'Stp', 'Time', time, 'Before', '0', 'After', '1'); ...
                      B(lib('int'), 'Int', 'InitialCondition', '0'); B(lib('out'), 'Out1'); B(lib('out'), 'Out2'); ...
                      L('Stp/1', 'Out1/1'); L('Stp/1', 'Int/1'); L('Int/1', 'Out2/1')};
  list{end+1} = mk ('step_t0', g, 'N(1e-12)', 'Step at Time 0 into Out1 and an Integrator', step_ops ('0'), fixed (0.25, 0, 2));
  list{end+1} = mk ('step_at_stop', g, 'N(1e-12)', 'Step at Time = StopTime (2)', step_ops ('2'), fixed (0.25, 0, 2));
  list{end+1} = mk ('step_after_stop', g, 'N(1e-12)', 'Step at Time 3 > StopTime', step_ops ('3'), fixed (0.25, 0, 2));
  list{end+1} = mk ('step_before_start', g, 'N(1e-12)', 'Step at Time 0.5 < StartTime 1', step_ops ('0.5'), fixed (0.25, 1, 3));

  clock_int = {B(lib('clock'), 'Clk'); B(lib('const'), 'One', 'Value', '1'); B(lib('int'), 'Int', 'InitialCondition', '0'); ...
               B(lib('out'), 'Out1'); B(lib('out'), 'Out2'); L('Clk/1', 'Out1/1'); L('One/1', 'Int/1'); L('Int/1', 'Out2/1')};
  list{end+1} = mk ('grid_stop_not_multiple', g, 'N(0)/D', 'StopTime 1.05 with h 0.1 (tout and the last step)', ...
      clock_int, fixed (0.1, 0, 1.05));
  list{end+1} = mk ('grid_h_not_divisor', g, 'N(0)/D', 'StopTime 1 with h 0.3', clock_int, fixed (0.3, 0, 1));
  list{end+1} = mk ('grid_h_gt_span', g, 'N(0)/D', 'FixedStep 2 > span 1', clock_int, fixed (2, 0, 1));
  list{end+1} = mk ('grid_start_eq_stop', g, 'N(0)', 'StartTime == StopTime == 1', clock_int, fixed (0.25, 1, 1));
  c = mk ('grid_timespan_scalar', g, 'N(0)/D', 'sim (model, 2) with StopTime 10', clock_int, fixed (0.25, 0, 10));
  c.timespan = 2;
  list{end+1} = c;
  counter = counter_ops ('0.3');
  list{end+1} = mk ('grid_discrete_auto', g, 'N(0)', 'Discrete-only counter (Ts 0.3), FixedStepAuto, FixedStep auto', ...
      [counter; {B(lib('out'), 'Out1'); L('Cnt/1', 'Out1/1')}], fixed_auto ('FixedStepAuto', 0, 1.5));
  list{end+1} = mk ('grid_discrete_auto_ode4', g, 'N(0)', 'Discrete-only counter (Ts 0.3), ode4, FixedStep auto', ...
      [counter; {B(lib('out'), 'Out1'); L('Cnt/1', 'Out1/1')}], fixed_auto ('ode4', 0, 1.5));
  list{end+1} = mk ('grid_large_origin', g, 'N(1e-9 rel)', 'StartTime 1e6, h 0.1, StopTime 1e6 + 1', ...
      clock_int, fixed (0.1, 1e6, 1e6 + 1));
  list{end+1} = with_times (mk ('grid_output_times_beyond', g, 'D', ...
      'OutputTimes [0 0.5 0.7 2] beyond StopTime 1 (ode45)', clock_int, variable ('ode45', 1e-10, 1e-12, 0, 1, '')), ...
      [0 0.5 0.7 2]);
end

function list = group_c (list)
  % C. Transport Delay.
  g = 'C';
  td = lib ('td');
  td_ops = @(delay, initial) {B(lib('clock'), 'Clk'); B(td, 'TD', 'DelayTime', delay, 'InitialOutput', initial); ...
                              B(lib('int'), 'Int', 'InitialCondition', '0'); B(lib('out'), 'Out1'); B(lib('out'), 'Out2'); ...
                              L('Clk/1', 'TD/1'); L('TD/1', 'Out1/1'); L('TD/1', 'Int/1'); L('Int/1', 'Out2/1')};
  list{end+1} = mk ('td_zero_delay', g, 'E/D', 'DelayTime 0', td_ops ('0', '5'), fixed (0.1, 0, 1));
  list{end+1} = mk ('td_negative_delay', g, 'E', 'DelayTime -1', td_ops ('-1', '5'), fixed (0.1, 0, 1));
  list{end+1} = mk ('td_beyond_horizon', g, 'N(0)', 'DelayTime 5 beyond StopTime 2: InitialOutput 3 throughout', ...
      td_ops ('5', '3'), fixed (0.1, 0, 2));
  list{end+1} = mk ('td_delay_eq_h', g, 'D/N(1e-12)', 'DelayTime = h = 0.1', td_ops ('0.1', '0'), fixed (0.1, 0, 1));
  list{end+1} = mk ('td_delay_eq_3h', g, 'D/N(1e-12)', 'DelayTime = 3h = 0.3', td_ops ('0.3', '0'), fixed (0.1, 0, 1));
  list{end+1} = mk ('td_quadratic_offgrid', g, 'D/N(1e-12)', ...
      'Clock^2 delayed by 0.25 (between the h = 0.1 samples): history interpolation', ...
      {B(lib('clock'), 'Clk'); B(lib('product'), 'Sq', 'Inputs', '2'); ...
       B(td, 'TD', 'DelayTime', '0.25', 'InitialOutput', '0'); B(lib('out'), 'Out1'); ...
       L('Clk/1', 'Sq/1'); L('Clk/1', 'Sq/2'); L('Sq/1', 'TD/1'); L('TD/1', 'Out1/1')}, fixed (0.1, 0, 1));
  list{end+1} = mk ('td_matrix_ic', g, 'D/N(1e-12)', 'Matrix signal with matrix InitialOutput [1 2;3 4]', ...
      {B(lib('clock'), 'Clk'); B(lib('gain'), 'G', 'Gain', '[1 2;3 4]'); ...
       B(td, 'TD', 'DelayTime', '0.2', 'InitialOutput', '[1 2;3 4]'); B(lib('out'), 'Out1'); ...
       L('Clk/1', 'G/1'); L('G/1', 'TD/1'); L('TD/1', 'Out1/1')}, fixed (0.1, 0, 0.5));
end

function list = group_d (list)
  % D. States: matrix initial conditions, limits, discrete offsets, Delay
  % and Memory.
  g = 'D';
  int_matrix = {B(lib('const'), 'U', 'Value', '[1 -1;0.5 2]'); B(lib('int'), 'Int', 'InitialCondition', '[1 2;3 4]'); ...
                B(lib('out'), 'Out1'); L('U/1', 'Int/1'); L('Int/1', 'Out1/1')};
  list{end+1} = mk ('int_matrix_ic_ode4', g, 'N(1e-12)', 'Integrator with matrix IC [1 2;3 4], ode4', ...
      int_matrix, fixed (0.25, 0, 1));
  list{end+1} = with_times (mk ('int_matrix_ic_ode45', g, 'N(1e-8)', 'Integrator with matrix IC [1 2;3 4], ode45', ...
      int_matrix, variable ('ode45', 1e-10, 1e-12, 0, 1, '')), 0:0.25:1);
  list{end+1} = mk ('int_limit_equal', g, 'N(0)/D', 'Integrator LimitOutput with upper == lower == 0.5', ...
      const_through ('1', B(lib('int'), 'Blk', 'InitialCondition', '0', 'LimitOutput', 'on', ...
                            'UpperSaturationLimit', '0.5', 'LowerSaturationLimit', '0.5')), fixed (0.25, 0, 1));
  list{end+1} = mk ('int_limit_inf', g, 'N(1e-12)/E', 'Integrator LimitOutput with explicit -inf/inf limits', ...
      const_through ('-1', B(lib('int'), 'Blk', 'InitialCondition', '0', 'LimitOutput', 'on', ...
                             'UpperSaturationLimit', 'inf', 'LowerSaturationLimit', '-inf')), fixed (0.25, 0, 1));
  list{end+1} = mk ('int_limit_upper_inf', g, 'N(1e-12)/E', 'Integrator limits [0, inf] reached from IC 1', ...
      const_through ('-1', B(lib('int'), 'Blk', 'InitialCondition', '1', 'LimitOutput', 'on', ...
                             'UpperSaturationLimit', 'inf', 'LowerSaturationLimit', '0')), fixed (0.25, 0, 2));
  list{end+1} = mk ('ud_matrix_ic', g, 'N(0)', 'Unit Delay with matrix IC [1 2;3 4], Ts 0.25', ...
      const_through ('[5 6;7 8]', B(lib('ud'), 'Blk', 'InitialCondition', '[1 2;3 4]', 'SampleTime', '0.25')), ...
      fixed (0.25, 0, 1));
  list{end+1} = mk ('ud_offset', g, 'N(0)', 'Discrete counter through a Unit Delay with SampleTime [0.5 0.3]', ...
      [counter_ops('[0.5 0.3]'); {B(lib('out'), 'Out1'); L('Cnt/1', 'Out1/1')}], fixed_auto ('FixedStepAuto', 0, 2));
  list{end+1} = mk ('dti_offset', g, 'N(0)', 'Discrete-Time Integrator with SampleTime [0.4 0.1] at the root', ...
      const_through ('1', B(lib('dti'), 'Blk', 'InitialCondition', '0', 'SampleTime', '[0.4 0.1]')), ...
      fixed_auto ('FixedStepAuto', 0, 2));
  list{end+1} = mk ('dly_length3', g, 'N(0)', 'Discrete/Delay DelayLength 3, InitialCondition -1, on a counter', ...
      [counter_ops('0.25'); {B(lib('delay'), 'Dly', 'DelayLength', '3', 'InitialCondition', '-1', 'SampleTime', '0.25'); ...
                              B(lib('out'), 'Out1'); B(lib('out'), 'Out2'); ...
                              L('Cnt/1', 'Dly/1'); L('Dly/1', 'Out1/1'); L('Cnt/1', 'Out2/1')}], ...
      fixed_auto ('FixedStepAuto', 0, 2));
  list{end+1} = mk ('dly_length0', g, 'E/D', 'Discrete/Delay DelayLength 0', ...
      [counter_ops('0.25'); {B(lib('delay'), 'Dly', 'DelayLength', '0', 'InitialCondition', '-1', 'SampleTime', '0.25'); ...
                              B(lib('out'), 'Out1'); L('Cnt/1', 'Dly/1'); L('Dly/1', 'Out1/1')}], ...
      fixed_auto ('FixedStepAuto', 0, 1));
  list{end+1} = mk ('mem_counter', g, 'N(0)', 'Memory (InitialCondition 5) on a discrete counter', ...
      [counter_ops('0.25'); {B(lib('memory'), 'Mem', 'InitialCondition', '5'); B(lib('out'), 'Out1'); ...
                              L('Cnt/1', 'Mem/1'); L('Mem/1', 'Out1/1')}], fixed_auto ('FixedStepAuto', 0, 1.5));
  list{end+1} = mk ('mem_continuous', g, 'D', 'Memory after an Integrator (a model with continuous states)', ...
      {B(lib('const'), 'U', 'Value', '1'); B(lib('int'), 'Int', 'InitialCondition', '0'); ...
       B(lib('memory'), 'Mem', 'InitialCondition', '5'); B(lib('out'), 'Out1'); ...
       L('U/1', 'Int/1'); L('Int/1', 'Mem/1'); L('Mem/1', 'Out1/1')}, fixed (0.25, 0, 1));
end

function list = group_e (list)
  % E. Solvers: stiffness, substituted solvers, tolerance extremes and
  % default settings.
  g = 'E';
  stiff = {B(lib('step'), 'Stp', 'Time', '0', 'Before', '0', 'After', '1'); ...
           B(lib('ss'), 'SS', 'A', '[-1 0;0 -1e4]', 'B', '[1;1e4]', 'C', '[1 1]', 'D', '0'); ...
           B(lib('out'), 'Out1'); L('Stp/1', 'SS/1'); L('SS/1', 'Out1/1')};
  list{end+1} = with_times (mk ('stiff_ss_ode15s', g, 'N(1e-6)', ...
      'Stiff State-Space diag(-1, -1e4), unit step, ode15s; exact 2 - exp(-t) - exp(-1e4 t)', stiff, ...
      variable ('ode15s', 1e-8, 1e-10, 0, 1, '')), 0:0.01:1);
  % ode45 on the stiff system takes about a minute in Octave Blocks.
  c = with_times (mk ('stiff_ss_ode45', g, 'N(1e-6)', ...
      'Stiff State-Space diag(-1, -1e4), unit step, ode45 (Simulink only; checked against exact)', stiff, ...
      variable ('ode45', 1e-8, 1e-10, 0, 1, '')), 0:0.01:1);
  c.octave = 'skip';
  list{end+1} = c;

  vdp = vdp_ops ('100');
  list{end+1} = with_times (mk ('vdp_ode15s', g, 'N(1e-4)', 'Van der Pol mu = 100, x(0) = [2 0], ode15s, stop 20', ...
      vdp, variable ('ode15s', 1e-8, 1e-10, 0, 20, '')), 0:0.5:20);
  c = with_times (mk ('vdp_ode45', g, 'N(1e-4)', ...
      'Van der Pol mu = 100 under ode45 (Simulink only; checked against vdp_ode15s)', ...
      vdp, variable ('ode45', 1e-8, 1e-10, 0, 20, '')), 0:0.5:20);
  c.octave = 'skip';
  list{end+1} = c;

  first_order = {B(lib('step'), 'Stp', 'Time', '0', 'Before', '0', 'After', '1'); ...
                 B(lib('tf'), 'TF', 'Numerator', '1', 'Denominator', '[1 1]'); B(lib('out'), 'Out1'); ...
                 L('Stp/1', 'TF/1'); L('TF/1', 'Out1/1')};
  solvers = {'ode45', 'ode23', 'ode113', 'ode15s', 'ode23s', 'ode23t', 'ode23tb', 'VariableStepAuto'};
  for k = 1:numel (solvers)
    list{end+1} = with_times (mk (['solver_' lower(solvers{k})], g, 'N(1e-6)', ...
        sprintf ('1/(s+1) unit step under %s at RelTol 1e-10; exact 1 - exp(-t)', solvers{k}), first_order, ...
        variable (solvers{k}, 1e-10, 1e-12, 0, 2, '')), 0:0.1:2); %#ok<AGROW>
  end
  list{end+1} = mk ('solver_fixedstepauto', g, 'N(1e-6)', '1/(s+1) unit step under FixedStepAuto (FixedStep auto)', ...
      first_order, fixed_auto ('FixedStepAuto', 0, 2));
  list{end+1} = with_times (mk ('tol_tight', g, 'N(1e-6)', 'ode45 at RelTol 1e-15, AbsTol 1e-20', first_order, ...
      variable ('ode45', 1e-15, 1e-20, 0, 2, '')), 0:0.1:2);
  list{end+1} = with_times (mk ('tol_loose', g, 'N(1e-2)', 'ode45 at RelTol 1e-2, AbsTol 1e-6', first_order, ...
      variable ('ode45', 1e-2, 1e-6, 0, 2, '')), 0:0.1:2);
  c = with_times (mk ('tol_maxstep_tiny', g, 'N(1e-6)', 'ode45 with MaxStep 1e-6 (Simulink only; checked against exact)', ...
      first_order, [variable('ode45', 1e-8, 1e-10, 0, 0.05, ''), {'MaxStep', '1e-6'}]), 0:0.01:0.05);
  c.octave = 'skip';
  list{end+1} = c;
  list{end+1} = mk ('default_tf', g, 'N(1e-3 rel)', '1/(s+1) unit step with default solver settings (StopTime 10)', ...
      first_order, {'StopTime', '10'});
  list{end+1} = mk ('default_sine_int', g, 'N(1e-3 rel)', 'Sine Wave -> Integrator with default solver settings', ...
      {B(lib('sine'), 'Sin'); B(lib('int'), 'Int', 'InitialCondition', '0'); B(lib('out'), 'Out1'); ...
       L('Sin/1', 'Int/1'); L('Int/1', 'Out1/1')}, {'StopTime', '10'});
end

function list = group_f (list)
  % F. Root external inputs and From Workspace.
  g = 'F';
  in_int = {B(lib('in'), 'In1'); B(lib('int'), 'Int', 'InitialCondition', '0'); B(lib('out'), 'Out1'); B(lib('out'), 'Out2'); ...
            L('In1/1', 'Out1/1'); L('In1/1', 'Int/1'); L('Int/1', 'Out2/1')};
  in_only = {B(lib('in'), 'In1'); B(lib('out'), 'Out1'); L('In1/1', 'Out1/1')};
  ext = @(data) {'LoadExternalInput', 'on', 'ExternalInput', data};
  list{end+1} = mk ('ext_ode4', g, 'N(1e-12)', 'Root In1 [0 0;0.5 1;1 0.5] into Out1 and an Integrator, ode4 h 0.25', ...
      in_int, [fixed(0.25, 0, 1), ext('[0 0;0.5 1;1 0.5]')]);
  list{end+1} = with_times (mk ('ext_ode45', g, 'N(1e-9)', 'Root In1 [0 0;0.5 1;1 0.5] into Out1 and an Integrator, ode45', ...
      in_int, [variable('ode45', 1e-10, 1e-12, 0, 1, ''), ext('[0 0;0.5 1;1 0.5]')]), 0:0.25:1);
  list{end+1} = mk ('ext_single_sample', g, 'N(0)', 'ExternalInput with one sample [0.3 5]', ...
      in_only, [fixed(0.25, 0, 1), ext('[0.3 5]')]);
  list{end+1} = mk ('ext_extrapolation', g, 'N(1e-12)', 'ExternalInput [0.2 0;0.5 1]: linear extrapolation on both sides', ...
      in_only, [fixed(0.1, 0, 1), ext('[0.2 0;0.5 1]')]);
  list{end+1} = mk ('ext_repeated_time', g, 'N(1e-12)/D', 'ExternalInput with a repeated timestamp (jump at 0.5)', ...
      in_int, [fixed(0.25, 0, 1), ext('[0 0;0.5 0;0.5 1;1 1]')]);
  values = cat (3, [1 2;3 4], [5 6;7 8]);
  matrix_input = in_only;
  if ~is_octave ()
    % Simulink needs an explicit matrix width at this otherwise unconstrained
    % root Inport. Octave Blocks derives the width from signals.dimensions.
    matrix_input{1} = B(lib('in'), 'In1', 'PortDimensions', '[2 2]');
  end
  list{end+1} = mk ('ext_struct_matrix', g, 'N(1e-12)', 'ExternalInput structure with dimensions [2 2]', ...
      [{V('obedge_u', struct ('time', [0;1], 'signals', struct ('values', values, 'dimensions', [2 2])))}; matrix_input], ...
      [fixed(0.25, 0, 1), ext('obedge_u')]);
  list{end+1} = mk ('ext_untimed_struct', g, 'E/D', 'ExternalInput structure without time', ...
      [{V('obedge_u', struct ('time', [], 'signals', struct ('values', [1;2;3;4;5], 'dimensions', 1)))}; in_only], ...
      [fixed(0.25, 0, 1), ext('obedge_u')]);
  c = mk ('ext_timeseries', g, 'D', 'ExternalInput timeseries (Simulink only; Octave has no timeseries)', ...
      [{{'timeseries', 'obedge_u', [0;1;2], [0;1;2]}}; in_only], [fixed(0.25, 0, 1), ext('obedge_u')]);
  c.octave = 'skip';
  list{end+1} = c;

  fw = lib ('fromws');
  data = V('obedge_fw', [0 1;0.5 2;1 3]);
  fw_ops = @(varargin) {data; B(fw, 'FW', 'VariableName', 'obedge_fw', varargin{:}); B(lib('out'), 'Out1'); ...
                        L('FW/1', 'Out1/1')};
  list{end+1} = mk ('fws_interp_extrap', g, 'N(1e-12)', 'From Workspace, interpolation, extrapolation after the data', ...
      fw_ops (), fixed (0.1, 0, 1.5));
  list{end+1} = mk ('fws_interp_hold', g, 'N(1e-12)', 'From Workspace, interpolation, Holding final value', ...
      fw_ops ('OutputAfterFinalValue', 'Holding final value'), fixed (0.1, 0, 1.5));
  list{end+1} = mk ('fws_nointerp_hold', g, 'N(0)', 'From Workspace, Interpolate off, Holding final value', ...
      fw_ops ('Interpolate', 'off', 'OutputAfterFinalValue', 'Holding final value'), fixed (0.1, 0, 1.5));
  list{end+1} = mk ('fws_nointerp_zero', g, 'N(0)', 'From Workspace, Interpolate off, Setting to zero', ...
      fw_ops ('Interpolate', 'off', 'OutputAfterFinalValue', 'Setting to zero'), fixed (0.1, 0, 1.5));
  list{end+1} = mk ('fws_sampled_offset', g, 'N(1e-12)', 'From Workspace with SampleTime [0.3 0.1]', ...
      fw_ops ('SampleTime', '[0.3 0.1]'), fixed (0.1, 0, 1.5));
  list{end+1} = mk ('fws_cyclic_untimed', g, 'N(0)', 'From Workspace, untimed [1;2;3], Ts 0.25, Cyclic repetition', ...
      {V('obedge_fw', struct ('time', [], 'signals', struct ('values', [1;2;3], 'dimensions', 1))); ...
       B(fw, 'FW', 'VariableName', 'obedge_fw', 'SampleTime', '0.25', 'Interpolate', 'off', ...
         'OutputAfterFinalValue', 'Cyclic repetition'); B(lib('out'), 'Out1'); L('FW/1', 'Out1/1')}, ...
      fixed_auto ('FixedStepAuto', 0, 2));
  list{end+1} = with_times (mk ('fws_into_int_ode45', g, 'N(1e-9)', 'From Workspace into an Integrator, ode45', ...
      {data; B(fw, 'FW', 'VariableName', 'obedge_fw'); B(lib('int'), 'Int', 'InitialCondition', '0'); B(lib('out'), 'Out1'); ...
       L('FW/1', 'Int/1'); L('Int/1', 'Out1/1')}, variable ('ode45', 1e-10, 1e-12, 0, 1, '')), 0:0.25:1);
end

function list = group_g (list)
  % G. Multirate: two discrete rates and offsets, FixedStep auto.
  g = 'G';
  two = @(t1, t2) {B(lib('clock'), 'Clk'); B(lib('ud'), 'UD1', 'InitialCondition', '0', 'SampleTime', t1); ...
                   B(lib('ud'), 'UD2', 'InitialCondition', '0', 'SampleTime', t2); ...
                   B(lib('out'), 'Out1'); B(lib('out'), 'Out2'); ...
                   L('Clk/1', 'UD1/1'); L('Clk/1', 'UD2/1'); L('UD1/1', 'Out1/1'); L('UD2/1', 'Out2/1')};
  list{end+1} = mk ('mr_two_rates', g, 'N(0)', 'Clock through Unit Delays at 0.2 and 0.3, FixedStepAuto', ...
      two ('0.2', '0.3'), fixed_auto ('FixedStepAuto', 0, 1.2));
  list{end+1} = mk ('mr_two_rates_sum', g, 'N(0)/E', 'The two rates summed into one Out1', ...
      [two('0.2', '0.3'); {B(lib('sum'), 'S', 'Inputs', '++'); B(lib('out'), 'Out3'); ...
                           L('UD1/1', 'S/1'); L('UD2/1', 'S/2'); L('S/1', 'Out3/1')}], ...
      fixed_auto ('FixedStepAuto', 0, 1.2));
  list{end+1} = mk ('mr_offsets', g, 'N(0)', 'Unit Delays at [0.2 0.1] and [0.3 0.1]', ...
      two ('[0.2 0.1]', '[0.3 0.1]'), fixed_auto ('FixedStepAuto', 0, 1.2));
  list{end+1} = mk ('mr_zoh_offset', g, 'N(0)', 'Root Zero-Order Hold with SampleTime [0.25 0.1]', ...
      clock_through (B(lib('zoh'), 'Blk', 'SampleTime', '[0.25 0.1]')), fixed_auto ('FixedStepAuto', 0, 1.2));
end

function list = group_h (list)
  % H. Multiport Switch controls and MinMax with NaN and signed zeros.
  g = 'H';
  mps = lib ('mps');
  div00 = {B(lib('const'), 'Z1', 'Value', '0'); B(lib('const'), 'Z2', 'Value', '0'); B(lib('divide'), 'Ctl'); ...
           L('Z1/1', 'Ctl/1'); L('Z2/1', 'Ctl/2')};
  data3 = {B(lib('const'), 'D1', 'Value', '10'); B(lib('const'), 'D2', 'Value', '20'); B(lib('const'), 'D3', 'Value', '30')};
  list{end+1} = mk ('mps_nan_control', g, 'E', 'Multiport Switch with a NaN control (0/0)', ...
      [div00; data3; {B(mps, 'MPS', 'Inputs', '3'); B(lib('out'), 'Out1'); ...
                      L('Ctl/1', 'MPS/1'); L('D1/1', 'MPS/2'); L('D2/1', 'MPS/3'); L('D3/1', 'MPS/4'); ...
                      L('MPS/1', 'Out1/1')}], fixed (0.5, 0, 1));
  list{end+1} = mk ('mps_control_below_int', g, 'N(0)', 'Multiport Switch control 2 - 4*eps (truncated to 1)', ...
      [{B(lib('const'), 'Ctl', 'Value', '2-4*eps')}; data3; {B(mps, 'MPS', 'Inputs', '3'); B(lib('out'), 'Out1'); ...
       L('Ctl/1', 'MPS/1'); L('D1/1', 'MPS/2'); L('D2/1', 'MPS/3'); L('D3/1', 'MPS/4'); L('MPS/1', 'Out1/1')}], ...
      fixed (0.5, 0, 1));
  list{end+1} = mk ('mps_control_negzero', g, 'N(0)', 'Zero-based Multiport Switch with control -0', ...
      [{B(lib('const'), 'Ctl', 'Value', '-0')}; data3(1:2); ...
       {B(mps, 'MPS', 'Inputs', '2', 'DataPortOrder', 'Zero-based contiguous'); B(lib('out'), 'Out1'); ...
        L('Ctl/1', 'MPS/1'); L('D1/1', 'MPS/2'); L('D2/1', 'MPS/3'); L('MPS/1', 'Out1/1')}], fixed (0.5, 0, 1));
  % Sources named A and Bv -> MinMax (two inputs) -> Out1.
  mm = @(sources, fn) [sources; {B(lib('minmax'), 'MM', 'Function', fn, 'Inputs', '2'); B(lib('out'), 'Out1'); ...
                                 L('A/1', 'MM/1'); L('Bv/1', 'MM/2'); L('MM/1', 'Out1/1')}];
  nan_one = {B(lib('const'), 'Z1', 'Value', '0'); B(lib('const'), 'Z2', 'Value', '0'); B(lib('divide'), 'A'); ...
             B(lib('const'), 'Bv', 'Value', '1'); L('Z1/1', 'A/1'); L('Z2/1', 'A/2')};
  two = @(a, b) {B(lib('const'), 'A', 'Value', a); B(lib('const'), 'Bv', 'Value', b)};
  list{end+1} = mk ('minmax_nan_max', g, 'N(0)/E', 'MinMax max(NaN, 1)', mm (nan_one, 'max'), fixed (0.5, 0, 1));
  list{end+1} = mk ('minmax_nan_min', g, 'N(0)/E', 'MinMax min(NaN, 1)', mm (nan_one, 'min'), fixed (0.5, 0, 1));
  list{end+1} = mk ('minmax_zeros_max', g, 'N(0)', 'MinMax max(-0, +0) (signbit)', ...
      mm (two ('-0', '0'), 'max'), fixed (0.5, 0, 1));
  list{end+1} = mk ('minmax_zeros_min', g, 'N(0)', 'MinMax min(-0, +0) (signbit)', ...
      mm (two ('-0', '0'), 'min'), fixed (0.5, 0, 1));
  list{end+1} = mk ('minmax_zeros_max_rev', g, 'N(0)', 'MinMax max(+0, -0) (signbit)', ...
      mm (two ('0', '-0'), 'max'), fixed (0.5, 0, 1));
end

function list = group_i (list)
  % I. Math domain grid: Constant -> block -> Out1.
  g = 'I';
  math = @(op) B(lib('math'), 'Blk', 'Operator', op);
  list{end+1} = mk ('math_sqrt_neg', g, 'N(0)/D', 'Sqrt(-1)', const_through ('-1', B(lib('sqrt'), 'Blk')), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_sqrt_negzero', g, 'N(0)', 'Sqrt(-0) (signbit)', const_through ('-0', B(lib('sqrt'), 'Blk')), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_log_zero', g, 'N(0)', 'Math Function log(0)', const_through ('0', math ('log')), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_log_neg', g, 'N(0)/D', 'Math Function log(-1)', const_through ('-1', math ('log')), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_exp_overflow', g, 'N(0)', 'Math Function exp(800)', const_through ('800', math ('exp')), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_reciprocal_negzero', g, 'N(0)/D', 'Math Function reciprocal(-0)', ...
      const_through ('-0', math ('reciprocal')), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_asin_domain', g, 'N(0)/D', 'Trigonometric Function asin(1.5)', ...
      const_through ('1.5', B(lib('trig'), 'Blk', 'Operator', 'asin')), fixed (0.5, 0, 1));
  div = @(n, d) {B(lib('const'), 'N', 'Value', n); B(lib('const'), 'Dn', 'Value', d); B(lib('divide'), 'Div'); ...
                 B(lib('out'), 'Out1'); L('N/1', 'Div/1'); L('Dn/1', 'Div/2'); L('Div/1', 'Out1/1')};
  list{end+1} = mk ('math_div_00', g, 'N(0)', 'Divide 0/0', div ('0', '0'), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_div_10', g, 'N(0)', 'Divide 1/0', div ('1', '0'), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_div_m10', g, 'N(0)', 'Divide -1/0', div ('-1', '0'), fixed (0.5, 0, 1));
  atan2 = @(y, x) {B(lib('const'), 'Y', 'Value', y); B(lib('const'), 'X', 'Value', x); ...
                   B(lib('trig'), 'Blk', 'Operator', 'atan2'); B(lib('out'), 'Out1'); ...
                   L('Y/1', 'Blk/1'); L('X/1', 'Blk/2'); L('Blk/1', 'Out1/1')};
  list{end+1} = mk ('math_atan2_mz_mz', g, 'N(0)', 'atan2(-0, -0) = +0', atan2 ('-0', '-0'), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_atan2_pz_mz', g, 'N(0)', 'atan2(+0, -0) = +0', atan2 ('0', '-0'), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_atan2_mz_pz', g, 'N(0)', 'atan2(-0, +0) = +0 (signbit)', atan2 ('-0', '0'), fixed (0.5, 0, 1));
  % Simulink Fcn does not parse round(u). Exercise the same round operation
  % with its built-in Rounding Function block in the live producer.
  if is_octave ()
    fcn = B(lib('fcn'), 'Blk', 'Expr', 'round(u)');
  else
    fcn = B(lib('rounding'), 'Blk', 'Operator', 'round');
  end
  list{end+1} = mk ('math_round_p25', g, 'N(0)', 'Fcn round(u) at 2.5 (ties away from zero)', const_through ('2.5', fcn), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_round_m25', g, 'N(0)', 'Fcn round(u) at -2.5', const_through ('-2.5', fcn), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_round_m05', g, 'N(0)', 'Fcn round(u) at -0.5 (ties away from zero: -1)', ...
      const_through ('-0.5', fcn), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_round_m04', g, 'N(0)', 'Fcn round(u) at -0.4 (-0, signbit)', const_through ('-0.4', fcn), fixed (0.5, 0, 1));
  list{end+1} = mk ('math_rounding_block', g, 'N(0)/D', 'Rounding Function round at 2.5', ...
      const_through ('2.5', B(lib('rounding'), 'Blk', 'Operator', 'round')), fixed (0.5, 0, 1));
end

function list = group_j (list)
  % J. Data types (documentation outcome: class and value).
  g = 'J';
  list{end+1} = mk ('dtype_int8_gain', g, 'D/E', 'Constant int8(100) -> Gain 2', ...
      const_through ('int8(100)', B(lib('gain'), 'Blk', 'Gain', '2')), fixed (0.5, 0, 1));
  list{end+1} = mk ('dtype_uint8_sum', g, 'D/E', 'uint8(200) + uint8(100) through Sum', ...
      {B(lib('const'), 'A', 'Value', 'uint8(200)'); B(lib('const'), 'Bv', 'Value', 'uint8(100)'); ...
       B(lib('sum'), 'S', 'Inputs', '++'); B(lib('out'), 'Out1'); L('A/1', 'S/1'); L('Bv/1', 'S/2'); L('S/1', 'Out1/1')}, ...
      fixed (0.5, 0, 1));
  list{end+1} = mk ('dtype_bool_gain', g, 'D/E', 'Constant true -> Gain 2', ...
      const_through ('true', B(lib('gain'), 'Blk', 'Gain', '2')), fixed (0.5, 0, 1));
  list{end+1} = mk ('dtype_single_gain', g, 'D/E', 'Constant single(1/3) -> Gain 2', ...
      const_through ('single(1/3)', B(lib('gain'), 'Blk', 'Gain', '2')), fixed (0.5, 0, 1));
end

function list = group_k (list)
  % K. Algebraic loops.
  g = 'K';
  loop = @(input, signs, inner, outer) [{B(lib('const'), 'U', 'Value', input); B(lib('sum'), 'S', 'Inputs', signs)}; ...
                                       inner; {B(lib('out'), 'Out1'); L('U/1', 'S/1'); L([outer '/1'], 'S/2'); ...
                                       L([outer '/1'], 'Out1/1')}];
  list{end+1} = mk ('loop_simple', g, 'N(1e-10)', 'y = 2 (1 - y), solution 2/3', ...
      loop ('1', '+-', {B(lib('gain'), 'G', 'Gain', '2'); L('S/1', 'G/1')}, 'G'), fixed (0.5, 0, 1));
  list{end+1} = mk ('loop_singular', g, 'E', 'y = 1 + y (Gain 1, positive feedback)', ...
      loop ('1', '++', {B(lib('gain'), 'G', 'Gain', '1'); L('S/1', 'G/1')}, 'G'), fixed (0.5, 0, 1));
  sat_loop = @(limit) {B(lib('gain'), 'G', 'Gain', '2'); B(lib('sat'), 'Sat', 'UpperLimit', limit, ...
                       'LowerLimit', ['-' limit]); L('S/1', 'G/1'); L('G/1', 'Sat/1')};
  list{end+1} = mk ('loop_sat_inactive', g, 'N(1e-8)', 'y = sat(2 (1 - y)), limits +-1 (inactive at 2/3)', ...
      loop ('1', '+-', sat_loop ('1'), 'Sat'), fixed (0.5, 0, 1));
  list{end+1} = mk ('loop_sat_active', g, 'N(1e-8)', 'y = sat(2 (1 - y)), limits +-0.5 (active at 0.5)', ...
      loop ('1', '+-', sat_loop ('0.5'), 'Sat'), fixed (0.5, 0, 1));
  list{end+1} = mk ('loop_matrix_gain', g, 'N(1e-10)', 'y = K (u - y) with K = [2 1;0 3], u = [1;1]', ...
      loop ('[1;1]', '+-', {B(lib('gain'), 'G', 'Gain', '[2 1;0 3]', 'Multiplication', 'Matrix(K*u) (u vector)'); ...
                            L('S/1', 'G/1')}, 'G'), fixed (0.5, 0, 1));
end

function list = group_l (list)
  % L. Conditional subsystems and resets.
  g = 'L';
  reset = @(type) {B(lib('const'), 'U', 'Value', '1'); B(lib('resettable'), 'RS'); ...
                   U('RS', 'In1/1', 'Out1/1'); B(lib('int'), 'RS/Int', 'InitialCondition', '0'); ...
                   L2('RS', 'In1/1', 'Int/1'); L2('RS', 'Int/1', 'Out1/1'); P('RS/Reset', 'ResetTriggerType', type); ...
                   B(lib('step'), 'Rst', 'Time', '0', 'Before', '0', 'After', '1'); B(lib('out'), 'Out1'); ...
                   L('U/1', 'RS/1'); L('Rst/1', 'RS/Reset'); L('RS/1', 'Out1/1')};
  list{end+1} = mk ('reset_at_start_rising', g, 'N(0)', 'Resettable Subsystem (rising), reset Step at StartTime', ...
      reset ('rising'), fixed (0.25, 0, 1));
  list{end+1} = mk ('reset_at_start_either', g, 'N(0)', 'Resettable Subsystem (either), reset Step at StartTime', ...
      reset ('either'), fixed (0.25, 0, 1));
  c = mk ('fcall_add_block', g, 'E/D', 'add_block of a Function-Call Subsystem', ...
      {B(lib('fcall'), 'FC')}, {});
  c.action = 'add_block';
  list{end+1} = c;
  % Control -1 before 0.5, 0 on [0.5, 0.5 + 1e-9), 1 afterwards.
  plateau = {B(lib('step'), 'S1', 'Time', '0.5', 'Before', '-1', 'After', '0'); ...
             B(lib('step'), 'S2', 'Time', num (0.5 + 1e-9), 'Before', '0', 'After', '1'); ...
             B(lib('sum'), 'Ctl', 'Inputs', '++'); L('S1/1', 'Ctl/1'); L('S2/1', 'Ctl/2'); B(lib('clock'), 'Clk')};
  enabled = [plateau; {B(lib('enabled'), 'Sub'); B(lib('out'), 'Out1'); ...
                       L('Clk/1', 'Sub/1'); L('Ctl/1', 'Sub/Enable'); L('Sub/1', 'Out1/1')}];
  triggered = [plateau; {B(lib('triggered'), 'Sub'); B(lib('out'), 'Out1'); ...
                         L('Clk/1', 'Sub/1'); L('Ctl/1', 'Sub/Trigger'); L('Sub/1', 'Out1/1')}];
  list{end+1} = mk ('plateau_enable_ode4', g, 'D/N(0)', 'Enabled Subsystem on a 1e-9 zero plateau, ode4 h 0.1', ...
      enabled, fixed (0.1, 0, 1));
  list{end+1} = with_times (mk ('plateau_enable_ode45', g, 'D/N(1e-9)', ...
      'Enabled Subsystem on a 1e-9 zero plateau, ode45 EnableAll', enabled, ...
      variable ('ode45', 1e-10, 1e-12, 0, 1, 'EnableAll')), 0:0.1:1);
  list{end+1} = mk ('plateau_trigger_ode4', g, 'D/N(0)', 'Triggered Subsystem (rising) through a 1e-9 zero plateau, ode4 h 0.1', ...
      triggered, fixed (0.1, 0, 1));
  list{end+1} = with_times (mk ('plateau_trigger_ode45', g, 'D/N(1e-9)', ...
      'Triggered Subsystem (rising) through a 1e-9 zero plateau, ode45 EnableAll', triggered, ...
      variable ('ode45', 1e-10, 1e-12, 0, 1, 'EnableAll')), 0:0.1:1);
  list{end+1} = mk ('venable_vector', g, 'E/D', 'Enabled Subsystem with a vector enable [1 0]', ...
      {B(lib('const'), 'Ctl', 'Value', '[1 0]'); B(lib('clock'), 'Clk'); B(lib('enabled'), 'Sub'); B(lib('out'), 'Out1'); ...
       L('Clk/1', 'Sub/1'); L('Ctl/1', 'Sub/Enable'); L('Sub/1', 'Out1/1')}, fixed (0.25, 0, 1));
end

function list = group_m (list)
  % M. Linearization (linmod in Simulink, ob_linearize in Octave Blocks).
  g = 'M';
  c = mk ('linmod_transport_delay', g, 'E/D', 'linmod of In1 -> Transport Delay 0.5 -> Integrator', ...
      {B(lib('in'), 'In1'); B(lib('td'), 'TD', 'DelayTime', '0.5', 'InitialOutput', '0'); ...
       B(lib('int'), 'Int', 'InitialCondition', '0'); B(lib('out'), 'Out1'); ...
       L('In1/1', 'TD/1'); L('TD/1', 'Int/1'); L('Int/1', 'Out1/1')}, {});
  c.action = 'linmod';
  list{end+1} = c;
  c = mk ('linmod_unit_delay', g, 'E/D', 'linmod of In1 -> Unit Delay (Ts 0.1) -> Integrator', ...
      {B(lib('in'), 'In1'); B(lib('ud'), 'UD', 'InitialCondition', '0', 'SampleTime', '0.1'); ...
       B(lib('int'), 'Int', 'InitialCondition', '0'); B(lib('out'), 'Out1'); ...
       L('In1/1', 'UD/1'); L('UD/1', 'Int/1'); L('Int/1', 'Out1/1')}, {});
  c.action = 'linmod';
  list{end+1} = c;
  c = mk ('linmod_switch_threshold', g, 'N(1e-8)', ...
      'linmod of x'' = sw(x >= 0.5 ? u : 0) - x at x = 0.5 (Switch control exactly at its threshold)', ...
      {B(lib('in'), 'In1'); B(lib('const'), 'Z', 'Value', '0'); ...
       B(lib('switch'), 'Sw', 'Criteria', 'u2 >= Threshold', 'Threshold', '0.5'); ...
       B(lib('sum'), 'S', 'Inputs', '+-'); B(lib('int'), 'X', 'InitialCondition', '0.5'); B(lib('out'), 'Out1'); ...
       L('In1/1', 'Sw/1'); L('X/1', 'Sw/2'); L('Z/1', 'Sw/3'); L('Sw/1', 'S/1'); L('X/1', 'S/2'); ...
       L('S/1', 'X/1'); L('X/1', 'Out1/1')}, {});
  c.action = 'linmod';
  list{end+1} = c;
end

% --- Case table helpers ---------------------------------------------------

function c = mk (id, group, hint, description, ops, config)
  c = struct ();
  c.id = id;
  c.group = group;
  c.description = description;
  c.hint = hint;
  c.action = 'sim';
  c.octave = 'run';
  c.ops = ops;
  c.config = config;
  c.output_times = [];
  c.timespan = [];
  c.linmod = {};
end

function c = with_times (c, times)
  c.output_times = times;
end

function op = B (library, name, varargin)
  % Add a library block (name relative to the model, e.g. 'RS/Int').
  op = {'block', library, name, varargin};
end

function op = L (from, to)
  % Line in the root diagram.
  op = {'line', '', from, to};
end

function op = L2 (system, from, to)
  % Line inside a subsystem (path relative to the model).
  op = {'line', system, from, to};
end

function op = U (system, from, to)
  % Delete a line inside a subsystem.
  op = {'unline', system, from, to};
end

function op = P (block, varargin)
  op = {'param', block, varargin};
end

function op = V (name, value)
  % A base workspace variable the model reads.
  op = {'var', name, value};
end

function ops = clock_through (block)
  % Clock -> block (named Blk) -> Out1.
  ops = {B(lib('clock'), 'Clk'); block; B(lib('out'), 'Out1'); L('Clk/1', 'Blk/1'); L('Blk/1', 'Out1/1')};
end

function ops = const_through (value, block)
  % Constant value -> block (named Blk) -> Out1.
  ops = {B(lib('const'), 'C', 'Value', value); block; B(lib('out'), 'Out1'); L('C/1', 'Blk/1'); L('Blk/1', 'Out1/1')};
end

function ops = source_into (source, block)
  % A source subgraph ending in a block named Src -> block (named Blk) ->
  % Out1, with Src also on Out2.
  ops = [source; {block; B(lib('out'), 'Out1'); B(lib('out'), 'Out2'); ...
                  L('Src/1', 'Blk/1'); L('Blk/1', 'Out1/1'); L('Src/1', 'Out2/1')}];
end

function ops = switch_ops (control, criteria, threshold)
  ops = {B(lib('const'), 'U1', 'Value', '1'); B(lib('const'), 'U2', 'Value', control); ...
         B(lib('const'), 'U3', 'Value', '3'); ...
         B(lib('switch'), 'Sw', 'Criteria', criteria, 'Threshold', threshold); B(lib('out'), 'Out1'); ...
         L('U1/1', 'Sw/1'); L('U2/1', 'Sw/2'); L('U3/1', 'Sw/3'); L('Sw/1', 'Out1/1')};
end

function ops = switch_vector_ops (criteria)
  ops = {B(lib('const'), 'U1', 'Value', '[1 2 3]'); B(lib('const'), 'U2', 'Value', '[-1 0 1]'); ...
         B(lib('const'), 'U3', 'Value', '[4 5 6]'); ...
         B(lib('switch'), 'Sw', 'Criteria', criteria, 'Threshold', '0'); B(lib('out'), 'Out1'); ...
         L('U1/1', 'Sw/1'); L('U2/1', 'Sw/2'); L('U3/1', 'Sw/3'); L('Sw/1', 'Out1/1')};
end

function ops = counter_ops (sample_time)
  % Discrete counter Cnt = 1 + Cnt(k-1) through a Unit Delay at sample_time.
  ops = {B(lib('const'), 'One', 'Value', '1'); B(lib('sum'), 'Cnt', 'Inputs', '++'); ...
         B(lib('ud'), 'Z', 'InitialCondition', '0', 'SampleTime', sample_time); ...
         L('One/1', 'Cnt/1'); L('Z/1', 'Cnt/2'); L('Cnt/1', 'Z/1')};
end

function ops = vdp_ops (mu)
  % x1' = x2, x2' = mu (1 - x1^2) x2 - x1, x(0) = [2 0]; outputs x1, x2.
  ops = {B(lib('int'), 'X1', 'InitialCondition', '2'); B(lib('int'), 'X2', 'InitialCondition', '0'); ...
         B(lib('product'), 'Sq', 'Inputs', '2'); B(lib('const'), 'One', 'Value', '1'); ...
         B(lib('sum'), 'D1', 'Inputs', '+-'); B(lib('product'), 'M', 'Inputs', '2'); ...
         B(lib('gain'), 'Mu', 'Gain', mu); B(lib('sum'), 'S2', 'Inputs', '+-'); ...
         B(lib('out'), 'Out1'); B(lib('out'), 'Out2'); ...
         L('X2/1', 'X1/1'); L('X1/1', 'Sq/1'); L('X1/1', 'Sq/2'); L('One/1', 'D1/1'); L('Sq/1', 'D1/2'); ...
         L('D1/1', 'M/1'); L('X2/1', 'M/2'); L('M/1', 'Mu/1'); L('Mu/1', 'S2/1'); L('X1/1', 'S2/2'); ...
         L('S2/1', 'X2/1'); L('X1/1', 'Out1/1'); L('X2/1', 'Out2/1')};
end

function config = fixed (h, t0, t1)
  config = {'Solver', 'ode4', 'FixedStep', num(h), 'StartTime', num(t0), 'StopTime', num(t1)};
end

function config = fixed_auto (solver, t0, t1)
  config = {'Solver', solver, 'FixedStep', 'auto', 'StartTime', num(t0), 'StopTime', num(t1)};
end

function config = variable (solver, reltol, abstol, t0, t1, zero_cross)
  config = {'Solver', solver, 'RelTol', num(reltol), 'AbsTol', num(abstol), 'StartTime', num(t0), 'StopTime', num(t1)};
  if ~isempty (zero_cross)
    config = [config, {'ZeroCrossControl', zero_cross}];
  end
end

function text = num (x)
  text = num2str (x, 17);
end

function path = lib (key)
  switch key
    case 'const', path = 'simulink/Sources/Constant';
    case 'clock', path = 'simulink/Sources/Clock';
    case 'step', path = 'simulink/Sources/Step';
    case 'ramp', path = 'simulink/Sources/Ramp';
    case 'sine', path = 'simulink/Sources/Sine Wave';
    case 'in', path = 'simulink/Sources/In1';
    case 'fromws', path = 'simulink/Sources/From Workspace';
    case 'out', path = 'simulink/Sinks/Out1';
    case 'sat', path = 'simulink/Discontinuities/Saturation';
    case 'deadzone', path = 'simulink/Discontinuities/Dead Zone';
    case 'switch', path = 'simulink/Signal Routing/Switch';
    case 'mps', path = 'simulink/Signal Routing/Multiport Switch';
    case 'int', path = 'simulink/Continuous/Integrator';
    case 'td', path = 'simulink/Continuous/Transport Delay';
    case 'ss', path = 'simulink/Continuous/State-Space';
    case 'tf', path = 'simulink/Continuous/Transfer Fcn';
    case 'ud', path = 'simulink/Discrete/Unit Delay';
    case 'dti', path = 'simulink/Discrete/Discrete-Time Integrator';
    case 'delay', path = 'simulink/Discrete/Delay';
    case 'memory', path = 'simulink/Discrete/Memory';
    case 'zoh', path = 'simulink/Discrete/Zero-Order Hold';
    case 'gain', path = 'simulink/Math Operations/Gain';
    case 'sum', path = 'simulink/Math Operations/Sum';
    case 'product', path = 'simulink/Math Operations/Product';
    case 'divide', path = 'simulink/Math Operations/Divide';
    case 'math', path = 'simulink/Math Operations/Math Function';
    case 'sqrt', path = 'simulink/Math Operations/Sqrt';
    case 'trig', path = 'simulink/Math Operations/Trigonometric Function';
    case 'minmax', path = 'simulink/Math Operations/MinMax';
    case 'rounding', path = 'simulink/Math Operations/Rounding Function';
    case 'fcn', path = 'simulink/User-Defined Functions/Fcn';
    case 'enabled', path = 'simulink/Ports & Subsystems/Enabled Subsystem';
    case 'triggered', path = 'simulink/Ports & Subsystems/Triggered Subsystem';
    case 'resettable', path = 'simulink/Ports & Subsystems/Resettable Subsystem';
    case 'fcall', path = 'simulink/Ports & Subsystems/Function-Call Subsystem';
    otherwise
      error ('ob_edge_case_models:unknownBlock', 'ob_edge_case_models: unknown library key %s', key);
  end
end

function c = find_case (id)
  cases = case_table ();
  index = find (strcmp ({cases.id}, id), 1);
  if isempty (index)
    error ('ob_edge_case_models:unknownCase', 'ob_edge_case_models: unknown case "%s"', id);
  end
  c = cases(index);
end

function name = model_name (id)
  name = ['obedge_' id];
  name = name(1:min (end, 63));
end

function yes = is_octave ()
  yes = exist ('OCTAVE_VERSION', 'builtin') > 0;
end

% --- Build, run and defaults ---------------------------------------------

function settings = build_case (c, model)
  for k = 1:numel (c.ops)
    op = c.ops{k};
    switch op{1}
      case 'block'
        add_block (op{2}, [model '/' op{3}], op{4}{:});
      case 'line'
        add_line (system_path (model, op{2}), op{3}, op{4});
      case 'unline'
        delete_line (system_path (model, op{2}), op{3}, op{4});
      case 'param'
        set_param ([model '/' op{2}], op{3}{:});
      case 'var'
        assignin ('base', op{2}, op{3});
      case 'timeseries'
        if is_octave ()
          error ('ob_edge_case_models:noTimeseries', 'ob_edge_case_models: Octave has no timeseries class');
        end
        assignin ('base', op{2}, timeseries (op{4}, op{3}));
      otherwise
        error ('ob_edge_case_models:unknownOp', 'ob_edge_case_models: unknown construction step %s', op{1});
    end
  end
  if strcmp (c.action, 'sim')
    set_param (model, 'SaveFormat', 'StructureWithTime', 'ReturnWorkspaceOutputs', 'on');
    if ~is_octave ()
      % Simulink-only logging settings (Octave Blocks always logs tout and
      % yout and has no data point limit).
      set_param (model, 'SaveTime', 'on', 'TimeSaveName', 'tout', 'SaveOutput', 'on', ...
                 'OutputSaveName', 'yout', 'SaveState', 'off', 'LimitDataPoints', 'off', ...
                 'SignalLogging', 'off');
    end
    if ~isempty (c.config)
      set_param (model, c.config{:});
    end
  end
  settings = struct ('model', model, 'action', c.action, 'output_times', c.output_times, ...
                     'timespan', c.timespan, 'linmod', {c.linmod}, 'config', {c.config});
end

function path = system_path (model, relative)
  path = model;
  if ~isempty (relative)
    path = [model '/' relative];
  end
end

function r = run_case (c)
  model = model_name (c.id);
  r = struct ();
  r.group = c.group;
  r.description = c.description;
  r.hint = c.hint;
  r.action = c.action;
  r.model = model;
  r.solver = config_value (c.config, 'Solver');
  r.output_times = c.output_times;
  r.timespan = c.timespan;
  r.ok = false;
  r.error = '';
  r.identifier = '';
  r.causes = {};
  r.warnings = {};
  r.warning_ids = {};
  r.t = [];
  r.y = [];
  r.y_size = [0 0];
  r.y_nonfinite = struct ('index', [], 'text', '');
  r.y_signbit = false (0, 0);
  r.y_class = '';
  r.ports = struct ('width', {}, 'dimensions', {}, 'class', {});
  r.extra = struct ();
  r.seconds = NaN;
  lastwarn ('', '');
  started = tic;
  try
    if bdIsLoaded (model)
      close_system (model, 0);
    end
    new_system (model);
    build_case (c, model);
    switch c.action
      case 'sim'
        [out, printed] = simulate (c, model);
        [r.t, y, r.ports] = collect (out);
        r.extra = run_details (out);
        if isempty (r.solver) && ischar (r.extra.solver_used)
          % The default_ cases set no Solver: record the one the run used, so
          % tests/ob_reference_drift.m gives a variable-step run its tolerance.
          r.solver = r.extra.solver_used;
        end
        r = store_outputs (r, y);
        r.warnings = unique_text ([printed, run_warnings(out)]);
      case 'linmod'
        r.extra = linearize (c, model);
      case 'add_block'
        % The build is the case.
      otherwise
        error ('ob_edge_case_models:unknownAction', 'ob_edge_case_models: unknown action %s', c.action);
    end
    r.ok = true;
  catch err
    r.error = clean_text (err.message);
    r.identifier = err.identifier;
    r.causes = error_causes (err);
  end
  r.seconds = toc (started);
  % The last warning, unless it is disabled (Octave records disabled
  % warnings in lastwarn too).
  [message, identifier] = lastwarn ();
  if ~isempty (message) && warning_enabled (identifier)
    message = clean_text (message);
    if ~any (strcmp (r.warnings, message))
      r.warnings{end+1} = message;
    end
    r.warning_ids{end+1} = identifier;
  end
  try
    if bdIsLoaded (model)
      close_system (model, 0);
    end
  catch
  end
  for k = 1:numel (c.ops)
    if any (strcmp (c.ops{k}{1}, {'var', 'timeseries'}))
      evalin ('base', ['clear ' c.ops{k}{2}]);
    end
  end
end

function yes = warning_enabled (identifier)
  yes = true;
  if isempty (identifier)
    return;
  end
  try
    state = warning ('query', identifier);
    yes = ~strcmp (state.state, 'off');
  catch
  end
end

function list = unique_text (list)
  % Drop repeated messages, keeping the first occurrence of each.
  keep = true (size (list));
  for k = 2:numel (list)
    keep(k) = ~any (strcmp (list(1:k - 1), list{k}));
  end
  list = list(keep);
end

function value = config_value (config, name)
  value = '';
  for k = 1:2:numel (config) - 1
    if strcmp (config{k}, name)
      value = config{k + 1};
    end
  end
end

function [out, printed] = simulate (c, model)
  % Runs sim; in Octave also returns the warnings the run printed (taken
  % from its output, because lastwarn keeps only the last one and also
  % records disabled warnings).  In Simulink the run's warnings come from
  % SimulationMetadata (run_warnings).
  printed = {};
  if is_octave ()
    text = evalc ('out = run_sim (c, model);');
    lines = regexp (text, '^warning: (.*)$', 'tokens', 'lineanchors', 'dotexceptnewline');
    for k = 1:numel (lines)
      line = strtrim (lines{k}{1});
      if ~strcmp (line, 'called from')
        printed{end + 1} = line; %#ok<AGROW>
      end
    end
  else
    out = run_sim (c, model);
  end
end

function out = run_sim (c, model)
  if ~isempty (c.timespan)
    out = sim (model, c.timespan);
  elseif ~isempty (c.output_times)
    if is_octave ()
      % Octave Blocks rejects OutputOption/OutputTimes and takes the times
      % as the sim time span instead.
      out = sim (model, c.output_times);
    else
      set_param (model, 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', mat2str (c.output_times, 17));
      out = sim (model);
    end
  else
    out = sim (model);
  end
end

function [t, y, ports] = collect (out)
  % tout and the root Out1 ports of a StructureWithTime yout: one column per
  % element, ports in order, matrix ports column-major.
  t = out.tout;
  t = t(:);
  n = numel (t);
  y = zeros (n, 0);
  ports = struct ('width', {}, 'dimensions', {}, 'class', {});
  yout = out.yout;
  if isempty (yout)
    return;
  end
  for k = 1:numel (yout.signals)
    v = yout.signals(k).values;
    d = yout.signals(k).dimensions;
    cls = class (v);
    if ndims (v) == 3
      v = reshape (v, [], size (v, 3)).';
    elseif numel (d) > 1 && n == 1
      v = reshape (v, 1, []);
    end
    if ~isnumeric (v)
      v = double (v);
    end
    if isinteger (v) || isa (v, 'single')
      v = double (v);
    end
    ports(end + 1) = struct ('width', size (v, 2), 'dimensions', d(:).', 'class', cls); %#ok<AGROW>
    y = [y, v]; %#ok<AGROW>
  end
end

function r = store_outputs (r, y)
  r.y_size = size (y);
  if ~isreal (y)
    r.extra.y_imag_text = strtrim (sprintf ('%.17g ', imag (y(:))));
    y = real (y);
  end
  r.y = y;
  bad = find (~isfinite (y(:)));
  r.y_nonfinite = struct ('index', bad(:).', 'text', strtrim (sprintf ('%.17g ', y(bad))));
  r.y_signbit = y < 0 | (y == 0 & 1 ./ y < 0);
  if isempty (r.ports)
    r.y_class = '';
  else
    r.y_class = strjoin ({r.ports.class}, ',');
  end
end

function warnings = run_warnings (out)
  % Warnings the run reported in SimulationMetadata (Simulink diagnostics;
  % Octave Blocks notes).
  warnings = {};
  try
    diagnostics = out.SimulationMetadata.ExecutionInfo.WarningDiagnostics;
    for k = 1:numel (diagnostics)
      try
        warnings{end + 1} = clean_text (diagnostics(k).Diagnostic.message); %#ok<AGROW>
      catch
      end
    end
  catch
  end
end

function extra = run_details (out)
  % Solver and fixed step the run reports (Simulink: ModelInfo.SolverInfo;
  % Octave Blocks: SimulationMetadata.Solver and ModelInfo).
  extra = struct ('solver_used', '', 'fixed_step_used', []);
  try
    info = out.SimulationMetadata.ModelInfo.SolverInfo;
    extra.solver_used = info.Solver;
    if isfield (info, 'FixedStepSize') || isprop (info, 'FixedStepSize')
      extra.fixed_step_used = info.FixedStepSize;
    end
  catch
    try
      extra.solver_used = out.SimulationMetadata.Solver;
    catch
    end
  end
end

function extra = linearize (c, model)
  if is_octave ()
    x = []; u = [];
    if numel (c.linmod) >= 1, x = c.linmod{1}; end
    if numel (c.linmod) >= 2, u = c.linmod{2}; end
    sys = ob_linearize (ob_simulink ('get_model', model), x, u);
    A = sys.A; Bm = sys.B; C = sys.C; D = sys.D;
  else
    [A, Bm, C, D] = linmod (model, c.linmod{:});
  end
  extra = struct ('A', A, 'B', Bm, 'C', C, 'D', D, 'sizes', [size(A), size(Bm), size(C), size(D)]);
end

function causes = error_causes (err)
  causes = {};
  try
    for k = 1:numel (err.cause)
      causes{end + 1} = clean_text (err.cause{k}.message); %#ok<AGROW>
    end
  catch
  end
end

function text = clean_text (text)
  % Simulink messages may carry hyperlinks; keep their text only.
  if ~ischar (text)
    text = '';
    return;
  end
  text = regexprep (text, '<a\s+href="[^"]*">', '');
  text = strrep (text, '</a>', '');
end

function d = library_defaults (model)
  paths = {'simulink/Discrete/Delay', 'simulink/Commonly Used Blocks/Delay', 'simulink/Discrete/Memory', ...
           'simulink/Sources/From Workspace', 'simulink/Discrete/Discrete FIR Filter'};
  names = {'Delay', 'CommonDelay', 'Memory', 'FromWorkspace', 'FIR'};
  d = struct ();
  if bdIsLoaded (model)
    close_system (model, 0);
  end
  new_system (model);
  for k = 1:numel (paths)
    entry = struct ('library_path', paths{k}, 'ok', false, 'error', '', 'block_type', '', ...
                    'mask_type', '', 'parameters', struct ());
    block = [model '/' names{k}];
    try
      add_block (paths{k}, block);
      entry.block_type = get_param (block, 'BlockType');
      try
        entry.mask_type = get_param (block, 'MaskType');
      catch
      end
      dialog = get_param (block, 'DialogParameters');
      fields = fieldnames (dialog);
      for j = 1:numel (fields)
        try
          entry.parameters.(fields{j}) = value_text (get_param (block, fields{j}));
        catch
          entry.parameters.(fields{j}) = '<unreadable>';
        end
      end
      entry.ok = true;
    catch err
      entry.error = clean_text (err.message);
    end
    d.(names{k}) = entry;
  end
  close_system (model, 0);
end

function text = value_text (value)
  if ischar (value)
    text = value;
  elseif iscellstr (value)
    text = ['{' strjoin(value(:).', ',') '}'];
  elseif isnumeric (value) || islogical (value)
    text = mat2str (value);
  else
    text = ['<' class(value) '>'];
  end
end
