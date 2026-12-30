function model = ob_counter_free_running (num_bits = 16, sample_time = 1)
% OB_COUNTER_FREE_RUNNING  Build a Simulink-style Counter Free-Running source.
%   model = ob_counter_free_running ()
%   model = ob_counter_free_running (num_bits)
%   model = ob_counter_free_running (num_bits, sample_time)
%
%   Counts up by 1 at each discrete sample time from 0 to 2^NUM_BITS - 1
%   and wraps back to 0 on the next sample.  Built from native Unit Delay,
%   Constant, Sum, and Switch blocks for full C99 and ob_accelerate parity.
%
%   Inputs (optional):
%     num_bits     integer word length in [1, 52] (default 16)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (no Inports, Outport 1 is counter y).
%
%   Example:
%     % Two bits: count from 0 to 3
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Scope'}, ...
%       'value', {ob_counter_free_running(2, 1), []}, ...
%       'name', {'Counter Free-Running', 'y'}, ...
%       'x', {0.5, 0.9}, 'y', {0.5, 0.5});
%     m.edges = [1 1 2 1];
%     result = ob_run (m, 0:5);
%     y = ob_scope_data (result, 2);  % 0, 1, 2, 3, 0, 1
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/counterfreerunning.html

  if (nargin > 2)
    error ('ob_counter_free_running:Usage', ...
           'ob_counter_free_running: supply at most two arguments (num_bits, sample_time)');
  endif
  if (! isnumeric (num_bits) || ! isreal (num_bits) || issparse (num_bits) ...
      || ! isscalar (num_bits) || ! isfinite (num_bits) || fix (num_bits) != num_bits ...
      || num_bits < 1 || num_bits > 52)
    error ('ob_counter_free_running:InvalidNumBits', ...
           'ob_counter_free_running: num_bits must be an integer between 1 and 52');
  endif
  model = ob_counter_limited (2^double (num_bits) - 1, sample_time);
endfunction
