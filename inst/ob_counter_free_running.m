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
%     model = ob_counter_free_running (8, 0.1);
%     octave_blocks (model);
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
