function model = ob_dc_motor (R = 1, L = .5, J = .01, b = .1, Kt = .01, Ke = .01, x0 = [0; 0])
  % OB_DC_MOTOR  Armature voltage to shaft speed in rad/s at zero load torque.
  %   model = ob_dc_motor (R, L, J, b, Kt, Ke, x0)
  % SI units. State = [armature current; angular speed]. J is inertia,
  % b viscous damping, Kt torque constant and Ke back EMF constant.
  % Example: motor = ob_dc_motor (1, .5, .01, .1, .01, .01);
  for p = {R, L, J, Kt, Ke}
    validateattributes (p{1}, {'numeric'}, {'scalar','real','finite','positive'});
  endfor
  validateattributes (b, {'numeric'}, {'scalar','real','finite','nonnegative'});
  R = double (R); L = double (L); J = double (J);
  b = double (b); Kt = double (Kt); Ke = double (Ke);
  model = ob_state_space ([-R/L, -Ke/L; Kt/J, -b/J], [1/L; 0], [0 1], 0, x0);
  model.port_shapes = {[1 1]};
endfunction
