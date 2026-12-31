function model = ob_interval_test (lower = 0, upper = 0.5, lower_closed = true, upper_closed = true)
% OB_INTERVAL_TEST  Build a Simulink-style Interval Test subsystem.
%   model = ob_interval_test ()
%   model = ob_interval_test (lower, upper)
%   model = ob_interval_test (lower, upper, lower_closed, upper_closed)
%
%   Outputs 1 when input u lies inside [lower, upper] (or open bounds when
%   lower_closed / upper_closed are false) and 0 otherwise.  Built from
%   ob_compare_to_constant and native Product for full C99 and ob_accelerate parity.
%
%   Inputs (optional):
%     lower         finite real scalar lower limit (default 0)
%     upper         finite real scalar upper limit (default 0.5)
%     lower_closed  logical, include lower bound (default true)
%     upper_closed  logical, include upper bound (default true)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Outport 1 is 0/1 result).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Time', 'Subsystem', 'Scope'}, ...
%       'value', {[], ob_interval_test(1, 3), []}, ...
%       'name', {'t', 'Interval Test', 'y'}, ...
%       'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     result = ob_run (m, 0:4);
%     y = ob_scope_data (result, 3);  % 0, 1, 1, 1, 0
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/intervaltest.html

  if (nargin > 4)
    error ('ob_interval_test:Usage', ...
           'ob_interval_test: supply at most four arguments (lower, upper, lower_closed, upper_closed)');
  endif
  if (! isnumeric (lower) || ! isreal (lower) || issparse (lower) || ! isscalar (lower) || ! isfinite (lower) ...
      || ! isnumeric (upper) || ! isreal (upper) || issparse (upper) || ! isscalar (upper) || ! isfinite (upper) ...
      || lower > upper)
    error ('ob_interval_test:InvalidBounds', ...
           'ob_interval_test: lower and upper must be finite real scalars with lower <= upper');
  endif
  if (! isscalar (lower_closed) || ! (islogical (lower_closed) || isnumeric (lower_closed)) ...
      || ! isscalar (upper_closed) || ! (islogical (upper_closed) || isnumeric (upper_closed)))
    error ('ob_interval_test:InvalidClosure', ...
           'ob_interval_test: lower_closed and upper_closed must be logical scalars');
  endif

  lo_op = ifelse (logical (lower_closed), '>=', '>');
  hi_op = ifelse (logical (upper_closed), '<=', '<');

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.10, 0.50);
  [model, lo] = ob_builder_block (model, 'Subsystem', ob_compare_to_constant (lo_op, double (lower)), 'Lower', 0.42, 0.70, u);
  [model, hi] = ob_builder_block (model, 'Subsystem', ob_compare_to_constant (hi_op, double (upper)), 'Upper', 0.42, 0.30, u);
  [model, both] = ob_builder_block (model, 'Function', [], 'times', 0.70, 0.50, [lo hi]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, both);
endfunction
