function model = ob_dc_motor (R = 1, L = .5, J = .01, b = .1, Kt = .01, Ke = .01, x0 = [0; 0], ports = 'voltage')
  % OB_DC_MOTOR  Armature voltage and optional load torque to shaft speed in rad/s.
  %   model = ob_dc_motor (R, L, J, b, Kt, Ke, x0, ports)
  % 'voltage' retains the single input and zero load. 'split' adds a
  % second input in N m. Positive load opposes positive shaft rotation.
  % 'stacked' accepts [voltage; load torque] at one input.
  % SI units. State = [armature current; angular speed]. J is inertia,
  % b viscous damping, Kt torque constant and Ke back EMF constant.
  % Example: motor = ob_dc_motor (1, .5, .01, .1, .01, .01);
  for p = {R, L, J, Kt, Ke}
    validateattributes (p{1}, {'numeric'}, {'scalar','real','finite','positive'});
  endfor
  validateattributes (b, {'numeric'}, {'scalar','real','finite','nonnegative'});
  R = double (R); L = double (L); J = double (J);
  b = double (b); Kt = double (Kt); Ke = double (Ke);
  A = [-R/L, -Ke/L; Kt/J, -b/J];
  switch (ports)
    case 'voltage'
      model = ob_state_space (A, [1/L; 0], [0 1], 0, x0);
      model.port_shapes = {[1 1]};
    case {'stacked', 'split'}
      model = ob_state_space (A, diag ([1/L, -1/J]), [0 1], [0 0], x0);
      model.port_shapes = {[2 1]};
      if (strcmp (ports, 'split'))
        plant = model;
        model = ob_builder_block ();
        [model, v] = ob_builder_block (model, 'Inport', 1, 'Voltage', .08, .25);
        [model, t] = ob_builder_block (model, 'Inport', 2, 'Load torque', .08, .75);
        [model, u] = ob_builder_block (model, 'Subsystem', ob_mux ([1 1]), ...
                                       'Stack inputs', .36, .5, [v t]);
        [model, w] = ob_builder_block (model, 'Subsystem', plant, 'Motor', .65, .5, u);
        model = ob_builder_block (model, 'Outport', 1, 'Speed', .92, .5, w);
        model.port_shapes = {[1 1], [1 1]};
      endif
    otherwise
      error ('octave_blocks:MotorPorts', 'Choose voltage, stacked or split motor ports');
  endswitch
endfunction
