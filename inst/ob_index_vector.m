function model = ob_index_vector (num_inputs = 2)
% OB_INDEX_VECTOR  Build a Simulink-style Index Vector subsystem.
%   model = ob_index_vector ()
%   model = ob_index_vector (num_inputs)
%
%   Routes one of NUM_INPUTS data inputs (Inports 2..NUM_INPUTS+1) to
%   Outport 1 according to the 1-based control index on Inport 1.  Delegates
%   to ob_multiport_switch for full solver, C99, and ob_accelerate parity.
%
%   Inputs (optional):
%     num_inputs  positive integer number of data inputs (default 2)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is index, Inports 2..N+1 are data,
%            Outport 1 is selected signal).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
%                 ...
%       'value', {2, 10, 20, ob_index_vector(2), []}, ...
%       'name', {'index', 'u1', 'u2', 'Index Vector', 'y'}, ...
%       'x', {0.1, 0.1, 0.1, 0.5, 0.9}, 'y', {0.2, 0.5, 0.8, 0.5, 0.5});
%     m.edges = [1 1 4 1; 2 1 4 2; 3 1 4 3; 4 1 5 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 5);  % 20
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/indexvector.html

  if (nargin > 1)
    error ('ob_index_vector:Usage', 'ob_index_vector: supply at most one argument (num_inputs)');
  endif
  if (! isnumeric (num_inputs) || ! isreal (num_inputs) || issparse (num_inputs) ...
      || ! isscalar (num_inputs) || ! isfinite (num_inputs) ...
      || num_inputs < 1 || fix (num_inputs) != num_inputs)
    error ('ob_index_vector:InvalidNumInputs', 'ob_index_vector: num_inputs must be a positive integer');
  endif
  model = ob_multiport_switch (double (num_inputs), 'one-based');
endfunction
