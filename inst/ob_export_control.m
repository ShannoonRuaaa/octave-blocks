function [sys, info] = ob_export_control (model, format = 'ss', method = 'exact', varargin)
  % OB_EXPORT_CONTROL  Export an Octave Blocks diagram to GNU Octave Control.
  %   [sys, info] = ob_export_control (model, format, method, ...)
  %
  % Inputs
  %   model   An imported diagram, state-space builder result, or editor
  %           figure. A figure exports its current unsaved root diagram.
  %   format  'ss' (default) or 'tf'.
  %   method  'exact' checks the builder graph and reads current block
  %           values. 'linearize' accepts other continuous diagrams and
  %           passes additional arguments to ob_linearize.
  %
  % Outputs
  %   sys   Control package object. Use pkg load control to create other
  %         objects. This function loads the optional package on demand.
  %   info  Method, sample period Ts and initial state x0. For linearized
  %         models also includes the operating point and state ordering.
  %
  % Example
  %   [g, info] = ob_export_control (ob_state_space (-2, 1, 1, 0), 'tf');
  %   h = c2d (g, 0.05, 'zoh');
  if (nargin < 1 || ! ischar (format) || ! isrow (format) ...
      || ! any (strcmpi (format, {'ss','tf'})) || ! ischar (method) || ! isrow (method))
    error ('ob_control:Usage', 'Expected a model, format ss or tf, and method exact or linearize');
  endif
  if (isnumeric (model) && isscalar (model) && isgraphics (model, 'figure'))
    editor = guidata (model);
    if (! isstruct (editor) || ! all (isfield (editor, {'model', 'axes', 'path'})))
      error ('ob_control:Editor', 'Provide a live Octave Blocks editor figure');
    endif
    model = editor.model;
  endif
  switch (lower (method))
    case 'exact'
      if (! isempty (varargin))
        error ('ob_control:Usage', 'Operating point arguments require the linearize method');
      endif
      [A, B, C, D, Ts, x0] = exact_system (model);
      info = struct ('method', 'exact', 'Ts', Ts, 'x0', x0);
    case 'linearize'
      info = ob_linearize (model, varargin{:});
      info.method = 'linearize';
      info.Ts = 0;
      A = info.A; B = info.B; C = info.C; D = info.D;
    otherwise
      error ('ob_control:Usage', 'Choose exact or linearize');
  endswitch
  if (isempty (D)), error ('ob_control:Ports', 'Provide root Inports and Outports'); endif
  ob_require_control ();
  sys = ss (A, B, C, D, info.Ts);
  if (strcmp (info.method, 'exact') && isfield (model, 'control_labels'))
    labels = model.control_labels;
    sys = set (sys, 'name', labels.name, 'inname', labels.inname, 'outname', labels.outname);
    if (isfield (labels, 'stname')), sys = set (sys, 'stname', labels.stname); endif
  endif
  if (strcmpi (format, 'tf')), sys = tf (sys); endif
endfunction

function [A, B, C, D, Ts, x0] = exact_system (model)
  [edges, rates] = ob_validate_model (model);
  blocks = model.blocks;
  types = {blocks.type};
  if (! strcmp (ob_execution_mode (model), 'virtual')), unsupported (); endif
  timed = find (strcmp (types, 'Unit Delay') | strcmp (types, 'Rate Transition'));
  Ts = 0;
  if (! isempty (timed))
    Ts = rates(timed(1),1);
    if (Ts <= 0 || any (rates(timed,1) != Ts) || any (rates(timed,2) != 0))
      error ('ob_control:SampleTime', 'Exact export needs one explicit period and zero offsets');
    endif
  endif
  % Both builders have three port-to-port layouts. Identify candidate
  % matrices by position, then verify the entire topology before export.
  % Names and canvas positions have no bearing on the realization.
  switch (numel (blocks))
    case {3, 4}
      D = blocks(2).value;
      A = zeros (0); B = zeros (0, columns (D)); C = zeros (rows (D), 0);
      x0 = zeros (0, 1);
    case {7, 9, 10}
      A = blocks(4).value; B = blocks(2).value;
      C = blocks(6).value; x0 = blocks(3).value;
      if (numel (blocks) == 7)
        D = zeros (rows (C), columns (B));
      else
        D = blocks(7).value;
      endif
    otherwise
      unsupported ();
  endswitch
  % A feedthrough gain edited to zero retains its branch in the editor.
  probe = D;
  if (numel (blocks) >= 9 && ! isempty (probe) && ! any (probe(:))), probe(1) = 1; endif
  if (Ts == 0)
    ref = ob_state_space (A, B, C, probe, x0);
  else
    ref = ob_discrete_state_space (A, B, C, probe, Ts, x0);
  endif
  if (! isequal (types, {ref.blocks.type}) || ! isequal (sortrows (edges), sortrows (ref.edges)) ...
      || ! isequal (rates, ob_sample_times (ref)))
    unsupported ();
  endif
  ports = find (strcmp (types, 'Inport') | strcmp (types, 'Outport'));
  for k = ports(:)'
    if (! isequal (blocks(k).value, 1)), unsupported (); endif
  endfor
endfunction

function unsupported ()
  error ('ob_control:Topology', ['Exact export requires a state-space builder layout. ' ...
         'For other continuous diagrams explicitly select linearize.']);
endfunction
