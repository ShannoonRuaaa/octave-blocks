function y = ob_simulink_fcn_default (u)
  % Evaluate the Simulink Fcn block's default two-element expression.
  if (! isvector (u) || numel (u) < 2)
    error ('ob_simulink:InvalidInput', 'the default Fcn expression requires a vector with at least two elements');
  endif
  y = sin (u(1) * exp (2.3 * (-u(2))));
endfunction
