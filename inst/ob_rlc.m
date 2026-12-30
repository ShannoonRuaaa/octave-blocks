function model = ob_rlc (R = 1, L = 1, C = 1, x0 = [0; 0])
  % OB_RLC  Series RLC subsystem, input voltage to capacitor voltage.
  %   model = ob_rlc (R, L, C, x0)
  % Use ohms, henries and farads. State = [current; capacitor voltage].
  % Example: plant = ob_rlc (2, 1, 1);
  validateattributes (R, {'numeric'}, {'scalar','real','finite','nonnegative'});
  validateattributes (L, {'numeric'}, {'scalar','real','finite','positive'});
  validateattributes (C, {'numeric'}, {'scalar','real','finite','positive'});
  R = double (R); L = double (L); C = double (C);
  model = ob_state_space ([-R/L, -1/L; 1/C, 0], [1/L; 0], [0 1], 0, x0);
  model.port_shapes = {[1 1]};
endfunction
