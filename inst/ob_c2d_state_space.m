function [Ad, Bd, Cd, Dd] = ob_c2d_state_space (A, B, C, D, Ts, method = 'zoh')
% OB_C2D_STATE_SPACE  Discretize a continuous state-space model without extra packages.
%   [Ad, Bd, Cd, Dd] = ob_c2d_state_space (A, B, C, D, Ts)
%   [Ad, Bd, Cd, Dd] = ob_c2d_state_space (A, B, C, D, Ts, method)
%
%   Discretizes
%       x' = A*x + B*u,  y = C*x + D*u
%   at sample period Ts > 0 using Octave's built-in expm() (for 'zoh',
%   Van Loan block matrix exponential) or bilinear transform ('tustin').
%   Pass the returned matrices directly to ob_discrete_state_space().
%
%   Inputs:
%     A       n-by-n state matrix (required)
%     B       n-by-m input matrix (required; [] with D = [] for no input)
%     C       p-by-n output matrix (required, p >= 1)
%     D       p-by-m feedthrough matrix (required)
%     Ts      sample period, a finite positive scalar (required)
%     method  'zoh' (default, zero-order hold) or 'tustin' (bilinear,
%             case-insensitive); 'tustin' needs I - Ts/2*A nonsingular
%   A, B, C and D must be finite real full numeric matrices.
%
%   Outputs:
%     Ad, Bd, Cd, Dd  discrete matrices of x[k+1] = Ad*x[k] + Bd*u[k],
%                     y[k] = Cd*x[k] + Dd*u[k].  'zoh' keeps Cd = C and
%                     Dd = D; 'tustin' returns the bilinear realization
%                     with Bd and Cd both scaled by sqrt(Ts), so its state
%                     is not the continuous state x (the input-output
%                     response is that of s = (2/Ts)*(z - 1)/(z + 1)).
%
%   Example:
%     % 1/(s + 1) sampled with a zero-order hold at Ts = 0.1
%     [Ad, Bd, Cd, Dd] = ob_c2d_state_space (-1, 1, 1, 0, 0.1);
%     % Ad = exp(-0.1), Bd = 1 - exp(-0.1)
%     model = ob_discrete_state_space (Ad, Bd, Cd, Dd, 0.1);
%     [Ad, Bd, Cd, Dd] = ob_c2d_state_space (-1, 1, 1, 0, 0.1, 'tustin');

  if (nargin < 5 || nargin > 6)
    error ('ob_c2d_state_space: supply A, B, C, D, Ts[, method]');
  endif
  if (! isnumeric (Ts) || ! isreal (Ts) || ! isscalar (Ts) || ! isfinite (Ts) || Ts <= 0)
    error ('ob_c2d_state_space: Ts must be a finite positive scalar');
  endif
  for value = {A,B,C,D}
    validateattributes (value{1}, {'numeric'}, {'2d','real','finite','nonsparse'});
  endfor
  A = double (A); B = double (B); C = double (C); D = double (D);
  n = rows (A); p = rows(C);
  if (isempty(B) && isempty(D)), B = zeros(n,0); D = zeros(p,0); endif
  m = columns (B);
  if (columns(A) != n || rows(B) != n || columns(C) != n || !isequal(size(D),[p m]) || p < 1)
    error ('ob_c2d_state_space: dimensions must be A(n,n), B(n,m), C(p,n), D(p,m)');
  endif
  if (!ischar(method) || !isrow(method))
    error ('ob_c2d_state_space: method must be "zoh" or "tustin"');
  endif
  switch (lower (method))
    case 'zoh'
      M = [A, B; zeros(m, n + m)] * Ts;
      E = expm (M);
      Ad = E(1:n, 1:n);
      Bd = E(1:n, n + 1:end);
      Cd = C;
      Dd = D;
    case 'tustin'
      I_n = eye (n);
      P = I_n - (Ts / 2) * A;
      if (n > 0 && rcond (P) <= eps)
        error ('ob_c2d_state_space: (I - Ts/2*A) is singular for Tustin transform');
      endif
      Ad = P \ (I_n + (Ts / 2) * A);
      Bd = P \ (sqrt (Ts) * B);
      Cd = (sqrt (Ts) * C) / P;
      Dd = D + (Ts / 2) * (C / P) * B;
    otherwise
      error ('ob_c2d_state_space: method must be "zoh" or "tustin"');
  endswitch
  if (any(!isfinite([Ad(:);Bd(:);Cd(:);Dd(:)])))
    error ('ob_c2d_state_space: discretized matrices must remain finite');
  endif
endfunction
