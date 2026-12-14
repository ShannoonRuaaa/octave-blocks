function model = ob_minmax (func = 'min', inputs = 2)
% OB_MINMAX  Build a Simulink-style multi-input MinMax subsystem.
%   model = ob_minmax (func, inputs)
%
%   MODEL = OB_MINMAX([FUNC[, INPUTS]]) outputs the element-wise minimum
%   (FUNC = 'min', Simulink's default) or maximum (FUNC = 'max') of its
%   INPUTS input ports.  Scalar inputs expand against vector or matrix
%   inputs, as in Simulink; non-scalar inputs must have the same size.  Do
%   not mix a row with a column vector: the engine broadcasts them into a
%   matrix of all element pairs, where Simulink's 1-D vectors pair element
%   by element.  Sample time is inherited.
%
%   Any finite inputs compare exactly, including realmax against -realmax
%   and adjacent subnormals: each comparison drives its Switch with
%   0.5*a - 0.5*b + (atan(a) - atan(b)), which is finite and has the sign
%   of a - b (the plain difference would overflow to Inf, which a Switch
%   control rejects).
%
%   INPUTS = 1 reduces all elements of one signal to a scalar using vec
%   followed by min or max. The builder retains its two-port default.
%
%   Built as a cascade of native Gain/Sum/Switch comparisons for full
%   Octave, strict C99 ob_codegen and ob_accelerate parity; each Switch
%   registers a zero-crossing guard (Simulink's ZeroCross = on). INPUTS = 1
%   uses vec and min or max Functions and registers no guards.
%
%   Inputs (all optional):
%     func    'min' (default) or 'max', case-insensitive
%     inputs  number of input ports, a positive integer (default 2)
%
%   Outputs:
%     model  virtual subsystem model (fields blocks, edges and execution)
%            for the value of a Subsystem block: Inports 1..INPUTS are
%            u1, u2, ... (a single Inport u when INPUTS = 1), Outport 1
%            is y.
%
%   Example:
%     % max(sin(t), cos(t), 0)
%     m.blocks = struct ( ...
%       'type', {'Time', 'Function', 'Function', 'Constant', ...
%                'Subsystem', 'Scope'}, ...
%       'value', {[], [], [], 0, ob_minmax('max', 3), []}, ...
%       'name', {'t', 'sin', 'cos', 'zero', 'Max', 'y'}, ...
%       'x', {0.1, 0.3, 0.3, 0.3, 0.6, 0.9}, ...
%       'y', {0.5, 0.8, 0.5, 0.2, 0.5, 0.5});
%     m.edges = [1 1 2 1; 1 1 3 1; 2 1 5 1; 3 1 5 2; 4 1 5 3; 5 1 6 1];
%     result = ob_run (m, 0:0.05:10);
%     y = ob_scope_data (result, 6);
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/minmax.html

  if (! ischar (func) || rows (func) != 1 || ! any (strcmpi (func, {'min', 'max'})))
    error ('ob_minmax: func must be ''min'' or ''max''');
  endif
  validateattributes (inputs, {'numeric'}, {'scalar', 'real', 'finite', 'integer', 'positive'}, 'ob_minmax', 'inputs');
  if (inputs == 1)
    model = ob_builder_block ();
    model = ob_builder_block (model, 'Inport', 1, 'u', 0.1, 0.5);
    model = ob_builder_block (model, 'Function', [], 'vec', 0.35, 0.5, 1);
    model = ob_builder_block (model, 'Function', [], lower (func), 0.6, 0.5, 2);
    model = ob_builder_block (model, 'Outport', 1, 'y', 0.9, 0.5, 3);
    return;
  endif
  is_max = strcmpi (func, 'max');
  n = double (inputs);

  model = ob_builder_block ();
  ports = zeros (1, n);
  for k = 1:n
    [model, ports(k)] = ob_builder_block (model, 'Inport', k, sprintf ('u%d', k), 0.06, 0.85 - 0.7 * (k - 1) / (n - 1));
  endfor
  [model, data] = ob_builder_broadcast (model, ports, 0.18, 0.40);
  acc = data(1);
  for k = 2:n
    x = 0.40 + 0.45 * (k - 1) / n;
    if (is_max)    % acc >= u_k ? acc : u_k
      [model, acc] = ob_builder_select (model, acc, data(k), acc, data(k), sprintf ('max%d', k), x, 0.50);
    else           % acc >= u_k ? u_k : acc
      [model, acc] = ob_builder_select (model, acc, data(k), data(k), acc, sprintf ('min%d', k), x, 0.50);
    endif
  endfor
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.94, 0.50, acc);
endfunction
