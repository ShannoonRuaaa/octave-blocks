function xinit = getInitialState (sys)
  % GETINITIALSTATE  Return the initial state structure of a block diagram.
  xinit = ob_simulink ('getInitialState', sys);
endfunction
