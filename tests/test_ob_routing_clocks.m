function test_ob_routing_clocks ()
  % Run from test_ob_simulink_api in Octave or directly in MATLAB with
  % Simulink. Only Octave needs the explicit request for rate inference.
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  if ~octave, load_system ('simulink'); end
  name = 'ob_routing_clocks';
  new_system (name);
  cleanup = onCleanup (@() close_system (name, 0));
  block = @(path, id, varargin) add_block (['simulink/' path], [name '/' id], varargin{:});
  wire = @(from, to) add_line (name, from, to);

  % Construct downstream first. A constant selector has no clock, and
  % the switch consumes the sampled path on both its control and data pins.
  block ('Sinks/Out1', 'Out');
  block ('Signal Attributes/Rate Transition', 'Transfer', ...
         'OutPortSampleTime', '0.25', 'InitialCondition', '5', ...
         'Integrity', 'on', 'Deterministic', 'on');
  block ('Signal Routing/Multiport Switch', 'Route', ...
         'Inputs', '2', 'DataPortOrder', 'One-based contiguous');
  block ('Signal Routing/Switch', 'Select', 'Criteria', 'u2 >= Threshold', 'Threshold', '1');
  block ('Math Operations/MinMax', 'FloorValue', 'Function', 'max', 'Inputs', '2');
  block ('Discontinuities/Dead Zone', 'Band', 'LowerValue', '-0.25', 'UpperValue', '0.25');
  block ('Discontinuities/Saturation', 'Clip', 'LowerLimit', '-2', 'UpperLimit', '2');
  block ('Math Operations/Abs', 'Magnitude');
  block ('Discrete/Zero-Order Hold', 'Hold', 'SampleTime', '0.75');
  block ('Sources/Clock', 'Clock');
  block ('Sources/Constant', 'One', 'Value', '1');
  wire ('Transfer/1', 'Out/1');
  wire ('Route/1', 'Transfer/1');
  wire ('One/1', 'Route/1');
  wire ('Select/1', 'Route/2');
  wire ('One/1', 'Route/3');
  wire ('FloorValue/1', 'Select/1');
  wire ('Magnitude/1', 'Select/2');
  wire ('One/1', 'Select/3');
  wire ('Band/1', 'FloorValue/1');
  wire ('One/1', 'FloorValue/2');
  wire ('Clip/1', 'Band/1');
  wire ('Magnitude/1', 'Clip/1');
  wire ('Hold/1', 'Magnitude/1');
  wire ('Clock/1', 'Hold/1');
  set_param (name, 'StopTime', '3', 'Solver', 'ode4', 'FixedStep', '0.25', 'SaveFormat', 'Array');
  transfer = [name '/Transfer'];
  if octave
    set_param (transfer, 'OctaveInputSampleTime', 'auto');
  else
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', ...
               'SaveTime', 'on', 'ReturnWorkspaceOutputs', 'on');
  end
  out = sim (name);
  % Deterministic slow-to-fast transfers deliver the preceding slow sample.
  expected = [5 5 5 1 1 1 1 1 1 1.25 1.25 1.25 1.75];
  assert (isequal (out.tout(:)', 0:0.25:3));
  assert (isequal (out.yout(:)', expected));
  if ~octave, return; end

  set_param (transfer, 'OctaveInputSampleTime', '0.75');
  explicit = sim (name);
  assert (isequal (out.yout, explicit.yout));
  set_param (transfer, 'OctaveInputSampleTime', 'auto');
  if ~isempty (file_in_path (getenv ('PATH'), 'gcc.exe')) || ~isempty (file_in_path (getenv ('PATH'), 'gcc'))
    fast = sim (name, 'SimulationMode', 'accelerator');
    assert (fast.SimulationMetadata.Accelerated);
    assert (isequal (out.yout, fast.yout));
  end

  % Recompute after an upstream edit. The unselected data port still
  % participates in clock inference, even with a constant control value.
  set_param ([name '/Hold'], 'SampleTime', '0.5');
  changed = sim (name);
  assert (isequal (changed.yout(:)', [5 5 1 1 1 1 1 1 1.25 1.25 1.75 1.75 1.75]));
  block ('Discrete/Zero-Order Hold', 'Other', 'SampleTime', '0.75');
  wire ('Clock/1', 'Other/1');
  delete_line (name, 'One/1', 'Route/3');
  wire ('Other/1', 'Route/3');
  rejected = false;
  try
    sim (name);
  catch err
    if ~strcmp (err.identifier, 'ob_simulink:InvalidParameter') || ...
       isempty (strfind (err.message, 'cannot infer the input rate'))
      rethrow (err);
    end
    rejected = true;
  end
  assert (rejected);
  set_param ([name '/Other'], 'SampleTime', '0.5');
  restored = sim (name);
  assert (isequal (restored.yout, changed.yout));
end
