function model = ob_manual_switch (sw = 1)
% OB_MANUAL_SWITCH  Build a Simulink-style Manual Switch subsystem.
%   model = ob_manual_switch ()
%   model = ob_manual_switch (sw)
%
%   Selects Inport 1 (u1) when SW ~= 0 (Simulink's default sw = 1) or
%   Inport 2 (u2) when SW == 0.  Built from native Constant and Switch
%   blocks for full solver, C99 ob_codegen, and ob_accelerate parity.
%
%   Inputs (optional):
%     sw  finite real scalar or logical selector (default 1: select Inport 1)
%
%   Outputs:
%     model  virtual subsystem model (Inports 1 and 2 are u1 and u2, Outport 1 is y).
%
%   Example:
%     m.blocks = struct ( ...
%       'type', {'Constant', 'Constant', 'Subsystem', 'Scope'}, ...
%       'value', {1, 2, ob_manual_switch(0), []}, ...
%       'name', {'u1', 'u2', 'Manual Switch', 'y'}, ...
%       'x', {0.1, 0.1, 0.5, 0.9}, 'y', {0.3, 0.7, 0.5, 0.5});
%     m.edges = [1 1 3 1; 2 1 3 2; 3 1 4 1];
%     result = ob_run (m, 0:1);
%     y = ob_scope_data (result, 4);  % 2
%
%   Reference:
%     https://www.mathworks.com/help/simulink/slref/manualswitch.html

  if (nargin > 1)
    error ('ob_manual_switch:Usage', 'ob_manual_switch: supply at most one argument (sw)');
  endif
  if (! isscalar (sw) || (! isnumeric (sw) && ! islogical (sw)) ...
      || (isnumeric (sw) && (! isreal (sw) || issparse (sw) || ! isfinite (sw))))
    error ('ob_manual_switch:InvalidSwitch', 'ob_manual_switch: sw must be a finite real or logical scalar');
  endif

  sel = double (sw != 0);
  model = ob_builder_block ();
  [model, u1] = ob_builder_block (model, 'Inport', 1, 'u1', 0.12, 0.75);
  [model, u2] = ob_builder_block (model, 'Inport', 2, 'u2', 0.12, 0.25);
  [model, c]  = ob_builder_block (model, 'Constant', sel, 'Sel', 0.30, 0.50);
  [model, s]  = ob_builder_block (model, 'Switch', 0.5, 'Switch', 0.62, 0.50, [u1 c u2]);
  model = ob_builder_block (model, 'Outport', 1, 'y', 0.90, 0.50, s);
endfunction
