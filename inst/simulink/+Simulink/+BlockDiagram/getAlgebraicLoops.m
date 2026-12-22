function loops = getAlgebraicLoops (sys)
  % GETALGEBRAICLOOPS  Return algebraic loops detected in a block diagram.
  loops = ob_simulink ('getAlgebraicLoops', sys);
endfunction
