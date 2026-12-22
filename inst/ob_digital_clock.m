function model = ob_digital_clock (sample_time = 1, offset = 0)
% OB_DIGITAL_CLOCK  Build a Simulink-style Digital Clock source.
%   model = ob_digital_clock ()
%   model = ob_digital_clock (sample_time)
%   model = ob_digital_clock (sample_time, offset)
%
%   Outputs simulation time sampled at each scheduled hit t = offset + k*Ts
%   (k = 0, 1, 2, ...) and holds that value between hits, including across
%   nonuniform solver or output grids.
%
%   Built from native Time and Rate Transition blocks reusing the sample
%   scheduler, giving full rk4, ode45, ode15s, strict C99 ob_codegen, and
%   ob_accelerate support.
%
%   Inputs (all optional):
%     sample_time  positive finite real sample period Ts (default 1)
%     offset       nonnegative finite real offset, 0 <= offset < Ts (default 0)
%
%   Outputs:
%     model  virtual subsystem model (struct with fields blocks, edges,
%            execution and sample_times) for the value of a Subsystem block:
%            no Inports, Outport 1 is the sampled time y.
%
%   Example:
%     % Sample simulation time every 0.5 s
%     dc = ob_digital_clock (0.5);
%     m.blocks = struct ('type', {'Subsystem', 'Scope'}, ...
%                        'value', {dc, []}, 'name', {'DigClk', 't_d'}, ...
%                        'x', {0.2, 0.8}, 'y', {0.5, 0.5});
%     m.edges = [1 1 2 1];
%     result = ob_run (m, [0 0.1 0.49 0.5 0.75 1.0]);
%     y = ob_scope_data (result, 2)   % [0; 0; 0; 0.5; 0.5; 1.0]
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/digitalclock.html

  if (nargin > 2)
    error ('ob_digital_clock:Usage', 'ob_digital_clock: supply sample_time[, offset]');
  endif
  if (! isnumeric (sample_time) || ! isreal (sample_time) || ! isscalar (sample_time) ...
      || ! isfinite (sample_time) || sample_time <= 0)
    error ('ob_digital_clock:InvalidSampleTime', ...
           'ob_digital_clock: sample_time must be a positive finite real scalar');
  endif
  if (! isnumeric (offset) || ! isreal (offset) || ! isscalar (offset) ...
      || ! isfinite (offset) || offset < 0 || offset >= sample_time)
    error ('ob_digital_clock:InvalidSampleTime', ...
           'ob_digital_clock: offset must be a finite real scalar with 0 <= offset < sample_time');
  endif
  Ts = double (sample_time);
  off = double (offset);

  blocks = struct ('type', {'Time', 'Rate Transition', 'Outport'}, ...
                   'value', {[], 0, 1}, ...
                   'name', {'t', 'Hold', 'y'}, ...
                   'x', {0.15, 0.50, 0.85}, ...
                   'y', {0.50, 0.50, 0.50});
  edges = [1 1 2 1; 2 1 3 1];
  sample_times = [0 0; Ts off; 0 0];
  model = struct ('blocks', blocks, 'edges', edges, ...
                  'sample_times', sample_times, ...
                  'execution', struct ('mode', 'virtual'));
endfunction
