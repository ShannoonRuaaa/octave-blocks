function yes = ob_legacy_solver ()
  % Reproduce 1.0.1 step accounting and command-model RK4 endpoints.
  yes = strcmp (getenv ('OB_SOLVER_COMPATIBILITY'), '1.0.1');
endfunction
