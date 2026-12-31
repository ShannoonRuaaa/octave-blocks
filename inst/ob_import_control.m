function model = ob_import_control (sys, x0 = [])
  % OB_IMPORT_CONTROL  Convert a GNU Octave Control system to an editable diagram.
  %   model = ob_import_control (sys, x0)
  %
  % Inputs
  %   sys   Real proper ss or tf object with inputs and outputs. Discrete
  %         models need a known positive sample period in seconds.
  %   x0    Optional initial state column in the ssdata realization.
  %
  % Outputs
  %   model Virtual state-space diagram with column-vector ports. Supply
  %         model.inputs at the root or connect it as a subsystem. Running
  %         the resulting diagram does not require the control package.
  %
  % Example
  %   pkg load control
  %   m = ob_import_control (tf (1, [1 2]));
  %   m.inputs = {ob_input_signal(0, 1)};
  %   r = ob_run (m, 0:0.01:2);
  if (nargin < 1 || ! (isa (sys, 'ss') || isa (sys, 'tf')))
    error ('ob_control:InvalidSystem', 'Expected a GNU Octave control ss or tf object');
  endif
  ob_require_control ();
  if (isa (sys, 'ss') && ! isempty (get (sys, 'e')))
    error ('ob_control:Descriptor', 'Convert descriptor systems to an explicit realization first');
  endif
  try
    [A, B, C, D, Ts] = ssdata (sys);
  catch err
    error ('ob_control:Realization', 'Expected a proper, realizable system. %s', err.message);
  end_try_catch
  if (! isfinite (Ts) || Ts < 0)
    error ('ob_control:SampleTime', 'Specify a positive discrete sample period before import');
  endif
  if (isempty (D))
    error ('ob_control:Ports', 'The system must have at least one input and output');
  endif
  if (Ts == 0)
    model = ob_state_space (A, B, C, D, x0);
  else
    model = ob_discrete_state_space (A, B, C, D, Ts, x0);
  endif
  model.port_shapes = {[columns(D) 1]};
  % Keep only ordinary strings. Matrix values always live in the blocks.
  labels.name = get (sys, 'name');
  labels.inname = get (sys, 'inname');
  labels.outname = get (sys, 'outname');
  if (isa (sys, 'ss')), labels.stname = get (sys, 'stname'); endif
  model.control_labels = labels;
endfunction
