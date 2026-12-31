function model = ob_observer_feedback_example ()
  % Estimate current and voltage in a series RLC circuit from voltage alone.
  % Example: octave_blocks (ob_observer_feedback_example ());
  % Scope 8 measures the plant voltage and Scope 12 shows both estimates.
  A = [-2 -1; 1 0]; B = [1;0]; C = [0 1];
  [Ad, Bd] = ob_c2d_state_space (A, B, C, 0, .1);
  observer = ob_luenberger_observer (Ad, Bd, C, 0, [.1;.2], [], [.1 0], 'split');
  % At equilibrium the applied voltage equals the capacitor voltage.
  % u = 2 - .5*estimated_current - estimated_voltage gives one volt.
  model = ob_hybrid_loop (ob_rlc (2, 1, 1, [.1;.2]), [.5 1], ...
                          [.05 0; .2 0], [0;2], 0, observer);
endfunction
