function model = ob_minmax_running_resettable (func = 'min', x0 = 0, sample_time = 1)
% OB_MINMAX_RUNNING_RESETTABLE  Build a Simulink-style MinMax Running Resettable subsystem.
%   model = ob_minmax_running_resettable ()
%   model = ob_minmax_running_resettable (func)
%   model = ob_minmax_running_resettable (func, x0)
%   model = ob_minmax_running_resettable (func, x0, sample_time)
%
%   Tracks the running minimum or maximum of Inport 1 (u) across discrete
%   samples.  When Inport 2 (R) is nonzero, the running state resets to X0
%   before comparing against u.  Built from native Unit Delay, Switch, and
%   C-mapped min/max Function blocks for full C99 and ob_accelerate parity.
%
%   Inputs (optional):
%     func         'min' (default) or 'max'
%     x0           finite real scalar initial/reset value (default 0)
%     sample_time  positive discrete period Ts or [Ts offset] (default 1)
%
%   Outputs:
%     model  virtual subsystem model (Inport 1 is u, Inport 2 is reset R,
%            Outport 1 is running min/max y).
%
%   Example:
%     % Largest sample so far; the reset input stays at 0
%     m.blocks = struct ( ...
%       'type', {'Subsystem', 'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {ob_repeating_sequence_stair([1 4 2 3]), 0, ...
%                 ob_minmax_running_resettable('max', 0, 1), []}, ...
%       'name', {'u', 'R', 'MinMax Running Resettable', 'y'}, ...
%       'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.3, 0.7, 0.5, 0.5});
%     m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
%     result = ob_run (m, 0:3);
%     y = ob_scope_data (result, 4);  % 1, 4, 4, 4
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/minmaxrunningresettable.html

  if (nargin > 3)
    error ('ob_minmax_running_resettable:Usage', ...
           'ob_minmax_running_resettable: supply at most three arguments (func, x0, sample_time)');
  endif
  if (! ischar (func) || ! any (strcmpi (func, {'min', 'max'})))
    error ('ob_minmax_running_resettable:InvalidFunction', ...
           'ob_minmax_running_resettable: func must be ''min'' or ''max''');
  endif
  func = lower (func);
  if (! isnumeric (x0) || ! isreal (x0) || issparse (x0) || ! isscalar (x0) || ! isfinite (x0))
    error ('ob_minmax_running_resettable:InvalidInitialCondition', ...
           'ob_minmax_running_resettable: x0 must be a finite real scalar');
  endif
  ts = ob_validate_sample_time_ (sample_time, 'ob_minmax_running_resettable');

  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'u', 0.08, 0.72);
  [model, r] = ob_builder_block (model, 'Inport', 2, 'R', 0.08, 0.28);
  [model, r_abs] = ob_builder_block (model, 'Function', [], 'abs', 0.24, 0.28, r);
  [model, c_x0] = ob_builder_block (model, 'Constant', double (x0), 'x0', 0.24, 0.50);
  [model, ud] = ob_builder_block (model, 'Unit Delay', double (x0), 'Prev', 0.56, 0.14);
  [model, sw] = ob_builder_block (model, 'Switch', 0.5, 'ResetSw', 0.44, 0.42, [c_x0 r_abs ud]);
  [model, mm] = ob_builder_block (model, 'Function', [], func, 0.68, 0.60, [u sw]);
  model.edges = [model.edges; mm 1 ud 1];
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.60, mm);
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(ud, :) = ts;
endfunction

function ts = ob_validate_sample_time_ (sample_time, caller)
  if (! isnumeric (sample_time) || ! isreal (sample_time) || issparse (sample_time) ...
      || ! any (numel (sample_time) == [1 2]) || ! all (isfinite (sample_time)))
    error ([caller ':InvalidSampleTime'], '%s: sample_time must be a positive period Ts or [Ts offset]', caller);
  endif
  v = double (sample_time(:)');
  if (numel (v) == 1), v = [v 0]; endif
  if (v(1) <= 0 || v(2) < 0 || v(2) >= v(1))
    error ([caller ':InvalidSampleTime'], '%s: require Ts > 0 and 0 <= offset < Ts', caller);
  endif
  ts = v;
endfunction
