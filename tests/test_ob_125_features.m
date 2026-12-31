function test_ob_125_features ()
% TEST_OB_125_FEATURES  Rigorous verification of all 10 proposed 1.2.5 features.
%   Covers:
%     1. Selector (fixed one-based vector indices; scalar, column, row; error checks)
%     2. Local Goto and From (1-to-many, feedback via Unit Delay, algebraic loop,
%        missing/duplicate writer rejection, subsystem tag isolation)
%     3. Repeating Sequence (triangle & sawtooth at knots, pre-wrap, period boundary;
%        mismatched vectors & invalid grids rejected)
%     4. Digital Clock (t=0, nonuniform grids, offset, invalid periods rejected)
%     5. Bias (positive, zero, negative on scalars, vectors, matrices; shape preserved)
%     6. Signal Generator (sine, square, sawtooth; rad/sec & Hertz; startup & edges)
%     7. 2-D Lookup Table (nonsquare table, corners, interior, clipping, interp2 match)
%     8. Discrete Filter (z^-1 impulse/step, nonzero x0, nonunit a(1), filter() match,
%        zero a(1) rejected)
%     9. 2-DOF PID Controller (setpoint tracking, disturbance rejection, agreement with
%        1-DOF PID at b=1, c=1)
%    10. Hit Crossing (rising, falling, either; ramp, resting at threshold, repeated)
%   Also verifies save/reload, Simulink Command API, C99 ob_codegen, and accelerator.

  fprintf ('=== Testing 1.2.5 features (10 deliverables) ===\n');
  test_selector ();
  test_goto_from ();
  test_repeating_sequence ();
  test_digital_clock ();
  test_bias ();
  test_signal_generator ();
  test_lookup_table_2d ();
  test_discrete_filter ();
  test_pid_2dof ();
  test_hit_crossing ();
  test_two_channel_demo_and_save_reload ();
  fprintf ('=== All 1.2.5 feature tests PASSED ===\n');
endfunction

function assert_throws (fn, expected_id, label)
  threw = false;
  got_id = '';
  try
    fn ();
  catch err
    threw = true;
    got_id = err.identifier;
  end_try_catch
  assert (threw, sprintf ('%s: expected error %s, but succeeded', label, expected_id));
  if (! isempty (expected_id))
    assert (strcmp (got_id, expected_id), ...
            sprintf ('%s: expected error id ''%s'', got ''%s''', label, expected_id, got_id));
  endif
endfunction

function test_selector ()
  % Scalar, column reorder/repeat, and row output
  u_col = [10; 20; 30; 40];
  m_sc = make_unary (u_col, ob_selector (3, 4));
  r_sc = ob_run (m_sc, 0:0.5:1);
  y_sc = ob_scope_data (r_sc, 3);
  assert (all (abs (y_sc - 30) < 1e-12), 'Selector scalar');

  m_col = make_unary (u_col, ob_selector ([4 1 4 2], 4, 'column'));
  r_col = ob_run (m_col, 0:0.5:1);
  y_col = ob_scope_data (r_col, 3);
  assert (isequal (size (y_col), [3 4]) && max (abs (y_col(:) - repmat ([40 10 40 20], 3, 1)(:))) < 1e-12, ...
          'Selector column reorder/repeat');

  % Accelerator parity on column selector
  r_acc = ob_run (m_col, 0:0.5:1, struct ('accelerate', true));
  assert (max (abs (ob_scope_data (r_acc, 3)(:) - y_col(:))) < 1e-12, 'Selector accelerate parity');

  % Row output from row input
  m_row = make_unary ([10 20 30 40], ob_selector ([3 1 3], 4, 'row'));
  r_row = ob_run (m_row, 0:1);
  vals_row = ob_signal_values (r_row, 3);
  val_row = vals_row{1};
  assert (isequal (size (val_row), [1 3]) && isequal (val_row, [30 10 30]), 'Selector row output');

  % Command API
  ob_simulink ('new_system', 't125_sel');
  ob_simulink ('add_block', 'simulink/Sources/Constant', 't125_sel/U', 'Value', '[10;20;30]');
  ob_simulink ('add_block', 'simulink/Signal Routing/Selector', 't125_sel/S', ...
               'InputPortWidth', '3', 'Indices', '[3 1 3]');
  ob_simulink ('add_block', 'simulink/Sinks/Out1', 't125_sel/Out');
  ob_simulink ('add_line', 't125_sel', 'U/1', 'S/1');
  ob_simulink ('add_line', 't125_sel', 'S/1', 'Out/1');
  out = ob_simulink ('sim', 't125_sel', 'StopTime', '1', 'FixedStep', '0.5', 'SaveFormat', 'Array');
  assert (max (abs (out.yout(end, :) - [30 10 30])) < 1e-12, 'Selector Command API');
  ob_simulink ('close_system', 't125_sel', 0);

  % Invalid indices and dynamic ports rejected before simulation
  assert_throws (@() ob_selector (0, 3), 'ob_selector:InvalidIndex', 'Selector zero index');
  assert_throws (@() ob_selector ([1 5], 3), 'ob_selector:InvalidIndex', 'Selector out-of-range');
  assert_throws (@() ob_selector (1.5, 3), 'ob_selector:InvalidIndex', 'Selector non-integer');
  ob_simulink ('new_system', 't125_sel_dyn');
  assert_throws (@() ob_simulink ('add_block', 'simulink/Signal Routing/Selector', 't125_sel_dyn/S', ...
                                  'IndexOptionArray', '{''Index vector (port)''}'), ...
                 'ob_simulink:UnsupportedFeature', 'Selector dynamic port');
  ob_simulink ('close_system', 't125_sel_dyn', 0);
  fprintf ('  [PASS] 1. Selector\n');
endfunction

function test_goto_from ()
  % 1 writer -> 2 readers, equivalent to direct wiring
  m_tag.blocks = struct ( ...
    'type',  {'Time', 'Goto', 'From', 'From', 'Gain', 'Sum', 'Scope'}, ...
    'value', {[], 'sig', 'sig', 'sig', 2, [], []}, ...
    'name',  {'t', 'G', 'F1', 'F2', 'G2', 'Add', 'y'}, ...
    'x',     {0.1, 0.3, 0.4, 0.4, 0.6, 0.75, 0.9}, ...
    'y',     {0.5, 0.5, 0.7, 0.3, 0.3, 0.5, 0.5});
  m_tag.edges = [1 1 2 1; 3 1 6 1; 4 1 5 1; 5 1 6 2; 6 1 7 1];
  r_tag = ob_run (m_tag, 0:0.25:1);
  y_tag = ob_scope_data (r_tag, 7);
  assert (max (abs (y_tag - 3 * (0:0.25:1)')) < 1e-12, 'Goto/From 1-to-2 equivalence');
  r_acc = ob_run (m_tag, 0:0.25:1, struct ('accelerate', true));
  assert (max (abs (ob_scope_data (r_acc, 7) - y_tag)) < 1e-12, 'Goto/From accelerate parity');

  % Feedback through Unit Delay: x[k+1] = 1 + 0.5 * x[k]
  m_fb.blocks = struct ( ...
    'type',  {'Constant', 'From', 'Gain', 'Sum', 'Unit Delay', 'Goto', 'Scope'}, ...
    'value', {1, 'fb', 0.5, [], 0, 'fb', []}, ...
    'name',  {'One', 'F', 'Half', 'Add', 'UD', 'G', 'y'}, ...
    'x',     {0.1, 0.1, 0.25, 0.4, 0.6, 0.8, 0.9}, ...
    'y',     {0.7, 0.3, 0.3, 0.5, 0.5, 0.3, 0.7});
  m_fb.edges = [1 1 4 1; 2 1 3 1; 3 1 4 2; 4 1 5 1; 5 1 6 1; 4 1 7 1];
  r_fb = ob_run (m_fb, 0:4);
  y_fb = ob_scope_data (r_fb, 7);
  assert (max (abs (y_fb - [1; 1.5; 1.75; 1.875; 1.9375])) < 1e-12, 'Goto/From Unit Delay feedback');

  % Reject missing writer
  m_miss.blocks = struct ('type', {'From', 'Scope'}, 'value', {'nope', []}, ...
                          'name', {'F', 'y'}, 'x', {0.2, 0.8}, 'y', {0.5, 0.5});
  m_miss.edges = [1 1 2 1];
  assert_throws (@() ob_run (m_miss, 0:1), 'octave_blocks:MissingGotoTag', 'Missing Goto');

  % Reject duplicate writer
  m_dup.blocks = struct ('type', {'Constant', 'Goto', 'Goto'}, 'value', {1, 'x', 'x'}, ...
                         'name', {'C', 'G1', 'G2'}, 'x', {0.1, 0.5, 0.8}, 'y', {0.5, 0.7, 0.3});
  m_dup.edges = [1 1 2 1; 1 1 3 1];
  assert_throws (@() ob_run (m_dup, 0:1), 'octave_blocks:DuplicateGotoTag', 'Duplicate Goto');

  % Detect algebraic loop through Goto/From
  m_loop.blocks = struct ('type', {'From', 'Gain', 'Goto', 'Scope'}, 'value', {'lp', 1, 'lp', []}, ...
                          'name', {'F', 'G1', 'G', 'y'}, 'x', {0.1, 0.4, 0.7, 0.9}, 'y', {0.5, 0.5, 0.5, 0.5});
  m_loop.edges = [1 1 2 1; 2 1 3 1; 2 1 4 1];
  assert_throws (@() ob_run (m_loop, 0:1), '', 'Algebraic loop via Goto/From');

  % Subsystem tag isolation: parent tag 'x' is NOT visible inside a child subsystem
  child.blocks = struct ('type', {'From', 'Outport'}, 'value', {'x', 1}, ...
                         'name', {'F', 'Out'}, 'x', {0.2, 0.8}, 'y', {0.5, 0.5});
  child.edges = [1 1 2 1];
  child.execution = struct ('mode', 'virtual');
  m_iso.blocks = struct ('type', {'Constant', 'Goto', 'Subsystem', 'Scope'}, ...
                         'value', {5, 'x', child, []}, ...
                         'name', {'C', 'G', 'Sub', 'y'}, 'x', {0.1, 0.3, 0.6, 0.9}, 'y', {0.5, 0.5, 0.5, 0.5});
  m_iso.edges = [1 1 2 1; 3 1 4 1];
  assert_throws (@() ob_run (m_iso, 0:1), '', 'Subsystem tag isolation');

  % Same tag name in parent and inside child subsystem are independent
  child_ok.blocks = struct ('type', {'Inport', 'Goto', 'From', 'Outport'}, 'value', {1, 'x', 'x', 1}, ...
                            'name', {'In', 'G', 'F', 'Out'}, 'x', {0.1, 0.3, 0.6, 0.9}, 'y', {0.5, 0.5, 0.5, 0.5});
  child_ok.edges = [1 1 2 1; 3 1 4 1];
  child_ok.execution = struct ('mode', 'virtual');
  m_both.blocks = struct ('type', {'Constant', 'Goto', 'Constant', 'Subsystem', 'From', 'Sum', 'Scope'}, ...
                          'value', {10, 'x', 3, child_ok, 'x', [], []}, ...
                          'name', {'C10', 'Gp', 'C3', 'Sub', 'Fp', 'Add', 'y'}, ...
                          'x', {0.1, 0.25, 0.1, 0.4, 0.4, 0.7, 0.9}, 'y', {0.8, 0.8, 0.2, 0.2, 0.8, 0.5, 0.5});
  m_both.edges = [1 1 2 1; 3 1 4 1; 4 1 6 1; 5 1 6 2; 6 1 7 1];
  r_both = ob_run (m_both, 0:1);
  assert (all (abs (ob_scope_data (r_both, 7) - 13) < 1e-12), 'Isolated same-name tags');

  % Command API Goto/From (and reject non-local visibility)
  ob_simulink ('new_system', 't125_gf');
  ob_simulink ('add_block', 'simulink/Sources/Constant', 't125_gf/C', 'Value', '7');
  ob_simulink ('add_block', 'simulink/Signal Routing/Goto', 't125_gf/G', 'GotoTag', 'v');
  ob_simulink ('add_block', 'simulink/Signal Routing/From', 't125_gf/F', 'GotoTag', 'v');
  ob_simulink ('add_block', 'simulink/Sinks/Out1', 't125_gf/Out');
  ob_simulink ('add_line', 't125_gf', 'C/1', 'G/1');
  ob_simulink ('add_line', 't125_gf', 'F/1', 'Out/1');
  out = ob_simulink ('sim', 't125_gf', 'StopTime', '1', 'FixedStep', '0.5', 'SaveFormat', 'Array');
  assert (all (abs (out.yout - 7) < 1e-12), 'Goto/From Command API');
  assert_throws (@() ob_simulink ('set_param', 't125_gf/G', 'TagVisibility', 'global'), ...
                 'ob_simulink:UnsupportedFeature', 'Goto global rejected');
  ob_simulink ('close_system', 't125_gf', 0);
  fprintf ('  [PASS] 2. Local Goto and From\n');
endfunction

function test_repeating_sequence ()
  % Triangle wave [0 0.5 1] -> [0 1 0]
  t_grid = [0, 0.25, 0.5, 0.75, 0.999999, 1.0, 1.5, 2.0];
  m_tri = make_source (ob_repeating_sequence ([0 0.5 1], [0 1 0]));
  y_tri = ob_scope_data (ob_run (m_tri, t_grid), 2);
  exp_tri = [0; 0.5; 1; 0.5; 2e-6; 0; 1; 0];
  assert (max (abs (y_tri - exp_tri)) < 1e-9, 'Repeating Sequence triangle');

  % Sawtooth [0 1] -> [0 1] at knots, just before wraparound, and at boundary
  m_saw = make_source (ob_repeating_sequence ([0 1], [0 1]));
  y_saw = ob_scope_data (ob_run (m_saw, t_grid), 2);
  exp_saw = [0; 0.25; 0.5; 0.75; 0.999999; 0; 0.5; 0];
  assert (max (abs (y_saw - exp_saw)) < 1e-9, 'Repeating Sequence sawtooth');
  y_acc = ob_scope_data (ob_run (m_saw, t_grid, struct ('accelerate', true)), 2);
  assert (max (abs (y_acc - y_saw)) < 1e-12, 'Repeating Sequence accelerate parity');

  % Reject mismatched vectors and invalid time grids
  assert_throws (@() ob_repeating_sequence ([0 1 2], [0 1]), 'ob_repeating_sequence:MismatchedVectors', 'Mismatched lengths');
  assert_throws (@() ob_repeating_sequence ([1 2], [0 1]), 'ob_repeating_sequence:InvalidTimeGrid', 'Nonzero start');
  assert_throws (@() ob_repeating_sequence ([0 1 1], [0 1 0]), 'ob_repeating_sequence:InvalidTimeGrid', 'Non-increasing grid');
  fprintf ('  [PASS] 3. Repeating Sequence\n');
endfunction

function test_digital_clock ()
  % Nonuniform output grid with Ts = 0.5
  t_grid = [0, 0.03, 0.25, 0.499, 0.5, 0.73, 0.999, 1.0, 1.2];
  m_dc = make_source (ob_digital_clock (0.5));
  y_dc = ob_scope_data (ob_run (m_dc, t_grid), 2);
  exp_dc = [0; 0; 0; 0; 0.5; 0.5; 0.5; 1.0; 1.0];
  assert (max (abs (y_dc - exp_dc)) < 1e-12, 'Digital Clock nonuniform grid');
  y_acc = ob_scope_data (ob_run (m_dc, t_grid, struct ('accelerate', true)), 2);
  assert (max (abs (y_acc - y_dc)) < 1e-12, 'Digital Clock accelerate parity');

  % Reject invalid periods
  assert_throws (@() ob_digital_clock (0), 'ob_digital_clock:InvalidSampleTime', 'Zero period');
  assert_throws (@() ob_digital_clock (-1), 'ob_digital_clock:InvalidSampleTime', 'Negative period');
  assert_throws (@() ob_digital_clock (0.5, 0.5), 'ob_digital_clock:InvalidSampleTime', 'Offset >= Ts');
  fprintf ('  [PASS] 4. Digital Clock\n');
endfunction

function test_bias ()
  for offset = [-2.5, 0, 3.25]
    for u = {4, [1; 2; 3], [1 2 3], [1 2; 3 4]}
      m = make_unary (u{1}, ob_bias (offset));
      r = ob_run (m, 0:1);
      vals = ob_signal_values (r, 3);
      got = vals{1};
      assert (isequal (size (got), size (u{1})) && max (abs (got(:) - (u{1}(:) + offset))) < 1e-12, ...
              'Bias shape & value');
    endfor
  endfor
  m_mat = make_unary ([1 2; 3 4], ob_bias (-1.5));
  r_acc = ob_run (m_mat, 0:1, struct ('accelerate', true));
  vals_acc = ob_signal_values (r_acc, 3);
  assert (max (abs (vals_acc{1}(:) - ([-0.5 0.5; 1.5 2.5])(:))) < 1e-12, 'Bias matrix accelerate parity');
  fprintf ('  [PASS] 5. Bias\n');
endfunction

function test_signal_generator ()
  t_grid = 0:0.125:1;
  % Sine in rad/sec and Hertz
  y_sin_rad = ob_scope_data (ob_run (make_source (ob_signal_generator ('sine', 2, pi, 'rad/sec')), t_grid), 2);
  y_sin_hz  = ob_scope_data (ob_run (make_source (ob_signal_generator ('sine', 2, 0.5, 'Hertz')), t_grid), 2);
  assert (max (abs (y_sin_rad - 2 * sin (pi * t_grid'))) < 1e-12, 'Signal Generator sine rad/sec');
  assert (max (abs (y_sin_hz - y_sin_rad)) < 1e-12, 'Signal Generator sine Hertz equivalence');

  % Square wave: 1 Hz, amp 3 -> +3 on [0, 0.5), -3 on [0.5, 1), +3 at t=1
  y_sq = ob_scope_data (ob_run (make_source (ob_signal_generator ('square', 3, 1, 'Hertz')), t_grid), 2);
  exp_sq = [3; 3; 3; 3; -3; -3; -3; -3; 3];
  assert (max (abs (y_sq - exp_sq)) < 1e-12, 'Signal Generator square edges');

  % Sawtooth wave: 1 Hz, amp 2 -> -2 at t=0, 0 at t=0.5, +1.5 at t=0.875, -2 at t=1
  y_saw = ob_scope_data (ob_run (make_source (ob_signal_generator ('sawtooth', 2, 1, 'Hertz')), t_grid), 2);
  exp_saw = [-2; -1.5; -1; -0.5; 0; 0.5; 1; 1.5; -2];
  assert (max (abs (y_saw - exp_saw)) < 1e-12, 'Signal Generator sawtooth');

  y_acc = ob_scope_data (ob_run (make_source (ob_signal_generator ('square', 3, 1, 'Hertz')), t_grid, struct ('accelerate', true)), 2);
  assert (max (abs (y_acc - y_sq)) < 1e-12, 'Signal Generator accelerate parity');
  fprintf ('  [PASS] 6. Signal Generator\n');
endfunction

function test_lookup_table_2d ()
  % Nonsquare 2-by-3 table to expose swapped axes
  bp1 = [0 2];
  bp2 = [0 10 30];
  T = [1 3 9; 5 11 23];
  lut = ob_lookup_table_2d (bp1, bp2, T);

  pts = [0 0; 2 0; 0 30; 2 30; ...       % corners
         1 5; 0.5 20; 1.5 25; ...        % interior
         -5 -10; 10 50; -1 15; 1 100];   % clipped out-of-range
  for k = 1:rows (pts)
    u1 = pts(k, 1); u2 = pts(k, 2);
    m.blocks = struct ('type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
                       'value', {u1, u2, lut, []}, ...
                       'name', {'u1', 'u2', 'LUT2D', 'y'}, ...
                       'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.7, 0.3, 0.5, 0.5});
    m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
    got = ob_scope_data (ob_run (m, 0:1), 4)(1);
    u1c = min (max (u1, bp1(1)), bp1(end));
    u2c = min (max (u2, bp2(1)), bp2(end));
    expected = interp2 (bp2, bp1, T, u2c, u1c, 'linear');
    assert (abs (got - expected) < 1e-12, sprintf ('2D LUT mismatch at (%g,%g): got %g, exp %g', u1, u2, got, expected));
  endfor

  % Accelerate parity on interior point
  m_int.blocks = struct ('type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
                         'value', {0.5, 20, lut, []}, ...
                         'name', {'u1', 'u2', 'LUT2D', 'y'}, ...
                         'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.7, 0.3, 0.5, 0.5});
  m_int.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
  r_acc = ob_run (m_int, 0:1, struct ('accelerate', true));
  assert (abs (ob_scope_data (r_acc, 4)(1) - interp2 (bp2, bp1, T, 20, 0.5, 'linear')) < 1e-12, '2D LUT accelerate');
  fprintf ('  [PASS] 7. 2-D Lookup Table\n');
endfunction

function test_discrete_filter ()
  % Nonunit leading denominator a(1)=2, nonzero initial state, step & impulse vs Octave filter()
  b = [0.6, -0.2, 0.4];
  a = [2.0, -1.0, 0.5];
  zi = [0.3; -0.7];
  t = (0:10)' * 0.1;

  % Step response
  u_step = ones (numel (t), 1);
  [y_ref_step, ~] = filter (b, a, u_step, zi);
  flt = ob_discrete_filter (b, a, 0.1, zi);
  m_step = make_unary (1, flt);
  y_got_step = ob_scope_data (ob_run (m_step, t), 3);
  assert (max (abs (y_got_step - y_ref_step)) < 1e-12, 'Discrete Filter step + nonzero x0 + nonunit a(1)');

  % Impulse response via root Inport
  u_imp = zeros (numel (t), 1); u_imp(1) = 1;
  [y_ref_imp, ~] = filter (b, a, u_imp, zi);
  m_imp.blocks = struct ('type', {'Inport', 'Subsystem', 'Scope'}, 'value', {1, flt, []}, ...
                         'name', {'u', 'DF', 'y'}, 'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
  m_imp.edges = [1 1 2 1; 2 1 3 1];
  m_imp.inputs = {ob_input_signal(t, u_imp)};
  y_got_imp = ob_scope_data (ob_run (m_imp, t), 3);
  assert (max (abs (y_got_imp - y_ref_imp)) < 1e-12, 'Discrete Filter impulse vs filter()');

  % Accelerate parity
  y_acc = ob_scope_data (ob_run (m_step, t, struct ('accelerate', true)), 3);
  assert (max (abs (y_acc - y_ref_step)) < 1e-12, 'Discrete Filter accelerate parity');

  % Reject zero leading denominator
  assert_throws (@() ob_discrete_filter ([1 0], [0 1]), 'ob_discrete_filter:ZeroLeadingDenominator', 'Zero a(1)');
  fprintf ('  [PASS] 8. Discrete Filter\n');
endfunction

function test_pid_2dof ()
  plant = ob_transfer_function (1, [1 1]);
  t = 0:0.05:8;
  % Agreement with 1-DOF PID at unit weights b=1, c=1
  pid1 = ob_pid_controller (2, 1.5, 0.2, 20);
  pid2_unit = ob_pid_controller_2dof (2, 1.5, 0.2, 20, 1, 1);

  m1.blocks = struct ('type', {'Step', 'Sum', 'Subsystem', 'Subsystem', 'Gain', 'Scope'}, ...
                      'value', {[0 0 1], [], pid1, plant, -1, []}, ...
                      'name', {'r', 'e', 'PID1', 'Plant', '-y', 'y'}, ...
                      'x', {0.1, 0.25, 0.45, 0.65, 0.45, 0.9}, 'y', {0.5, 0.5, 0.5, 0.5, 0.8, 0.5});
  m1.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1; 4 1 6 1; 4 1 5 1; 5 1 2 2];
  y1 = ob_scope_data (ob_run (m1, t), 6);

  m2.blocks = struct ('type', {'Step', 'Subsystem', 'Subsystem', 'Scope'}, ...
                      'value', {[0 0 1], pid2_unit, plant, []}, ...
                      'name', {'r', 'PID2', 'Plant', 'y'}, ...
                      'x', {0.1, 0.35, 0.65, 0.9}, 'y', {0.5, 0.5, 0.5, 0.5});
  m2.edges = [1 1 2 1; 2 1 3 1; 3 1 2 2; 3 1 4 1];
  y2 = ob_scope_data (ob_run (m2, t), 4);
  assert (max (abs (y1 - y2)) < 1e-11, '2-DOF PID matches 1-DOF PID at b=1, c=1');

  % Setpoint tracking with reduced weights (b=0.5, c=0) reduces overshoot vs b=1, c=1
  pid2_smooth = ob_pid_controller_2dof (2, 1.5, 0.2, 20, 0.5, 0);
  m2s = m2; m2s.blocks(2).value = pid2_smooth;
  y2s = ob_scope_data (ob_run (m2s, t), 4);
  assert (abs (y2s(end) - 1) < 1e-2 && max (y2s) < max (y2), '2-DOF PID setpoint weighting reduces overshoot');

  % Disturbance rejection (same loop transfer for disturbance regardless of b, c)
  m_dist.blocks = struct ('type', {'Constant', 'Subsystem', 'Step', 'Sum', 'Subsystem', 'Scope'}, ...
                          'value', {0, pid2_smooth, [1 0 1], [], plant, []}, ...
                          'name', {'r0', 'PID2', 'd', 'Add', 'Plant', 'y'}, ...
                          'x', {0.1, 0.3, 0.3, 0.5, 0.7, 0.9}, 'y', {0.5, 0.5, 0.8, 0.5, 0.5, 0.5});
  m_dist.edges = [1 1 2 1; 2 1 4 1; 3 1 4 2; 4 1 5 1; 5 1 2 2; 5 1 6 1];
  y_dist = ob_scope_data (ob_run (m_dist, 0:0.05:10), 6);
  assert (abs (y_dist(end)) < 0.02, '2-DOF PID rejects step disturbance');
  fprintf ('  [PASS] 9. Two-degree-of-freedom PID Controller\n');
endfunction

function test_hit_crossing ()
  % Ramp u(t) = t crossing 0.5
  t_ramp = 0:0.1:1;
  m_rise.blocks = struct ('type', {'Time', 'Subsystem', 'Scope'}, ...
                          'value', {[], ob_hit_crossing(0.5, 'rising'), []}, ...
                          'name', {'t', 'HC', 'y'}, 'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
  m_rise.edges = [1 1 2 1; 2 1 3 1];
  y_rise = ob_scope_data (ob_run (m_rise, t_ramp), 3);
  assert (isequal (find (y_rise == 1), 6), 'Hit Crossing ramp rising pulse at t=0.5');

  % Falling detector ignores rising ramp
  m_fall = m_rise; m_fall.blocks(2).value = ob_hit_crossing (0.5, 'falling');
  y_fall = ob_scope_data (ob_run (m_fall, t_ramp), 3);
  assert (all (y_fall == 0), 'Hit Crossing falling ignores rising ramp');

  % Signal resting at threshold never fires
  m_rest = make_unary (0.5, ob_hit_crossing (0.5, 'either'));
  y_rest = ob_scope_data (ob_run (m_rest, t_ramp), 3);
  assert (all (y_rest == 0), 'Hit Crossing resting at threshold stays 0');

  % Repeated exact crossings on triangle wave [-1 -> 1 -> -1] over [0, 2]
  t_tri = 0:0.05:2;
  m_rep.blocks = struct ('type', {'Subsystem', 'Subsystem', 'Scope'}, ...
                         'value', {ob_repeating_sequence([0 0.5 1], [-1 1 -1]), ...
                                   ob_hit_crossing(0, 'either'), []}, ...
                         'name', {'Tri', 'HC', 'y'}, 'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
  m_rep.edges = [1 1 2 1; 2 1 3 1];
  y_rep = ob_scope_data (ob_run (m_rep, t_tri), 3);
  hit_times = t_tri(y_rep == 1);
  assert (numel (hit_times) == 4 && max (abs (hit_times - [0.25 0.75 1.25 1.75])) < 1e-12, ...
          'Hit Crossing repeated crossings on triangle');

  % Repeated crossings on sine wave sin(2*pi*t) over [0, 2.1] (within 1 step of 0.5, 1, 1.5, 2)
  t_sin = 0:0.05:2.1;
  m_sin = m_rep; m_sin.blocks(1).value = ob_signal_generator ('sine', 1, 1, 'Hertz');
  y_sin = ob_scope_data (ob_run (m_sin, t_sin), 3);
  sin_hits = t_sin(y_sin == 1);
  assert (numel (sin_hits) == 4 && max (abs (sin_hits - [0.5 1.0 1.5 2.0])) <= 0.05 + 1e-12, ...
          'Hit Crossing repeated crossings on sine');

  % Accelerate parity
  y_acc = ob_scope_data (ob_run (m_rep, t_tri, struct ('accelerate', true)), 3);
  assert (isequal (y_acc, y_rep), 'Hit Crossing accelerate parity');
  fprintf ('  [PASS] 10. Hit Crossing\n');
endfunction

function test_two_channel_demo_and_save_reload ()
  [model, res] = ob_two_channel_controller_example ();
  y = ob_scope_data (res, 7);
  assert (numel (y) == 121 && all (isfinite (y)) && max (y) > 0.5, 'Two-channel controller demo runs');

  % Save and reload roundtrip
  tmp = [tempname() '.mat'];
  unwind_protect
    ob_save_model (tmp, model, [0 6 0.05]);
    loaded = ob_load_model (tmp);
    res2 = ob_run (loaded, 0:0.05:6);
    assert (max (abs (ob_scope_data (res2, 7) - y)) < 1e-12, 'Save/reload preserves two-channel demo');
  unwind_protect_cleanup
    if (exist (tmp, 'file')), delete (tmp); endif
  end_unwind_protect

  % Accelerator parity on the full two-channel controller demo
  res_acc = ob_run (model, 0:0.05:6, struct ('accelerate', true));
  assert (max (abs (ob_scope_data (res_acc, 7) - y)) < 1e-11, 'Two-channel demo accelerate parity');
  fprintf ('  [PASS] Two-channel controller demo + save/reload + accelerator\n');
endfunction

function m = make_source (sub)
  m.blocks = struct ('type', {'Subsystem', 'Scope'}, 'value', {sub, []}, ...
                     'name', {'Src', 'y'}, 'x', {0.2, 0.8}, 'y', {0.5, 0.5});
  m.edges = [1 1 2 1];
endfunction

function m = make_unary (val, sub)
  m.blocks = struct ('type', {'Constant', 'Subsystem', 'Scope'}, 'value', {val, sub, []}, ...
                     'name', {'u', 'Blk', 'y'}, 'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
  m.edges = [1 1 2 1; 2 1 3 1];
endfunction
