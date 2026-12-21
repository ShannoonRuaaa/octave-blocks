function y = ob_simulink_fcn_builtin (u)
  % Evaluate the built-in/Fcn default expression sin(u[1]).
  if (isempty (u) || ! isvector (u))
    error ('ob_simulink:InvalidInput', 'the built-in Fcn expression requires a scalar or vector');
  endif
  y = sin (u(1));
endfunction
