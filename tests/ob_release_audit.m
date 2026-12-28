function ob_release_audit (group)
  % Mirror the release workflow in both platform runners. Keep each group
  % in a separate process so command compatibility settings stay local.
  original = path ();
  restore = onCleanup (@() path (original));
  addpath (fullfile (fileparts (mfilename ('fullpath')), 'audit'));
  switch (group)
    case 'contracts'
      run_audit ();
    case 'design'
      ob_simulink_setup ();
      audit_design_data ();
      test_ob_routing_clocks ();
      test_ob_hybrid ();
      test_ob_motor_load ();
    case 'exports'
      test_ob_solver_dispatch ();
      test_ob_fixed_step_codegen ();
      test_ob_fixed_step_engine ();
      test_ob_codegen_prefix ();
      test_ob_ode45_observer ();
      test_ob_ode23_observer ();
      test_ob_ida_observer ();
      test_ob_conditional_observer ();
      test_ob_event_observer ();
      test_ob_observer_feedback ();
      test_ob_diagram_hierarchy ();
      test_ob_inherited_widths ();
      test_ob_compiled_dimensions ();
    case 'clocks'
      test_ob_virtual_clocks ();
      test_ob_gated_clocks ();
      test_ob_control_clocks ();
      test_ob_inner_clocks ();
      test_ob_mixed_clocks ();
      test_ob_offset_arithmetic ();
      test_ob_feedback_clocks ();
      test_ob_offset_delays ();
      test_ob_integrator_clocks ();
      test_ob_integrator_methods ();
      test_ob_integrator_limits ();
      test_ob_integrator_channels ();
      test_ob_integrator_reset ();
      test_ob_reset_rates ();
      test_ob_irregular_reset ();
      test_ob_inherited_step ();
      test_ob_trigger_step ();
      test_ob_nested_trigger ();
      test_ob_equal_periods ();
      test_ob_external_initial ();
      test_ob_initial_setting ();
    case 'adaptive'
      test_ob_auto_integrator ();
      test_ob_variable_integrator ();
      test_ob_stiff_mesh ();
      test_ob_stiff_input_clocks ();
      test_ob_stiff_cycles ();
      test_ob_ida_conditional ();
      test_ob_ida_offsets ();
      test_ob_ode45_accelerator ();
      test_ob_ode23_mesh ();
      test_ob_ode23_delay ();
      test_ob_ode45_delay ();
      test_ob_compiled_delay_mesh ();
      test_ob_requested_delay ();
      test_ob_delay_boundary ();
      test_ob_delay_broadcast ();
      test_ob_delay_expression ();
      test_ob_delay_sources ();
      test_ob_delay_workspace_events ();
      test_ob_delay_cascade ();
      test_ob_clocked_delay ();
      test_ob_inherited_delay_clock ();
      test_ob_conditional_delay ();
      test_ob_delay_crossings ();
      test_ob_delayed_controls ();
      test_ob_ode45_conditional ();
      test_ob_ode45_offsets ();
      test_ob_event_mesh_accelerator ();
      test_ob_stiff_accelerator ();
      test_ob_periodic_accelerator ();
      test_ob_hybrid_mesh ();
      test_ob_conditional_mesh ();
      test_ob_trigger_mesh ();
      test_ob_workspace_mesh ();
      test_ob_workspace_accelerator ();
      test_ob_workspace_jumps ();
      test_ob_workspace_endings ();
      test_ob_rapid_workspace ();
    case 'crossings'
      test_ob_event_cascade ();
      test_ob_adaptive_cascade ();
      test_ob_stiff_roots ();
      test_ob_stiff_inputs ();
      test_ob_control_roots ();
      test_ob_state_roots ();
      test_ob_nested_state_roots ();
      test_ob_routed_roots ();
      test_ob_mixed_state_roots ();
      test_ob_table_state_roots ();
      test_ob_jump_controls ();
      test_ob_held_controls ();
      test_ob_combined_roots ();
      test_ob_interior_roots ();
    otherwise
      error ('ob_release_audit: unknown group %s',group);
  endswitch
endfunction
