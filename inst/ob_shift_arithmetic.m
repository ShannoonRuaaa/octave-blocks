function model = ob_shift_arithmetic (bit_shift = 0, direction = 'left', bin_pt_shift = 0)
% OB_SHIFT_ARITHMETIC  Build a Simulink-style Shift Arithmetic subsystem.
%   model = ob_shift_arithmetic ()
%   model = ob_shift_arithmetic (bit_shift)
%   model = ob_shift_arithmetic (bit_shift, direction)
%   model = ob_shift_arithmetic (bit_shift, direction, bin_pt_shift)
%
%   Applies an arithmetic power-of-two shift to real double signals:
%     left:  y = u * 2^(bit_shift - bin_pt_shift)
%     right: y = u * 2^(-bit_shift - bin_pt_shift)
%   Built from a native Gain block for full solver, C99 ob_codegen, and
%   ob_accelerate parity.
%
%   Inputs (optional):
%     bit_shift     finite real integer number of bits to shift (default 0)
%     direction     'left' (default) or 'right'
%     bin_pt_shift  finite real integer binary-point shift (default 0)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is shifted y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {3, ob_shift_arithmetic(2, 'left'), []}, ...
%       'name', {'u', 'Shift Arithmetic', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 3);  % 12
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/shiftarithmetic.html

  if (nargin > 3)
    error ('ob_shift_arithmetic:Usage', ...
           'ob_shift_arithmetic: supply at most three arguments (bit_shift, direction, bin_pt_shift)');
  endif
  if (! isnumeric (bit_shift) || ! isreal (bit_shift) || issparse (bit_shift) ...
      || ! isscalar (bit_shift) || ! isfinite (bit_shift) || fix (bit_shift) != bit_shift)
    error ('ob_shift_arithmetic:InvalidShift', ...
           'ob_shift_arithmetic: bit_shift must be a finite integer scalar');
  endif
  if (! ischar (direction) || ! any (strcmpi (direction, {'left', 'right'})))
    error ('ob_shift_arithmetic:InvalidDirection', ...
           'ob_shift_arithmetic: direction must be ''left'' or ''right''');
  endif
  if (! isnumeric (bin_pt_shift) || ! isreal (bin_pt_shift) || issparse (bin_pt_shift) ...
      || ! isscalar (bin_pt_shift) || ! isfinite (bin_pt_shift) || fix (bin_pt_shift) != bin_pt_shift)
    error ('ob_shift_arithmetic:InvalidShift', ...
           'ob_shift_arithmetic: bin_pt_shift must be a finite integer scalar');
  endif

  sgn = ifelse (strcmpi (direction, 'left'), 1, -1);
  scale = 2 ^ (sgn * double (bit_shift) - double (bin_pt_shift));
  if (! isfinite (scale))
    error ('ob_shift_arithmetic:InvalidShift', ...
           'ob_shift_arithmetic: resulting power-of-two scale factor overflows double');
  endif

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.15, 0.50);
  [model, g] = ob_builder_block (model, 'Gain', scale, 'Shift', 0.50, 0.50, u);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.85, 0.50, g);
endfunction
