function model = ob_interval_test_dynamic (lower_closed = true, upper_closed = true)
% OB_INTERVAL_TEST_DYNAMIC  Build a Simulink-style Interval Test Dynamic subsystem.
%   model = ob_interval_test_dynamic ()
%   model = ob_interval_test_dynamic (lower_closed, upper_closed)
%
%   Outputs 1 when input u (Inport 2) lies between dynamic bounds lo
%   (Inport 3) and up (Inport 1) — matching Simulink's port order (up, u, lo)
%   — and 0 otherwise.  Built from ob_relational_operator and native Product
%   for full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     lower_closed  logical, include lower bound (default true)
%     upper_closed  logical, include upper bound (default true)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is up, Inport 2 is u,
%            Inport 3 is lo, Outport 1 is 0/1 result).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Time', 'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {3, [], 1, ob_interval_test_dynamic(), []}, ...
%       'name', {'up', 't', 'lo', 'Interval Test Dynamic', 'y'}, ...
%       'x', {0.1, 0.1, 0.1, 0.5, 0.9}, 'y', {0.2, 0.5, 0.8, 0.5, 0.5});
%     m.edges = [1 1 4 1; 2 1 4 2; 3 1 4 3; 4 1 5 1];
%     result = ob_run (m, 0:4);
%     y = ob_scope_data (result, 5);  % 0, 1, 1, 1, 0
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/intervaltestdynamic.html

  if (nargin > 2)
    error ('ob_interval_test_dynamic:Usage', ...
           'ob_interval_test_dynamic: supply at most two arguments (lower_closed, upper_closed)');
  endif
  if (! isscalar (lower_closed) || ! (islogical (lower_closed) || isnumeric (lower_closed)) ...
      || ! isscalar (upper_closed) || ! (islogical (upper_closed) || isnumeric (upper_closed)))
    error ('ob_interval_test_dynamic:InvalidClosure', ...
           'ob_interval_test_dynamic: lower_closed and upper_closed must be logical scalars');
  endif

  lo_op = ifelse (logical (lower_closed), '>=', '>');
  hi_op = ifelse (logical (upper_closed), '<=', '<');

  model = ob_builder_block ();
  [model, up] = ob_builder_block (model, 'Inport', 1, 'up', 0.10, 0.80);
  [model, u]  = ob_builder_block (model, 'Inport', 2, 'u',  0.10, 0.50);
  [model, lo] = ob_builder_block (model, 'Inport', 3, 'lo', 0.10, 0.20);
  [model, hi_ok] = ob_builder_block (model, 'Subsystem', ob_relational_operator (hi_op), 'CheckUp', 0.44, 0.70, [u up]);
  [model, lo_ok] = ob_builder_block (model, 'Subsystem', ob_relational_operator (lo_op), 'CheckLo', 0.44, 0.30, [u lo]);
  [model, both]  = ob_builder_block (model, 'Function', [], 'times', 0.72, 0.50, [hi_ok lo_ok]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, both);
endfunction
