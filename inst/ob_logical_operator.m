function model = ob_logical_operator (op = 'AND', inputs = 2)
% OB_LOGICAL_OPERATOR  Build a Simulink-style Logical Operator subsystem.
%   model = ob_logical_operator (op, inputs)
%
%   Use finite signals. NaN inputs can propagate in interpreted runs
%   or stop compiled runs.
%
%   MODEL = OB_LOGICAL_OPERATOR([OP[, INPUTS]]) combines INPUTS signals,
%   each nonzero element counting as true, and outputs 1 (true) or 0:
%     'AND'  (Simulink's default)  all inputs true
%     'OR'                         at least one input true
%     'NAND' / 'NOR'               negations of AND / OR
%     'XOR'                        an odd number of inputs true
%     'NXOR'                       an even number of inputs true
%     'NOT'                        the single input false (INPUTS = 1)
%   INPUTS defaults to 2 (Simulink's default), or 1 for 'NOT'.
%   With multiple inputs, scalar inputs expand against
%   vector or matrix inputs, as in Simulink; the output has the common
%   shape.  Non-scalar inputs must have the same size: a row mixed with a
%   column vector broadcasts into a matrix of all element pairs in the
%   engine, where Simulink's 1-D vectors pair element by element.  OP is
%   case-insensitive.  Sample time is inherited.
%
%   Outputs are double 0/1. With INPUTS = 1 the operator reduces all
%   elements to a scalar except NOT, which preserves the input shape.
%   Use vectors for Simulink compatibility. Matrix reduction is an extension.
%
%   Each input becomes b = |sign(u)| (exactly 0 or 1).  AND multiplies the
%   b's, OR takes sign(b1 + b2 + ...), XOR chains |acc - b|, and the
%   negated forms subtract from 1.  Every stage is a two-input Sum or a
%   C-mapped Function (sign, abs, times, minus), so the subsystem runs in
%   full Octave, strict C99 ob_codegen and ob_accelerate.  Like Simulink's
%   Logic block, which has no ZeroCross parameter, it registers no
%   zero-crossing guards.
%
%   Inputs (all optional):
%     op      'AND' (default), 'OR', 'NAND', 'NOR', 'XOR', 'NXOR' or 'NOT',
%             case-insensitive
%     inputs  number of input signals, a positive integer (default 2), or 1
%             for 'NOT' (its default)
%
%   Outputs:
%     model  virtual subsystem model (fields blocks, edges and execution)
%            for the value of a Subsystem block: Inports 1..INPUTS are
%            u1, u2, ..., Outport 1 is the 0/1 output y.
%
%   Example:
%     % Element-wise XOR of two constant vectors
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {[0 1 0 1], [0 0 1 1], ob_logical_operator('XOR'), []}, ...
%       'name', {'a', 'b', 'XOR', 'y'}, ...
%       'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.3, 0.7, 0.5, 0.5});
%     m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 4)     % [0 1 1 0] at each sample
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/logicaloperator.html

  operators = {'AND', 'OR', 'NAND', 'NOR', 'XOR', 'NXOR', 'NOT'};
  if (! ischar (op) || rows (op) != 1 || ! any (strcmpi (op, operators)))
    error ('ob_logical_operator: op must be AND, OR, NAND, NOR, XOR, NXOR or NOT');
  endif
  op = upper (op);
  if (nargin < 2 && strcmp (op, 'NOT')), inputs = 1; endif
  validateattributes (inputs, {'numeric'}, {'scalar', 'real', 'finite', 'integer', 'positive'}, ...
                      'ob_logical_operator', 'inputs');
  n = double (inputs);
  if (strcmp (op, 'NOT') && n != 1)
    error ('ob_logical_operator: NOT takes exactly 1 input');
  endif

  B = @ob_builder_block;
  model = B ();
  truth = zeros (1, n);
  for k = 1:n
    yk = 0.85 - 0.7 * (k - 1) / max (1, n - 1);
    [model, port] = B (model, 'Inport', k, sprintf ('u%d', k), 0.06, yk);
    [model, s] = B (model, 'Function', [], 'sign', 0.16, yk, port);
    [model, truth(k)] = B (model, 'Function', [], 'abs', 0.26, yk, s);
  endfor
  acc = truth(1);
  if (n == 1 && ! strcmp (op, 'NOT'))
    [model, column] = B (model, 'Function', [], 'vec', 0.34, 0.5, acc);
    switch (op)
      case {'AND', 'NAND'}, reduction = 'min';
      case {'OR', 'NOR'}, reduction = 'max';
      otherwise, reduction = 'sum';
    endswitch
    [model, acc] = B (model, 'Function', [], reduction, 0.45, 0.5, column);
    if (strcmp (reduction, 'sum'))
      % Count modulo two, exact for integer counts representable in double.
      [model, half] = B (model, 'Gain', 0.5, 'Half', 0.51, 0.3, acc);
      [model, pairs] = B (model, 'Function', [], 'floor', 0.57, 0.3, half);
      [model, even] = B (model, 'Gain', 2, 'Paired', 0.63, 0.3, pairs);
      [model, acc] = B (model, 'Function', [], 'minus', 0.69, 0.5, [acc even]);
    endif
  else
    switch (op)
      case {'AND', 'NAND'}
        for k = 2:n
          [model, acc] = B (model, 'Function', [], 'times', 0.30 + 0.4 * k / n, 0.50, [acc truth(k)]);
        endfor
      case {'OR', 'NOR'}
        for k = 2:n
          [model, acc] = B (model, 'Sum', [], sprintf ('Count%d', k), 0.30 + 0.35 * k / n, 0.50, [acc truth(k)]);
        endfor
        [model, acc] = B (model, 'Function', [], 'sign', 0.70, 0.50, acc);
      case {'XOR', 'NXOR'}
        for k = 2:n
          x = 0.30 + 0.4 * k / n;
          [model, step] = B (model, 'Function', [], 'minus', x, 0.50, [acc truth(k)]);
          [model, acc] = B (model, 'Function', [], 'abs', x + 0.04, 0.50, step);
        endfor
    endswitch
  endif
  if (any (strcmp (op, {'NAND', 'NOR', 'NXOR', 'NOT'})))
    [model, c1] = B (model, 'Constant', 1, '1', 0.74, 0.85);
    [model, neg] = B (model, 'Gain', -1, 'Negate', 0.76, 0.50, acc);
    [model, acc] = B (model, 'Sum', [], op, 0.84, 0.50, [c1 neg]);
  endif
  model = B (model, 'Outport', 1, 'y', 0.94, 0.50, acc);
endfunction
