function test_simulink_stages1_2_matlab()
  % TEST_SIMULINK_STAGES1_2_MATLAB  MATLAB R2026b Simulink parity test for Stage 1, Wave A, and Stage 2 (Wave B).
  % Run in MATLAB R2026b and compare line-for-line against tests/test_simulink_stages1_2_octave.m.
  bdclose('all');
  Simulink.sdi.clear();

  % T01: Session, Handles, Diagram Queries
  new_system('m_p1');
  add_block('simulink/Sources/Constant', 'm_p1/C', 'Value', '2');
  add_block('simulink/Math Operations/Gain', 'm_p1/G', 'Gain', '3');
  add_block('simulink/Continuous/Integrator', 'm_p1/Int', 'InitialCondition', '1');
  add_block('simulink/Sinks/Out1', 'm_p1/Out');
  add_line('m_p1', 'C/1', 'G/1');
  add_line('m_p1', 'G/1', 'Int/1');
  add_line('m_p1', 'Int/1', 'Out/1');
  set_param('m_p1', 'Solver', 'ode4', 'FixedStep', '0.1', 'StopTime', '2.0', 'SaveFormat', 'Array');
  hG = getSimulinkBlockHandle('m_p1/G');
  n_blks = numel(Simulink.findBlocks('m_p1'));
  n_gains = numel(Simulink.findBlocksOfType('m_p1', 'Gain'));
  fprintf('MATLAB_API  T01_ModelQueries      loaded=%d dirty=%d n_blks=%d n_gains=%d root=%s\n', ...
          bdIsLoaded('m_p1'), bdIsDirty('m_p1'), n_blks, n_gains, getfullname(bdroot(hG)));

  % T02: Subsystem Create + Expand Simulation Parity
  out_flat = sim('m_p1');
  Simulink.BlockDiagram.createSubsystem([getSimulinkBlockHandle('m_p1/G'), getSimulinkBlockHandle('m_p1/Int')]);
  out_sub = sim('m_p1');
  Simulink.BlockDiagram.expandSubsystem('m_p1/Subsystem');
  out_exp = sim('m_p1');
  fprintf('MATLAB_API  T02_SubsysParity      y_flat=%.6f y_sub=%.6f y_exp=%.6f\n', ...
          out_flat.yout(end), out_sub.yout(end), out_exp.yout(end));

  % T03: replace_block + ConfigSet Switch
  replace_block('m_p1', 'Name', 'G', 'Gain', 'noprompt');
  set_param('m_p1/G', 'Gain', '4');
  out_rep = sim('m_p1');
  cs_alt = Simulink.ConfigSet;
  cs_alt.Name = 'AltCfg';
  set_param(cs_alt, 'Solver', 'ode4', 'FixedStep', '0.1', 'StopTime', '1.0', 'SaveFormat', 'Array');
  attachConfigSet('m_p1', cs_alt);
  setActiveConfigSet('m_p1', 'AltCfg');
  out_cfg = sim('m_p1');
  fprintf('MATLAB_API  T03_ReplaceConfigSet  y_rep=%.6f y_cfg=%.6f active=%s\n', ...
          out_rep.yout(end), out_cfg.yout(end), getActiveConfigSet('m_p1').Name);

  % T04: linmod, dlinmod, trim on 1st-order plant xdot = -2*x + u, y = x
  new_system('m_lin');
  add_block('simulink/Sources/In1', 'm_lin/u');
  add_block('simulink/Math Operations/Sum', 'm_lin/Sum', 'Inputs', '+-');
  add_block('simulink/Continuous/Integrator', 'm_lin/Int');
  add_block('simulink/Math Operations/Gain', 'm_lin/A', 'Gain', '2');
  add_block('simulink/Sinks/Out1', 'm_lin/y');
  add_line('m_lin', 'u/1', 'Sum/1');
  add_line('m_lin', 'Sum/1', 'Int/1');
  add_line('m_lin', 'Int/1', 'A/1');
  add_line('m_lin', 'A/1', 'Sum/2');
  add_line('m_lin', 'Int/1', 'y/1');
  [A, B, C, D] = linmod('m_lin');
  [Ad, Bd, Cd, Dd] = dlinmod('m_lin', 0.1);
  [xop, uop, yop, dxop] = trim('m_lin', 0, 4, [], [], 1);
  fprintf('MATLAB_API  T04_LinmodTrim        A=%.6f B=%.6f Ad=%.6f Bd=%.6f xop=%.6f dx=%.6f\n', ...
          A, B, Ad, Bd, xop, dxop);

  % T05: Simulink.SimulationInput + non-mutating sim(simIn)
  assignin('base', 'k_par', 1.0);
  new_system('m_wa');
  add_block('simulink/Sources/Constant', 'm_wa/C', 'Value', 'k_par');
  add_block('simulink/Math Operations/Gain', 'm_wa/G', 'Gain', '2');
  add_block('simulink/Continuous/Integrator', 'm_wa/Int', 'InitialCondition', '3');
  add_block('simulink/Sinks/Out1', 'm_wa/Out');
  add_line('m_wa', 'C/1', 'G/1');
  add_line('m_wa', 'G/1', 'Int/1');
  add_line('m_wa', 'Int/1', 'Out/1');
  set_param('m_wa', 'Solver', 'ode4', 'FixedStep', '0.1', 'StopTime', '1.0', 'SaveFormat', 'Array');
  si = Simulink.SimulationInput('m_wa');
  si = si.setBlockParameter('m_wa/G', 'Gain', '5');
  si = si.setModelParameter('StopTime', '2.0');
  si = si.setVariable('k_par', 1.5);
  out_si = sim(si);
  fprintf('MATLAB_API  T05_SimulationInput   y_end=%.6f orig_gain=%s orig_stop=%s\n', ...
          out_si.yout(end), get_param('m_wa/G', 'Gain'), get_param('m_wa', 'StopTime'));

  % T06: parsim 4-run gain sweep (or sim array if Parallel Computing Toolbox absent)
  gains = [1, 2, 5, 10];
  sw(1:4) = Simulink.SimulationInput('m_wa');
  for k = 1:4
    sw(k) = Simulink.SimulationInput('m_wa');
    sw(k) = sw(k).setBlockParameter('m_wa/G', 'Gain', num2str(gains(k)));
    sw(k) = sw(k).setVariable('k_par', 1.0);
  end
  outs = sim(sw);
  fprintf('MATLAB_API  T06_ParsimSweep       y=[%.4f %.4f %.4f %.4f]\n', ...
          outs(1).yout(end), outs(2).yout(end), outs(3).yout(end), outs(4).yout(end));

  % T07: getInitialState & getAlgebraicLoops
  xinit = Simulink.BlockDiagram.getInitialState('m_wa');
  loops0 = Simulink.BlockDiagram.getAlgebraicLoops('m_wa');
  new_system('m_alg');
  add_block('simulink/Sources/Constant', 'm_alg/C', 'Value', '1');
  add_block('simulink/Math Operations/Sum', 'm_alg/S', 'Inputs', '+-');
  add_block('simulink/Math Operations/Gain', 'm_alg/G', 'Gain', '0.5');
  add_block('simulink/Sinks/Out1', 'm_alg/Out');
  add_line('m_alg', 'C/1', 'S/1');
  add_line('m_alg', 'S/1', 'G/1');
  add_line('m_alg', 'G/1', 'S/2');
  add_line('m_alg', 'G/1', 'Out/1');
  loops1 = Simulink.BlockDiagram.getAlgebraicLoops('m_alg');
  fprintf('MATLAB_API  T07_StateAndLoops     x0=%.6f loops_acyclic=%d loops_alg=%d\n', ...
          xinit.signals(1).values, numel(loops0), numel(loops1));

  % T08: Simulink.SimulationData.Dataset
  ts1 = timeseries([1; 2; 3], [0; 1; 2]);
  ts2 = timeseries([10; 20; 30], [0; 1; 2]);
  sigA = Simulink.SimulationData.Signal; sigA.Name = 'a'; sigA.Values = ts1;
  sigB = Simulink.SimulationData.Signal; sigB.Name = 'b'; sigB.Values = ts2;
  ds = Simulink.SimulationData.Dataset;
  ds = ds.addElement(sigA);
  ds = ds.addElement(sigB);
  fprintf('MATLAB_API  T08_Dataset           n=%d a_end=%.6f b_end=%.6f\n', ...
          ds.numElements, ds.getElement('a').Values.Data(end), ds.getElement('b').Values.Data(end));

  % T09: Simulink.sdi runs, stats & compareSignals
  set_param('m_wa', 'StopTime', '2.0');
  set_param('m_wa/G', 'Gain', '2');
  out_b = sim('m_wa');
  set_param('m_wa/G', 'Gain', '2.005');
  out_c = sim('m_wa');
  ts_b = timeseries(out_b.yout, out_b.tout);
  ts_c = timeseries(out_c.yout, out_c.tout);
  [r1, ~, sids1] = Simulink.sdi.createRun('Base', 'namevalue', {'y'}, {ts_b});
  [r2, ~, sids2] = Simulink.sdi.createRun('Cmp', 'namevalue', {'y'}, {ts_c});
  sig1 = Simulink.sdi.getSignal(sids1(1));
  sig1.AbsTol = 1e-3;
  d_tight = Simulink.sdi.compareSignals(sids1(1), sids2(1));
  status_tight = char(d_tight.Status);
  maxdiff_tight = max(abs(d_tight.Diff.Data));
  sig1.AbsTol = 0.02;
  d_loose = Simulink.sdi.compareSignals(sids1(1), sids2(1));
  status_loose = char(d_loose.Status);
  fprintf('MATLAB_API  T09_SDI_Compare       runs=%d min=%.4f max=%.4f mean=%.4f tight=%s loose=%s maxdiff=%.6f\n', ...
          Simulink.sdi.getRunCount(), min(sig1.Values.Data), max(sig1.Values.Data), mean(sig1.Values.Data), ...
          status_tight, status_loose, maxdiff_tight);

  % T10: sldiagnostics & checksum determinism
  cs1 = Simulink.BlockDiagram.getChecksum('m_wa');
  cs2 = Simulink.BlockDiagram.getChecksum('m_wa');
  set_param('m_wa/G', 'Gain', '9');
  cs3 = Simulink.BlockDiagram.getChecksum('m_wa');
  [~, rpt] = sldiagnostics('m_wa', 'CompileStats');
  n_blks_diag = numel(Simulink.findBlocks('m_wa'));
  fprintf('MATLAB_API  T10_DiagChecksum      cs_same=%d cs_diff=%d n_blks=%d\n', ...
          isequal(cs1, cs2), ~isequal(cs1, cs3), n_blks_diag);

  Simulink.sdi.clear();
  bdclose('all');
end
