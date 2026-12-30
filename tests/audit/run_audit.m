function run_audit ()
  % Invoke from a fresh Octave session in the checkout root.
  ob_setup ('tests');
  ob_simulink_setup ();
  here = fileparts (mfilename ('fullpath'));
  addpath (fullfile (here, 'contracts'), fullfile (here, 'solver'), ...
           fullfile (here, 'scaling'));
  test_ob_sdi_contracts ();
  test_ob_workspace_contracts ();
  test_ob_accelerator_contracts ();
  audit_solver ();
  audit_scaling ('', 1);
  test_ob_simulink_phase1 ();
  test_ob_simulink_wave_a ();
  test_ob_simulink_wave_b ();
  test_ob_simulink_stage3 ();
  test_ob_simulink_stage4 ();
endfunction
