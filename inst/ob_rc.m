function model = ob_rc (R = 1000, C = 1e-6, v0 = 0)
  % OB_RC  RC low-pass subsystem, input voltage to capacitor voltage.
  %   model = ob_rc (R, C, v0)
  % Use ohms, farads and volts. Example: plant = ob_rc (1000, 1e-6);
  validateattributes (R, {'numeric'}, {'scalar','real','finite','positive'});
  validateattributes (C, {'numeric'}, {'scalar','real','finite','positive'});
  rate = 1 / (double (R) * double (C));
  model = ob_state_space (-rate, rate, 1, 0, v0);
  model.port_shapes = {[1 1]};
endfunction
