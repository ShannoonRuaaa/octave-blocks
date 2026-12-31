function model = ob_combinatorial_logic (truth_table = [0; 0; 0; 1; 0; 1; 1; 0])
% OB_COMBINATORIAL_LOGIC  Build a Simulink-style Combinatorial Logic subsystem.
%   model = ob_combinatorial_logic ()
%   model = ob_combinatorial_logic (truth_table)
%
%   Treats an N-element column vector input u as N binary bits (nonzero -> 1,
%   zero -> 0), forms the MSB-first 0-based index idx = sum(b .* 2.^(N-1:-1:0)),
%   and outputs row (idx + 1) of TRUTH_TABLE (as a scalar if TRUTH_TABLE has
%   1 column, or as a column vector of length M if it has M columns).
%   Built from native Gain, ob_compare_to_zero, ob_lookup_table_1d, and
%   ob_mux for full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     truth_table  2^N-by-M finite real matrix (default 3-input parity/XOR)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is N-by-1 u, Outport 1 is y).
%
%   Example:
%     % Two-input AND
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {[1; 1], ob_combinatorial_logic([0; 0; 0; 1]), []}, ...
%       'name', {'u', 'Combinatorial Logic', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 3);  % 1
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/combinatoriallogic.html

  if (nargin > 1)
    error ('ob_combinatorial_logic:Usage', ...
           'ob_combinatorial_logic: supply at most one argument (truth_table)');
  endif
  if (! isnumeric (truth_table) || ! isreal (truth_table) || issparse (truth_table) ...
      || ndims (truth_table) != 2 || isempty (truth_table) || ! all (isfinite (truth_table(:))))
    error ('ob_combinatorial_logic:InvalidTruthTable', ...
           'ob_combinatorial_logic: truth_table must be a nonempty finite real 2-D matrix');
  endif
  T = double (truth_table);
  nrows = rows (T);
  ncols = columns (T);
  nbits = round (log2 (nrows));
  if (nrows < 2 || 2^nbits != nrows)
    error ('ob_combinatorial_logic:InvalidTruthTable', ...
           'ob_combinatorial_logic: truth_table must have 2^N rows (N >= 1)');
  endif

  weights = 2.^(nbits - 1 : -1 : 0);
  bp = 0 : (nrows - 1);

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.08, 0.50);
  [model, bits] = ob_builder_block (model, 'Subsystem', ob_compare_to_zero ('~='), 'Bits', 0.24, 0.50, u);
  [model, idx] = ob_builder_block (model, 'Gain', weights, 'Index', 0.42, 0.50, bits);
  if (ncols == 1)
    [model, lut] = ob_builder_block (model, 'Subsystem', ob_lookup_table_1d (bp, T(:, 1)'), 'Table', 0.68, 0.50, idx);
    out_id = lut;
  else
    luts = zeros (1, ncols);
    for c = 1:ncols
      yp = 0.85 - 0.70 * (c - 1) / max (1, ncols - 1);
      [model, luts(c)] = ob_builder_block (model, 'Subsystem', ob_lookup_table_1d (bp, T(:, c)'), sprintf ('Col%d', c), 0.62, yp, idx);
    endfor
    [model, out_id] = ob_builder_block (model, 'Subsystem', ob_mux (ones (1, ncols)), 'Pack', 0.80, 0.50, luts);
  endif
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.93, 0.50, out_id);
endfunction
