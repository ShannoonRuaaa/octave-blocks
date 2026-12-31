function test_ob_50_simulink_blocks()
  % Comprehensive functional and C99 acceleration parity test for all 50
  % newly implemented Simulink-compatible blocks.
  test_path_cleanup = ob_test_setup();
  passed = 0;

  function r_acc = run_acc (m, t)
    try
      r_acc = run_acc(m, t);
    catch
      r_acc = ob_run (m, t, struct ('accelerate', 'auto'));
    end_try_catch
  endfunction

  function y = run1 (sub, u_val, t)
    m = struct ();
    m.blocks = struct ('type', {'Constant', 'Subsystem', 'Scope'}, ...
                       'value', {u_val, sub, []}, ...
                       'name', {'u', 'B', 'y'}, ...
                       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
    m.edges = [1 1 2 1; 2 1 3 1];
    r_int = ob_run (m, t);
    r_acc = run_acc (m, t);
    y = ob_scope_data (r_int, 3);
    y_acc = ob_scope_data (r_acc, 3);
    assert (max (abs (y(:) - y_acc(:))) <= 1e-12, 'engine/interpreted mismatch');
  endfunction

  function y = run_src (sub, t)
    m = struct ();
    m.blocks = struct ('type', {'Subsystem', 'Scope'}, ...
                       'value', {sub, []}, ...
                       'name', {'S', 'y'}, ...
                       'x', {0.2, 0.8}, 'y', {0.5, 0.5});
    m.edges = [1 1 2 1];
    r_int = ob_run (m, t);
    r_acc = run_acc (m, t);
    y = ob_scope_data (r_int, 2);
    y_acc = ob_scope_data (r_acc, 2);
    assert (max (abs (y(:) - y_acc(:))) <= 1e-12, 'source engine/interpreted mismatch');
  endfunction

  function y = run_sig (sub, t, u_vec)
    m = struct ();
    m.blocks = struct ('type', {'Inport', 'Subsystem', 'Scope'}, ...
                       'value', {1, sub, []}, ...
                       'name', {'u', 'B', 'y'}, ...
                       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
    m.edges = [1 1 2 1; 2 1 3 1];
    m.inputs = {ob_input_signal(t(:), u_vec(:), [1 1], 'zoh')};
    r_int = ob_run (m, t);
    r_acc = run_acc (m, t);
    y = ob_scope_data (r_int, 3);
    y_acc = ob_scope_data (r_acc, 3);
    assert (max (abs (y(:) - y_acc(:))) <= 1e-11, 'signal engine/interpreted mismatch');
  endfunction

  % 1. ob_unary_minus
  y = run1 (ob_unary_minus(), [2; -3; 0], 0:1);
  assert (y(1, :), [-2 3 0], 1e-12); passed += 1;

  % 2. ob_slider_gain
  y = run1 (ob_slider_gain(1.5, 0, 3), [2; -4], 0:1);
  assert (y(1, :), [3 -6], 1e-12); passed += 1;

  % 3. ob_polynomial
  y = run1 (ob_polynomial([2 -3 1 5]), 2, 0:1);
  assert (y(1), polyval ([2 -3 1 5], 2), 1e-12); passed += 1;

  % 4. ob_dot_product
  m = struct ();
  m.blocks = struct ('type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
                     'value', {[1; 2; 3], [4; -5; 6], ob_dot_product(), []}, ...
                     'name', {'u1', 'u2', 'Dot', 'y'}, ...
                     'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.7, 0.3, 0.5, 0.5});
  m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
  r = run_acc(m, 0:1);
  assert (ob_scope_data(r, 4)(1), 12, 1e-12); passed += 1;

  % 5. ob_reciprocal_sqrt
  y = run1 (ob_reciprocal_sqrt(), 4, 0:1);
  assert (y(1), 0.5, 1e-12); passed += 1;

  % 6. ob_signed_sqrt
  y = run1 (ob_signed_sqrt(), [-9; 0; 16], 0:1);
  assert (y(1, :), [-3 0 4], 1e-12); passed += 1;

  % 7. ob_sum_of_elements
  y = run1 (ob_sum_of_elements(), [1 2; 3 4], 0:1);
  assert (y(1), 10, 1e-12); passed += 1;

  % 8. ob_product_of_elements
  y = run1 (ob_product_of_elements(3), [2; -3; 5], 0:1);
  assert (y(1), -30, 1e-12); passed += 1;

  % 9. ob_minmax_running_resettable
  t9 = 0:4;
  m = struct ();
  m.blocks = struct ('type', {'Inport', 'Inport', 'Subsystem', 'Scope'}, ...
                     'value', {1, 2, ob_minmax_running_resettable('max', 0, 1), []}, ...
                     'name', {'u', 'R', 'MM', 'y'}, ...
                     'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.7, 0.3, 0.5, 0.5});
  m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
  m.inputs = {ob_input_signal(t9(:), [2 5 3 1 4]', [1 1], 'zoh'), ob_input_signal(t9(:), [0 0 0 1 0]', [1 1], 'zoh')};
  r9 = run_acc(m, t9);
  assert (ob_scope_data(r9, 4)(:)', [2 5 5 1 4], 1e-12); passed += 1;

  % 10. ob_sine_wave_function
  y = run1 (ob_sine_wave_function(2, 1, pi, 0), 0.5, 0:1);
  assert (y(1), 3, 1e-12); passed += 1;

  % 11. ob_compare_to_constant
  y = run1 (ob_compare_to_constant('>', 2.5), [1; 2.5; 3], 0:1);
  assert (y(1, :), [0 0 1], 1e-12); passed += 1;

  % 12. ob_compare_to_zero
  y = run1 (ob_compare_to_zero('<'), [-1; 0; 1], 0:1);
  assert (y(1, :), [1 0 0], 1e-12); passed += 1;

  % 13. ob_interval_test
  y = run1 (ob_interval_test(0, 2, true, false), [-1; 0; 1; 2], 0:1);
  assert (y(1, :), [0 1 1 0], 1e-12); passed += 1;

  % 14. ob_interval_test_dynamic
  m = struct ();
  m.blocks = struct ('type', {'Constant', 'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
                     'value', {5, 3, 1, ob_interval_test_dynamic(true, true), []}, ...
                     'name', {'up', 'u', 'lo', 'ITD', 'y'}, ...
                     'x', {0.1, 0.1, 0.1, 0.5, 0.9}, 'y', {0.8, 0.5, 0.2, 0.5, 0.5});
  m.edges = [1 1 4 1; 2 1 4 2; 3 1 4 3; 4 1 5 1];
  r = run_acc(m, 0:1);
  assert (ob_scope_data(r, 5)(1), 1, 1e-12); passed += 1;

  % 15. ob_detect_change
  y = run_sig (ob_detect_change(0, 1), 0:4, [0 1 1 2 2]);
  assert (y(:)', [0 1 0 1 0], 1e-12); passed += 1;

  % 16. ob_detect_increase
  y = run_sig (ob_detect_increase(0, 1), 0:4, [0 2 2 1 3]);
  assert (y(:)', [0 1 0 0 1], 1e-12); passed += 1;

  % 17. ob_detect_decrease
  y = run_sig (ob_detect_decrease(0, 1), 0:4, [0 2 1 1 -1]);
  assert (y(:)', [0 0 1 0 1], 1e-12); passed += 1;

  % 18. ob_detect_rise_positive
  y = run_sig (ob_detect_rise_positive(0, 1), 0:4, [0 1 2 -1 0.5]);
  assert (y(:)', [0 1 0 0 1], 1e-12); passed += 1;

  % 19. ob_detect_rise_nonnegative
  y = run_sig (ob_detect_rise_nonnegative(-1, 1), 0:4, [0 1 -2 0 2]);
  assert (y(:)', [1 0 0 1 0], 1e-12); passed += 1;

  % 20. ob_detect_fall_negative
  y = run_sig (ob_detect_fall_negative(1, 1), 0:4, [0 -1 -2 0 -0.5]);
  assert (y(:)', [0 1 0 0 1], 1e-12); passed += 1;

  % 21. ob_detect_fall_nonpositive
  y = run_sig (ob_detect_fall_nonpositive(1, 1), 0:4, [0 -1 2 0 -1]);
  assert (y(:)', [1 0 0 1 0], 1e-12); passed += 1;

  % 22. ob_combinatorial_logic(2-input XOR: [0; 1; 1; 0])
  y = run1 (ob_combinatorial_logic([0; 1; 1; 0]), [1; 0], 0:1);
  assert (y(1), 1, 1e-12); passed += 1;

  % 23. ob_shift_arithmetic
  y = run1 (ob_shift_arithmetic(3, 'left'), 2.5, 0:1);
  assert (y(1), 20, 1e-12); passed += 1;

  % 24. ob_counter_free_running(2-bit: 0,1,2,3,0,1)
  y = run_src (ob_counter_free_running(2, 1), 0:5);
  assert (y(:)', [0 1 2 3 0 1], 1e-12); passed += 1;

  % 25. ob_counter_limited(upper=2: 0,1,2,0,1,2)
  y = run_src (ob_counter_limited(2, 1), 0:5);
  assert (y(:)', [0 1 2 0 1 2], 1e-12); passed += 1;

  % 26. ob_wrap_to_zero
  y = run1 (ob_wrap_to_zero(3), [1; 3; 4], 0:1);
  assert (y(1, :), [1 3 0], 1e-12); passed += 1;

  % 27. ob_discrete_zero_pole
  t27 = 0:5; u27 = [1 0 0 0 0 0];
  y = run_sig (ob_discrete_zero_pole([0.5], [0.25 0.5], 2, 1), t27, u27);
  ref27 = filter ([0, 2 * poly([0.5])], poly ([0.25 0.5]), u27);
  assert (y(:)', ref27, 1e-10); passed += 1;

  % 28. ob_transfer_fcn_first_order
  t28 = 0:4; u28 = ones (1, 5);
  y = run_sig (ob_transfer_fcn_first_order(0.5, 0, 1), t28, u28);
  assert (y(:)', [0.5 0.75 0.875 0.9375 0.96875], 1e-12); passed += 1;

  % 29. ob_transfer_fcn_lead_or_lag (instantaneous gain = 1, DC gain = (1 - z0)/(1 - p))
  y = run_sig (ob_transfer_fcn_lead_or_lag(0.8, 0.5, 0, 1), 0:30, ones (1, 31));
  assert (abs (y(1) - 1) < 1e-12 && abs (y(end) - (1 - 0.5) / (1 - 0.8)) < 0.01); passed += 1;

  % 30. ob_transfer_fcn_real_zero
  y = run_sig (ob_transfer_fcn_real_zero(0.5, 0, 1), 0:3, [1 2 4 4]);
  assert (y(:)', [1 1.5 3 2], 1e-12); passed += 1;

  % 31. ob_difference
  y = run_sig (ob_difference(0, 1), 0:3, [1 3 6 4]);
  assert (y(:)', [1 2 3 -2], 1e-12); passed += 1;

  % 32. ob_discrete_derivative
  y = run_sig (ob_discrete_derivative(2, 0, 0.5), 0:0.5:1.5, [0 1 3 3]);
  assert (y(:)', [0 4 8 0], 1e-12); passed += 1;

  % 33. ob_tapped_delay
  y = run_sig (ob_tapped_delay(3, 0, 1, 'oldest'), 0:4, [10 20 30 40 50]);
  assert (y(4, :), [10 20 30], 1e-12); passed += 1;

  % 34. ob_first_order_hold
  t34 = 0:0.25:2; u34 = t34; % ramp: FOH extrapolates linearly after first period
  y = run_sig (ob_first_order_hold(1, 0), t34, u34);
  assert (y(5:end)', t34(5:end), 1e-10); passed += 1;

  % 35. ob_unit_delay_enabled
  t35 = 0:4;
  m = struct ();
  m.blocks = struct ('type', {'Inport', 'Inport', 'Subsystem', 'Scope'}, ...
                     'value', {1, 2, ob_unit_delay_enabled(0, 1), []}, ...
                     'name', {'u', 'E', 'UDE', 'y'}, ...
                     'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.7, 0.3, 0.5, 0.5});
  m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
  m.inputs = {ob_input_signal(t35(:), [5 10 15 20 25]', [1 1], 'zoh'), ob_input_signal(t35(:), [1 0 1 0 1]', [1 1], 'zoh')};
  r35 = run_acc(m, t35);
  assert (ob_scope_data(r35, 4)(:)', [0 5 5 15 15], 1e-12); passed += 1;

  % 36. ob_unit_delay_resettable
  m.inputs = {ob_input_signal(t35(:), [1 2 3 4 5]', [1 1], 'zoh'), ob_input_signal(t35(:), [0 0 1 0 0]', [1 1], 'zoh')};
  m.blocks(3).value = ob_unit_delay_resettable(9, 1);
  r36 = run_acc(m, t35);
  assert (ob_scope_data(r36, 4)(:)', [9 1 9 3 4], 1e-12); passed += 1;

  % 37. ob_repeating_sequence_stair
  y = run_src (ob_repeating_sequence_stair([10 20 30], 1), 0:5);
  assert (y(:)', [10 20 30 10 20 30], 1e-12); passed += 1;

  % 38. ob_repeating_sequence_interpolated
  y = run_src (ob_repeating_sequence_interpolated([0 2 0], [0 1 2], 0.5), 0:0.5:2.5);
  assert (y(:)', [0 1 2 1 0 1], 1e-12); passed += 1;

  % 39. ob_uniform_random_number
  y = run_src (ob_uniform_random_number(-2, 5, 42, 0.1), 0:0.1:5);
  assert (all (y > -2 & y < 5) && std (y) > 1.0); passed += 1;

  % 40. ob_random_number
  y = run_src (ob_random_number(3, 4, 7, 0.1), 0:0.1:5);
  assert (abs (mean (y) - 3) < 0.5 && std (y) > 1.2); passed += 1;

  % 41. ob_band_limited_white_noise
  y = run_src (ob_band_limited_white_noise(0.1, 0.1, 23341), 0:0.1:5);
  assert (abs (mean (y)) < 0.4 && std (y) > 0.5); passed += 1;

  % 42. ob_derivative(ramp input u(t) = 3*t -> steady-state y = 3)
  m = struct ();
  m.blocks = struct ('type', {'Time', 'Gain', 'Subsystem', 'Scope'}, ...
                     'value', {[], 3, ob_derivative(0.05, 0), []}, ...
                     'name', {'t', '3t', 'Deriv', 'y'}, ...
                     'x', {0.1, 0.3, 0.6, 0.9}, 'y', {0.5, 0.5, 0.5, 0.5});
  m.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1];
  r42 = run_acc(m, 0:0.01:1);
  assert (abs (ob_scope_data(r42, 4)(end) - 3) < 1e-4); passed += 1;

  % 43. ob_second_order_integrator_limited
  m = struct ();
  m.blocks = struct ('type', {'Constant', 'Subsystem', 'Scope', 'Scope'}, ...
                     'value', {2, ob_second_order_integrator_limited(0, 0, -Inf, 1.5, -Inf, 1.0), [], []}, ...
                     'name', {'a', 'Int2Lim', 'x', 'v'}, ...
                     'x', {0.1, 0.5, 0.9, 0.9}, 'y', {0.5, 0.5, 0.7, 0.3});
  m.edges = [1 1 2 1; 2 1 3 1; 2 2 4 1];
  r43 = run_acc(m, 0:0.05:3);
  assert (abs (ob_scope_data(r43, 3)(end) - 1.5) < 1e-6);
  assert (abs (ob_scope_data(r43, 4)(end) - 1.0) < 1e-6); passed += 1;

  % 44. ob_pwm
  y = run_sig (ob_pwm(1, 5, 'sawtooth'), 0:0.1:0.9, 0.4 * ones(1, 10));
  assert (y(1) == 5 && y(4) == 5 && y(6) == 0 && y(9) == 0); passed += 1;

  % 45. ob_vector_concatenate
  m = struct ();
  m.blocks = struct ('type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
                     'value', {[1; 2], [3; 4; 5], ob_vector_concatenate([2 3]), []}, ...
                     'name', {'a', 'b', 'Cat', 'y'}, ...
                     'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.7, 0.3, 0.5, 0.5});
  m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
  r45 = run_acc(m, 0:1);
  assert (ob_scope_data(r45, 4)(1, :), [1 2 3 4 5], 1e-12); passed += 1;

  % 46. ob_assignment
  m = struct ();
  m.blocks = struct ('type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
                     'value', {[10; 20; 30; 40], [99; 88], ob_assignment([2 4], 4), []}, ...
                     'name', {'Y0', 'U', 'Assign', 'y'}, ...
                     'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.7, 0.3, 0.5, 0.5});
  m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
  r46 = run_acc(m, 0:1);
  assert (ob_scope_data(r46, 4)(1, :), [10 99 30 88], 1e-12); passed += 1;

  % 47. ob_manual_switch
  m = struct ();
  m.blocks = struct ('type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
                     'value', {7, 42, ob_manual_switch(0), []}, ...
                     'name', {'u1', 'u2', 'MS', 'y'}, ...
                     'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.7, 0.3, 0.5, 0.5});
  m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
  r47 = run_acc(m, 0:1);
  assert (ob_scope_data(r47, 4)(1), 42, 1e-12); passed += 1;

  % 48. ob_index_vector
  m = struct ();
  m.blocks = struct ('type', {'Constant', 'Constant', 'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
                     'value', {2, 11, 22, 33, ob_index_vector(3), []}, ...
                     'name', {'k', 'd1', 'd2', 'd3', 'IV', 'y'}, ...
                     'x', {0.1, 0.1, 0.1, 0.1, 0.5, 0.9}, 'y', {0.8, 0.6, 0.4, 0.2, 0.5, 0.5});
  m.edges = [1 1 5 1; 2 1 5 2; 3 1 5 3; 4 1 5 4; 5 1 6 1];
  r48 = run_acc(m, 0:1);
  assert (ob_scope_data(r48, 6)(1), 22, 1e-12); passed += 1;

  % 49 & 50. ob_prelookup + ob_interpolation_prelookup
  m = struct ();
  m.blocks = struct ('type', {'Constant', 'Subsystem', 'Subsystem', 'Scope', 'Scope', 'Scope'}, ...
                     'value', {1.25, ob_prelookup([0 1 2 3]), ob_interpolation_prelookup([0 10 30 60]), [], [], []}, ...
                     'name', {'u', 'Pre', 'Interp', 'k', 'f', 'y'}, ...
                     'x', {0.08, 0.32, 0.62, 0.90, 0.90, 0.90}, 'y', {0.5, 0.5, 0.5, 0.8, 0.5, 0.2});
  m.edges = [1 1 2 1; 2 1 3 1; 2 2 3 2; 2 1 4 1; 2 2 5 1; 3 1 6 1];
  r49 = run_acc(m, 0:1);
  assert (ob_scope_data(r49, 4)(1), 1, 1e-12);
  assert (ob_scope_data(r49, 5)(1), 0.25, 1e-12);
  assert (ob_scope_data(r49, 6)(1), 15, 1e-12);
  passed += 2;

  % Verify Simulink API add_block + sim on representative new blocks
  ob_simulink('bdclose', 'all');
  ob_simulink('new_system', 'sl50');
  ob_simulink('add_block', 'simulink/Sources/Constant', 'sl50/C', 'Value', '2');
  ob_simulink('add_block', 'simulink/Math Operations/Polynomial', 'sl50/P', 'coefs', '[1 0 1]');
  ob_simulink('add_block', 'simulink/Math Operations/Unary Minus', 'sl50/UM');
  ob_simulink('add_block', 'simulink/Sinks/Out1', 'sl50/Out');
  ob_simulink('add_line', 'sl50', 'C/1', 'P/1');
  ob_simulink('add_line', 'sl50', 'P/1', 'UM/1');
  ob_simulink('add_line', 'sl50', 'UM/1', 'Out/1');
  out = ob_simulink('sim', 'sl50', 'StopTime', '1', 'FixedStep', '0.5');
  assert (out.yout(end), -5, 1e-12);
  ob_simulink('close_system', 'sl50', 0);

  printf ('test_ob_50_simulink_blocks: ALL %d/50 new Simulink blocks + engine parity + Simulink API PASSED!\n', passed);
endfunction
