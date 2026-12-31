function model = ob_interpolation_prelookup (table_data = [0 1 4 9])
% OB_INTERPOLATION_PRELOOKUP  Build a Simulink-style Interpolation Using Prelookup subsystem.
%   model = ob_interpolation_prelookup ()
%   model = ob_interpolation_prelookup (table_data)
%
%   Evaluates 1-D piecewise-linear interpolation on TABLE_DATA from a
%   0-based interval index k (Inport 1) and fraction f (Inport 2), typically
%   driven by ob_prelookup.  Built from native Sum and ob_lookup_table_1d
%   for full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     table_data  finite real vector of length >= 2 (default [0 1 4 9])
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is k, Inport 2 is f, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {2, 0.5, ob_interpolation_prelookup([0 1 4 9]), []}, ...
%       'name', {'k', 'f', 'Interpolation', 'y'}, ...
%       'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.3, 0.7, 0.5, 0.5});
%     m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 4);  % 6.5
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/interpolationusingprelookup.html

  if (nargin > 1)
    error ('ob_interpolation_prelookup:Usage', ...
           'ob_interpolation_prelookup: supply at most one argument (table_data)');
  endif
  if (! isnumeric (table_data) || ! isreal (table_data) || issparse (table_data) ...
      || ! isvector (table_data) || numel (table_data) < 2 || ! all (isfinite (table_data)))
    error ('ob_interpolation_prelookup:InvalidTableData', ...
           'ob_interpolation_prelookup: table_data must be a finite real vector of length >= 2');
  endif
  T = double (table_data(:)');
  m = numel (T);

  model = ob_builder_block ();
  [model, k] = ob_builder_block (model, 'Inport', 1, 'k', 0.10, 0.68);
  [model, f] = ob_builder_block (model, 'Inport', 2, 'f', 0.10, 0.32);
  [model, pos] = ob_builder_block (model, 'Sum', [], 'k+f', 0.36, 0.50, [k f]);
  [model, y] = ob_builder_block (model, 'Subsystem', ob_lookup_table_1d (0:(m - 1), T), 'Interp', 0.66, 0.50, pos);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, y);
endfunction
