function flags = ob_c_solver_libraries (solver, continuous)
  flags = {};
  if (continuous && strcmp (solver, 'ode15s'))
    flags = {'-lsundials_ida','-lsundials_nvecserial','-lsundials_sunlinsoldense', ...
             '-lsundials_sunmatrixdense','-lsundials_core'};
  endif
endfunction
