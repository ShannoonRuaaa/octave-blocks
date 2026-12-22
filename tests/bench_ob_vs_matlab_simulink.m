function bench_ob_vs_matlab_simulink ()
  % Paired MATLAB R2026b Simulink benchmark matching bench_ob_vs_matlab_octave.m
  % (10,000 fixed steps, dt = 1e-3, T = 10, ode4, median of 5 warm runs).
  bdclose ('all');
  nruns = 5;

  function run_bench (mdl, name)
    set_param (mdl, 'SolverType', 'Fixed-step', 'Solver', 'ode4', ...
                    'FixedStep', '1e-3', 'StopTime', '10', ...
                    'ReturnWorkspaceOutputs', 'on');
    % Warm-up (compiles/JITs model)
    out = sim (mdl);
    times = zeros (1, nruns);
    for r = 1:nruns
      t0 = tic ();
      out = sim (mdl);
      times(r) = toc (t0);
    end
    med_ms = 1000 * median (times);
    y = out.yout;
    if (isa (y, 'Simulink.SimulationData.Dataset'))
      y = y.get(1).Values.Data;
    end
    fprintf ('MATLAB_SIM  %-20s  median=%7.2f ms  (y_end=%.6f)\n', name, med_ms, y(end));
    close_system (mdl, 0);
  end

  % ---- Bench 1: Math & Polynomial pipeline ----
  m = 'sl_b1'; new_system (m);
  add_block ('simulink/Sources/Clock', [m '/t']);
  add_block ('simulink/Math Operations/Sine Wave Function', [m '/SinFn'], ...
             'Amplitude', '2', 'Bias', '0.5', 'Frequency', '1.5', 'Phase', '0.2');
  add_block ('simulink/Math Operations/Polynomial', [m '/Poly'], 'coefs', '[0.5 -1.2 0.8 1.0]');
  add_block ('simulink/Math Operations/Sqrt', [m '/SignedSqrt'], 'Operator', 'signedSqrt');
  add_block ('simulink/Math Operations/Unary Minus', [m '/Neg']);
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 't/1', 'SinFn/1');
  add_line (m, 'SinFn/1', 'Poly/1');
  add_line (m, 'Poly/1', 'SignedSqrt/1');
  add_line (m, 'SignedSqrt/1', 'Neg/1');
  add_line (m, 'Neg/1', 'Out/1');
  run_bench (m, 'B1_MathPoly');

  % ---- Bench 2: Discrete filter & compensator cascade ----
  m = 'sl_b2'; new_system (m);
  add_block ('simulink/Sources/Clock', [m '/t']);
  add_block ('simulink/Math Operations/Sine Wave Function', [m '/Src'], ...
             'Amplitude', '1', 'Bias', '0', 'Frequency', '2*pi', 'Phase', '0');
  add_block ('simulink/Discrete/Zero-Order Hold', [m '/ZOH'], 'SampleTime', '1e-3');
  add_block ('simulink/Discrete/Transfer Fcn First Order', [m '/FO'], ...
             'PoleZ', '0.9', 'ICPrevOutput', '0');
  add_block ('simulink/Discrete/Transfer Fcn Lead or Lag', [m '/LeadLag'], ...
             'PoleZ', '0.95', 'ZeroZ', '0.8', 'ICPrevOutput', '0');
  add_block ('simulink/Discrete/Transfer Fcn Real Zero', [m '/RZ'], ...
             'ZeroZ', '0.5', 'ICPrevInput', '0');
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 't/1', 'Src/1');
  add_line (m, 'Src/1', 'ZOH/1');
  add_line (m, 'ZOH/1', 'FO/1');
  add_line (m, 'FO/1', 'LeadLag/1');
  add_line (m, 'LeadLag/1', 'RZ/1');
  add_line (m, 'RZ/1', 'Out/1');
  run_bench (m, 'B2_DiscreteFilters');

  % ---- Bench 3: Counters, Stair, Interval & Edge Detection ----
  m = 'sl_b3'; new_system (m);
  add_block ('simulink/Sources/Repeating Sequence Stair', [m '/Stair'], ...
             'OutValues', '[0 1 3 2 5 1 4]', 'tsamp', '1e-3');
  add_block ('simulink/Discontinuities/Wrap To Zero', [m '/Wrap'], 'Threshold', '4');
  add_block ('simulink/Logic and Bit Operations/Detect Increase', [m '/Inc'], 'vinit', '0');
  add_block ('simulink/Commonly Used Blocks/Data Type Conversion', [m '/Cast'], ...
             'OutDataTypeStr', 'double');
  add_block ('simulink/Discrete/Difference', [m '/Diff'], 'ICPrevInput', '0');
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 'Stair/1', 'Wrap/1');
  add_line (m, 'Wrap/1', 'Inc/1');
  add_line (m, 'Inc/1', 'Cast/1');
  add_line (m, 'Cast/1', 'Diff/1');
  add_line (m, 'Diff/1', 'Out/1');
  run_bench (m, 'B3_LogicCounters');

  % ---- Bench 4: Continuous Derivative + Limited 2nd-Order Integrator + Prelookup ----
  m = 'sl_b4'; new_system (m);
  add_block ('simulink/Sources/Clock', [m '/t']);
  add_block ('simulink/Math Operations/Sine Wave Function', [m '/Src'], ...
             'Amplitude', '1', 'Bias', '0', 'Frequency', '1', 'Phase', '0');
  add_block ('simulink/Continuous/Transfer Fcn', [m '/Deriv'], ...
             'Numerator', '[1 0]', 'Denominator', '[0.05 1]');
  add_block ('simulink/Continuous/Integrator, Second-Order Limited', [m '/Int2Lim'], ...
             'ICX', '0', 'ICDXDT', '0', 'LowerLimitX', '-2', 'UpperLimitX', '2', ...
             'LowerLimitDXDT', '-3', 'UpperLimitDXDT', '3');
  add_block ('simulink/Lookup Tables/Prelookup', [m '/Pre'], 'BreakpointsData', '[-2 -1 0 1 2]');
  add_block ('simulink/Lookup Tables/Interpolation Using Prelookup', [m '/Interp'], ...
             'Table', '[4 1 0 1 4]', 'NumberOfTableDimensions', '1');
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 't/1', 'Src/1');
  add_line (m, 'Src/1', 'Deriv/1');
  add_line (m, 'Deriv/1', 'Int2Lim/1');
  add_line (m, 'Int2Lim/1', 'Pre/1');
  add_line (m, 'Pre/1', 'Interp/1');
  add_line (m, 'Pre/2', 'Interp/2');
  add_line (m, 'Interp/1', 'Out/1');
  run_bench (m, 'B4_ContDerivLookup');

  % ---- Bench 5: Vector Concatenate + Assignment + Dot Product ----
  m = 'sl_b5'; new_system (m);
  add_block ('simulink/Sources/Clock', [m '/t']);
  add_block ('simulink/Math Operations/Sine Wave Function', [m '/s'], ...
             'Amplitude', '1', 'Bias', '0', 'Frequency', '3', 'Phase', '0');
  add_block ('simulink/Sources/Constant', [m '/v3'], 'Value', '[1; 2; 3]');
  add_block ('simulink/Signal Routing/Vector Concatenate', [m '/Cat'], 'NumInputs', '2');
  add_block ('simulink/Math Operations/Assignment', [m '/Assign'], ...
             'NumberOfDimensions', '1', 'IndexOptionArray', {'Index vector (dialog)'}, ...
             'IndexParamArray', {'2'});
  add_block ('simulink/Math Operations/Dot Product', [m '/Dot']);
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 't/1', 's/1');
  add_line (m, 's/1', 'Cat/1');
  add_line (m, 'v3/1', 'Cat/2');
  add_line (m, 'Cat/1', 'Assign/1');
  add_line (m, 's/1', 'Assign/2');
  add_line (m, 'Assign/1', 'Dot/1');
  add_line (m, 'Cat/1', 'Dot/2');
  add_line (m, 'Dot/1', 'Out/1');
  run_bench (m, 'B5_VectorRouting');
end
