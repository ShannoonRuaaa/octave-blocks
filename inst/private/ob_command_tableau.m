function [error_weights, dense, retry_floor] = ob_command_tableau (order, delayed = false)
  % R2026b ode23 delay feedback halves a rejected trial at most on
  % the first retry. Other controllers can shrink it by a factor of ten.
  retry_floor = 0.1;
  if (delayed && order == 3), retry_floor = 0.5; endif
  % Embedded error and continuous extension shared by sim and generated C.
  % Columns multiply z, z^2, z^3 and z^4 at the fractional step z.
  if (order == 3)
    error_weights = [-5/72, 1/12, 1/9, -1/8];
    % Cubic Hermite with endpoint slopes from Bogacki-Shampine.
    dense = [1 -4/3 5/9 0; 0 1 -2/3 0; 0 4/3 -8/9 0; 0 -1 1 0];
  elseif (order == 5)
    error_weights = [71/57600, 0, -71/16695, 71/1920, -17253/339200, 22/525, -1/40];
    dense = [1 -183/64 37/12 -145/128;
             0 0 0 0;
             0 1500/371 -1000/159 1000/371;
             0 -125/32 125/12 -375/64;
             0 9477/3392 -729/106 25515/6784;
             0 -11/7 11/3 -55/28;
             0 3/2 -4 5/2];
  else
    error ('ob_command_tableau: unsupported order %d', order);
  endif
endfunction
