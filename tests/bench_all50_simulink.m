function bench_all50_simulink ()
  % Paired MATLAB R2026b Simulink benchmark covering all 50 newly implemented
  % octave-blocks functions across 10 pipelines matching bench_all50_octave.m
  % (10,000 fixed steps, dt = 1e-3, T = 10, ode4, median of 5 warm runs).
  bdclose ('all');
  nruns = 5;

  function run_bench (mdl, name)
    set_param (mdl, 'SolverType', 'Fixed-step', 'Solver', 'ode4', ...
                    'FixedStep', '1e-3', 'StopTime', '10', ...
                    'ReturnWorkspaceOutputs', 'on');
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

  % ---- P01 (4): Sine Wave Function, Polynomial, Signed Sqrt, Unary Minus ----
  m = 'sl_p01'; new_system (m);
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
  run_bench (m, 'P01_MathPoly');

  % ---- P02 (5): Slider Gain, Reciprocal Sqrt, Sum/Product of Elements, MinMax Running Resettable ----
  m = 'sl_p02'; new_system (m);
  add_block ('simulink/Sources/Clock', [m '/t']);
  add_block ('simulink/Math Operations/Sine Wave Function', [m '/Src'], ...
             'Amplitude', '0.4', 'Bias', '2.0', 'Frequency', '2', 'Phase', '0');
  add_block ('simulink/Math Operations/Slider Gain', [m '/SG'], 'gain', '1.5');
  add_block ('simulink/Math Operations/Sqrt', [m '/RSqrt'], 'Operator', 'rSqrt');
  add_block ('simulink/Sources/Constant', [m '/c23'], 'Value', '[2; 3]');
  add_block ('simulink/Signal Routing/Vector Concatenate', [m '/Cat'], 'NumInputs', '2');
  add_block ('simulink/Math Operations/Sum of Elements', [m '/SumEl']);
  add_block ('simulink/Math Operations/Product of Elements', [m '/ProdEl']);
  add_block ('simulink/Math Operations/Add', [m '/Add'], 'Inputs', '++');
  add_block ('simulink/Discrete/Zero-Order Hold', [m '/ZOH'], 'SampleTime', '1e-3');
  add_block ('simulink/Sources/Constant', [m '/Rst'], 'Value', '0', 'OutDataTypeStr', 'boolean');
  add_block ('simulink/Math Operations/MinMax Running Resettable', [m '/MM'], ...
             'Function', 'max', 'vinit', '0');
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 't/1', 'Src/1');
  add_line (m, 'Src/1', 'SG/1');
  add_line (m, 'SG/1', 'RSqrt/1');
  add_line (m, 'RSqrt/1', 'Cat/1');
  add_line (m, 'c23/1', 'Cat/2');
  add_line (m, 'Cat/1', 'SumEl/1');
  add_line (m, 'Cat/1', 'ProdEl/1');
  add_line (m, 'SumEl/1', 'Add/1');
  add_line (m, 'ProdEl/1', 'Add/2');
  add_line (m, 'Add/1', 'ZOH/1');
  add_line (m, 'ZOH/1', 'MM/1');
  add_line (m, 'Rst/1', 'MM/2');
  add_line (m, 'MM/1', 'Out/1');
  run_bench (m, 'P02_MathVecRed');

  % ---- P03 (5): First Order, Lead/Lag, Real Zero, Discrete Zero-Pole, Discrete Derivative ----
  m = 'sl_p03'; new_system (m);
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
  add_block ('simulink/Discrete/Discrete Zero-Pole', [m '/DZP'], ...
             'Zeros', '[0.3]', 'Poles', '[0.5 0.2]', 'Gain', '1', 'SampleTime', '1e-3');
  add_block ('simulink/Discrete/Discrete Derivative', [m '/DDeriv'], ...
             'gainval', '1.0', 'ICPrevScaledInput', '0.0');
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 't/1', 'Src/1');
  add_line (m, 'Src/1', 'ZOH/1');
  add_line (m, 'ZOH/1', 'FO/1');
  add_line (m, 'FO/1', 'LeadLag/1');
  add_line (m, 'LeadLag/1', 'RZ/1');
  add_line (m, 'RZ/1', 'DZP/1');
  add_line (m, 'DZP/1', 'DDeriv/1');
  add_line (m, 'DDeriv/1', 'Out/1');
  run_bench (m, 'P03_DiscreteFilters');

  % ---- P04 (4): First-Order Hold, Unit Delay Enabled, Unit Delay Resettable, Tapped Delay ----
  m = 'sl_p04'; new_system (m);
  add_block ('simulink/Sources/Clock', [m '/t']);
  add_block ('simulink/Math Operations/Sine Wave Function', [m '/Src'], ...
             'Amplitude', '1', 'Bias', '0', 'Frequency', '2', 'Phase', '0');
  add_block ('simulink/Discrete/First-Order Hold', [m '/FOH'], 'Ts', '1e-3');
  add_block ('simulink/Discrete/Zero-Order Hold', [m '/ZOH'], 'SampleTime', '1e-3');
  add_block ('simulink/Sources/Constant', [m '/En'], 'Value', '1');
  add_block ('simulink/Discrete/Delay', [m '/UDE'], 'DelayLength', '1', ...
             'ShowEnablePort', 'on', 'SampleTime', '1e-3');
  add_block ('simulink/Sources/Constant', [m '/Rst'], 'Value', '0');
  add_block ('simulink/Discrete/Delay', [m '/UDR'], 'DelayLength', '1', ...
             'ExternalReset', 'Level', 'SampleTime', '1e-3');
  add_block ('simulink/Discrete/Tapped Delay', [m '/TD'], ...
             'NumDelays', '3', 'vinit', '0', 'samptime', '1e-3', 'DelayOrder', 'Oldest');
  add_block ('simulink/Math Operations/Sum of Elements', [m '/SumEl']);
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 't/1', 'Src/1');
  add_line (m, 'Src/1', 'FOH/1');
  add_line (m, 'FOH/1', 'ZOH/1');
  add_line (m, 'ZOH/1', 'UDE/1');
  add_line (m, 'En/1', 'UDE/2');
  add_line (m, 'UDE/1', 'UDR/1');
  add_line (m, 'Rst/1', 'UDR/2');
  add_line (m, 'UDR/1', 'TD/1');
  add_line (m, 'TD/1', 'SumEl/1');
  add_line (m, 'SumEl/1', 'Out/1');
  run_bench (m, 'P04_DiscreteDelays');

  % ---- P05 (5): Compare To Constant, Compare To Zero, Interval Test, Interval Test Dynamic, Combinatorial Logic ----
  m = 'sl_p05'; new_system (m);
  add_block ('simulink/Sources/Clock', [m '/t']);
  add_block ('simulink/Math Operations/Sine Wave Function', [m '/Src'], ...
             'Amplitude', '2', 'Bias', '0', 'Frequency', '3', 'Phase', '0');
  add_block ('simulink/Logic and Bit Operations/Compare To Constant', [m '/CConst'], ...
             'relop', '>', 'const', '0.5');
  add_block ('simulink/Logic and Bit Operations/Compare To Zero', [m '/CZero'], 'relop', '>=');
  add_block ('simulink/Logic and Bit Operations/Interval Test', [m '/IT'], ...
             'uplimit', '1', 'lowlimit', '-1');
  add_block ('simulink/Sources/Constant', [m '/Up'], 'Value', '1.5');
  add_block ('simulink/Sources/Constant', [m '/Lo'], 'Value', '-0.5');
  add_block ('simulink/Logic and Bit Operations/Interval Test Dynamic', [m '/ITD']);
  add_block ('simulink/Signal Routing/Vector Concatenate', [m '/Cat'], 'NumInputs', '2');
  add_block ('built-in/CombinatorialLogic', [m '/CL'], ...
             'TruthTable', '[0; 1; 1; 0]');
  for j = 1:5
    add_block ('simulink/Commonly Used Blocks/Data Type Conversion', ...
               sprintf ('%s/D%d', m, j), 'OutDataTypeStr', 'double');
  end
  add_block ('simulink/Math Operations/Add', [m '/Add'], 'Inputs', '+++++');
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 't/1', 'Src/1');
  add_line (m, 'Src/1', 'CConst/1');
  add_line (m, 'Src/1', 'CZero/1');
  add_line (m, 'Src/1', 'IT/1');
  add_line (m, 'Up/1', 'ITD/1');
  add_line (m, 'Src/1', 'ITD/2');
  add_line (m, 'Lo/1', 'ITD/3');
  add_line (m, 'CConst/1', 'Cat/1');
  add_line (m, 'CZero/1', 'Cat/2');
  add_line (m, 'Cat/1', 'CL/1');
  add_line (m, 'CConst/1', 'D1/1');
  add_line (m, 'CZero/1', 'D2/1');
  add_line (m, 'IT/1', 'D3/1');
  add_line (m, 'ITD/1', 'D4/1');
  add_line (m, 'CL/1', 'D5/1');
  for j = 1:5
    add_line (m, sprintf ('D%d/1', j), sprintf ('Add/%d', j));
  end
  add_line (m, 'Add/1', 'Out/1');
  run_bench (m, 'P05_LogicCompare');

  % ---- P06 (7): All 7 Detect * edge detectors ----
  m = 'sl_p06'; new_system (m);
  add_block ('simulink/Sources/Repeating Sequence Stair', [m '/Stair'], ...
             'OutValues', '[-2 -1 0 1 2 1 0 -1]', 'tsamp', '1e-3');
  det_paths = { ...
    'simulink/Logic and Bit Operations/Detect Change', ...
    'simulink/Logic and Bit Operations/Detect Increase', ...
    'simulink/Logic and Bit Operations/Detect Decrease', ...
    'simulink/Logic and Bit Operations/Detect Rise Positive', ...
    'simulink/Logic and Bit Operations/Detect Rise Nonnegative', ...
    'simulink/Logic and Bit Operations/Detect Fall Negative', ...
    'simulink/Logic and Bit Operations/Detect Fall Nonpositive'};
  add_block ('simulink/Math Operations/Add', [m '/Add'], 'Inputs', '+++++++');
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  for j = 1:7
    bname = sprintf ('Det%d', j);
    cname = sprintf ('C%d', j);
    add_block (det_paths{j}, [m '/' bname], 'vinit', '0');
    add_block ('simulink/Commonly Used Blocks/Data Type Conversion', [m '/' cname], ...
               'OutDataTypeStr', 'double');
    add_line (m, 'Stair/1', [bname '/1']);
    add_line (m, [bname '/1'], [cname '/1']);
    add_line (m, [cname '/1'], sprintf ('Add/%d', j));
  end
  add_line (m, 'Add/1', 'Out/1');
  run_bench (m, 'P06_EdgeDetectors');

  % ---- P07 (6): Counter Free-Running, Counter Limited, Wrap To Zero, Shift Arithmetic, Difference, Stair ----
  m = 'sl_p07'; new_system (m);
  add_block ('simulink/Sources/Counter Free-Running', [m '/CFR'], 'NumBits', '8', 'tsamp', '1e-3');
  add_block ('simulink/Commonly Used Blocks/Data Type Conversion', [m '/D1'], 'OutDataTypeStr', 'double');
  add_block ('simulink/Discontinuities/Wrap To Zero', [m '/Wrap'], 'Threshold', '100');
  add_block ('simulink/Logic and Bit Operations/Shift Arithmetic', [m '/Shift'], ...
             'BitShiftNumber', '2', 'BitShiftDirection', 'Right');
  add_block ('simulink/Sources/Counter Limited', [m '/CLim'], 'uplimit', '50', 'tsamp', '1e-3');
  add_block ('simulink/Commonly Used Blocks/Data Type Conversion', [m '/D2'], 'OutDataTypeStr', 'double');
  add_block ('simulink/Discrete/Difference', [m '/Diff'], 'ICPrevInput', '0');
  add_block ('simulink/Sources/Repeating Sequence Stair', [m '/Stair'], ...
             'OutValues', '[0 1 3 2 5 1 4]', 'tsamp', '1e-3');
  add_block ('simulink/Math Operations/Add', [m '/Add'], 'Inputs', '+++');
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 'CFR/1', 'D1/1');
  add_line (m, 'D1/1', 'Wrap/1');
  add_line (m, 'Wrap/1', 'Shift/1');
  add_line (m, 'CLim/1', 'D2/1');
  add_line (m, 'D2/1', 'Diff/1');
  add_line (m, 'Shift/1', 'Add/1');
  add_line (m, 'Diff/1', 'Add/2');
  add_line (m, 'Stair/1', 'Add/3');
  add_line (m, 'Add/1', 'Out/1');
  run_bench (m, 'P07_CountersShift');

  % ---- P08 (5): Derivative, Limited 2nd-Order Integrator, Prelookup, Interpolation, PWM ----
  m = 'sl_p08'; new_system (m);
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
  add_block ('simulink/Sources/Constant', [m '/Duty'], 'Value', '0.4');
  add_block ('simulink/Sources/Repeating Sequence', [m '/Carrier'], ...
             'rep_seq_t', '[0 0.05]', 'rep_seq_y', '[0 1]');
  add_block ('simulink/Logic and Bit Operations/Relational Operator', [m '/Cmp'], 'Operator', '>=');
  add_block ('simulink/Commonly Used Blocks/Data Type Conversion', [m '/DPWM'], 'OutDataTypeStr', 'double');
  add_block ('simulink/Math Operations/Add', [m '/Add'], 'Inputs', '++');
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 't/1', 'Src/1');
  add_line (m, 'Src/1', 'Deriv/1');
  add_line (m, 'Deriv/1', 'Int2Lim/1');
  add_line (m, 'Int2Lim/1', 'Pre/1');
  add_line (m, 'Pre/1', 'Interp/1');
  add_line (m, 'Pre/2', 'Interp/2');
  add_line (m, 'Duty/1', 'Cmp/1');
  add_line (m, 'Carrier/1', 'Cmp/2');
  add_line (m, 'Cmp/1', 'DPWM/1');
  add_line (m, 'Interp/1', 'Add/1');
  add_line (m, 'DPWM/1', 'Add/2');
  add_line (m, 'Add/1', 'Out/1');
  run_bench (m, 'P08_ContLookupPWM');

  % ---- P09 (5): Vector Concatenate, Assignment, Dot Product, Manual Switch, Index Vector ----
  m = 'sl_p09'; new_system (m);
  add_block ('simulink/Sources/Clock', [m '/t']);
  add_block ('simulink/Math Operations/Sine Wave Function', [m '/s'], ...
             'Amplitude', '1', 'Bias', '0', 'Frequency', '3', 'Phase', '0');
  add_block ('simulink/Sources/Constant', [m '/v3'], 'Value', '[1; 2; 3]');
  add_block ('simulink/Signal Routing/Vector Concatenate', [m '/Cat'], 'NumInputs', '2');
  add_block ('simulink/Math Operations/Assignment', [m '/Assign'], ...
             'NumberOfDimensions', '1', 'IndexOptionArray', {'Index vector (dialog)'}, ...
             'IndexParamArray', {'2'});
  add_block ('simulink/Math Operations/Dot Product', [m '/Dot']);
  add_block ('simulink/Sources/Constant', [m '/Z'], 'Value', '0');
  add_block ('simulink/Signal Routing/Manual Switch', [m '/MS'], 'sw', '1');
  add_block ('simulink/Sources/Constant', [m '/Idx'], 'Value', '2');
  add_block ('simulink/Sources/Constant', [m '/D1'], 'Value', '10');
  add_block ('simulink/Sources/Constant', [m '/D3'], 'Value', '30');
  add_block ('simulink/Signal Routing/Index Vector', [m '/IV'], 'Inputs', '3', 'DataPortOrder', 'One-based contiguous');
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 't/1', 's/1');
  add_line (m, 's/1', 'Cat/1');
  add_line (m, 'v3/1', 'Cat/2');
  add_line (m, 'Cat/1', 'Assign/1');
  add_line (m, 's/1', 'Assign/2');
  add_line (m, 'Assign/1', 'Dot/1');
  add_line (m, 'Cat/1', 'Dot/2');
  add_line (m, 'Dot/1', 'MS/1');
  add_line (m, 'Z/1', 'MS/2');
  add_line (m, 'Idx/1', 'IV/1');
  add_line (m, 'D1/1', 'IV/2');
  add_line (m, 'MS/1', 'IV/3');
  add_line (m, 'D3/1', 'IV/4');
  add_line (m, 'IV/1', 'Out/1');
  run_bench (m, 'P09_VectorRouting');

  % ---- P10 (4): Repeating Sequence Interpolated, Uniform Random Number, Random Number, Band-Limited White Noise ----
  m = 'sl_p10'; new_system (m);
  add_block ('simulink/Sources/Repeating Sequence Interpolated', [m '/RSI'], ...
             'OutValues', '[0 2 0]', 'TimeValues', '[0 1 2]', 'tsamp', '1e-3');
  add_block ('simulink/Sources/Uniform Random Number', [m '/URN'], ...
             'Minimum', '-1', 'Maximum', '1', 'Seed', '42', 'SampleTime', '1e-3');
  add_block ('simulink/Sources/Random Number', [m '/RN'], ...
             'Mean', '0', 'Variance', '1', 'Seed', '7', 'SampleTime', '1e-3');
  add_block ('simulink/Sources/Band-Limited White Noise', [m '/BLWN'], ...
             'Cov', '0.01', 'Ts', '1e-3', 'seed', '23341');
  add_block ('simulink/Math Operations/Add', [m '/Add'], 'Inputs', '++++');
  add_block ('simulink/Sinks/Out1', [m '/Out']);
  add_line (m, 'RSI/1', 'Add/1');
  add_line (m, 'URN/1', 'Add/2');
  add_line (m, 'RN/1', 'Add/3');
  add_line (m, 'BLWN/1', 'Add/4');
  add_line (m, 'Add/1', 'Out/1');
  run_bench (m, 'P10_SourcesRNG');
end
