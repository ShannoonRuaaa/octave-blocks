function model = ob_transfer_function (numerator, denominator, x0 = [])
  % OB_TRANSFER_FUNCTION  Build a proper continuous SISO transfer function.
  %   model = ob_transfer_function (numerator, denominator)
  %   model = ob_transfer_function (numerator, denominator, x0)
  %
  %   Returns an ordinary virtual subsystem implementing H(s)=NUM(s)/DEN(s)
  %   (NUM = numerator, DEN = denominator). Coefficient row or column
  %   vectors use descending powers of s. Leading zeros are removed before
  %   order checks; DEN must contain a nonzero coefficient, and the effective
  %   numerator order cannot exceed the denominator order. Coefficients must
  %   be finite full real numeric vectors; normalization converts to double.
  %   Constant gain and identically zero numerators are supported. No control
  %   package is required and common pole/zero factors are not cancelled.
  %
  %   For normalized DEN=[1 a1 ... an], the controllable companion realization
  %   has x=[z z' ... z^(n-1)]', z^(n)+a1*z^(n-1)+...+an*z=u.
  %   A has ones on the superdiagonal and last row [-an ... -a1]; B=e_n.
  %   Padding normalized NUM to [b0 b1 ... bn] gives D=b0 and
  %   C=[bn ... b1]-b0*[an ... a1]. X0 is this realization's n-by-1 initial
  %   state, defaulting to zero; it is not a list of output derivatives.
  %   A constant denominator has no states and accepts only empty X0.
  %
  %   The optional nonzero X0 is a builder extension: Simulink's Transfer Fcn
  %   block uses zero initial states and directs nonzero-state models toward
  %   a State-Space realization. This builder uses OB_STATE_SPACE and does
  %   not claim identical internal state order to MATLAB tf2ss or native
  %   block parity.
  %
  %   Inputs:
  %     numerator    NUM, real coefficient vector in descending powers of s
  %                  (required; nonempty, finite)
  %     denominator  DEN, real coefficient vector in descending powers of s
  %                  (required; at least one nonzero coefficient)
  %     x0           n-by-1 initial state of the realization above, n the
  %                  denominator order (default [], meaning zeros(n,1))
  %
  %   Outputs:
  %     model  virtual subsystem model (struct with fields blocks, edges and
  %            execution) for the value of a Subsystem block: Inport 1 is u,
  %            Outport 1 is y.
  %
  %   Example:
  %     % step response of H(s) = 1/(s^2 + 2s + 1)
  %     H = ob_transfer_function (1, [1 2 1]);
  %     m.blocks = struct ('type', {'Step', 'Subsystem', 'Scope'}, ...
  %                        'value', {[0 0 1], H, []}, ...
  %                        'name', {'u', 'H', 'y'}, ...
  %                        'x', {0.2, 0.5, 0.8}, 'y', {0.5, 0.5, 0.5});
  %     m.edges = [1 1 2 1; 2 1 3 1];
  %     result = ob_run (m, 0:0.1:10);
  %     y = ob_scope_data (result, 3);   % 1 - (1 + t).*exp(-t)
  %
  %   Public coefficient convention and properness reference:
  %   https://www.mathworks.com/help/simulink/slref/transferfcn.html
  if (nargin < 2 || nargin > 3)
    error ('ob_transfer_function: supply numerator, denominator, and optional column state x0');
  endif
  numerator = polynomial (numerator,'numerator');
  denominator = polynomial (denominator,'denominator');
  first = find(denominator!=0,1);
  if (isempty(first)), error ('ob_transfer_function: denominator must not be the zero polynomial'); endif
  denominator = denominator(first:end);
  first = find(numerator!=0,1);
  if (isempty(first)), numerator = 0; else numerator = numerator(first:end); endif
  n = numel(denominator)-1;
  if (numel(numerator)>n+1)
    error ('ob_transfer_function: numerator order must not exceed denominator order (proper systems only)');
  endif
  scale = denominator(1); denominator /= scale; numerator /= scale;
  if (any(!isfinite(denominator)) || any(!isfinite(numerator)))
    error ('ob_transfer_function: normalized coefficients must remain finite');
  endif
  numerator = [zeros(1,n+1-numel(numerator)) numerator];
  D = numerator(1);
  if (n == 0)
    model = ob_state_space (zeros(0),zeros(0,1),zeros(1,0),D,x0);
  else
    % Reverse both axes of Octave's companion form to retain the documented
    % derivative-state order and the meaning of nonzero initial states.
    A = rot90 (compan (denominator), 2);
    B = [zeros(n-1,1);1];
    C = fliplr(numerator(2:end)-D*denominator(2:end));
    if (any(!isfinite(C)))
      error ('ob_transfer_function: realization coefficients must remain finite');
    endif
    model = ob_state_space (A,B,C,D,x0);
  endif
endfunction

function coefficients = polynomial (coefficients, name)
  if (!isnumeric(coefficients) || !isreal(coefficients) || issparse(coefficients) ...
      || !isvector(coefficients) || isempty(coefficients) || any(!isfinite(coefficients(:))))
    error ('ob_transfer_function: %s must be a nonempty finite full real coefficient vector',name);
  endif
  coefficients = double(coefficients(:)');
endfunction
