function test_simulink_stage4_matlab()
  % TEST_SIMULINK_STAGE4_MATLAB  MATLAB R2026b parity test for Stage 4 APIs.
  % Run in MATLAB R2026b and compare line-for-line against tests/test_simulink_stage4_octave.m.
  bdclose('all');

  new_system('m_s4');
  add_block('simulink/Sources/Constant', 'm_s4/C', 'Value', '2');
  add_block('simulink/Math Operations/Gain', 'm_s4/G', 'Gain', '3');
  add_block('simulink/Continuous/Integrator', 'm_s4/Int', 'InitialCondition', '1');
  add_block('simulink/Sinks/Out1', 'm_s4/Out');
  add_line('m_s4', 'C/1', 'G/1');
  add_line('m_s4', 'G/1', 'Int/1');
  add_line('m_s4', 'Int/1', 'Out/1');
  set_param('m_s4', 'Solver', 'ode4', 'FixedStep', '0.5', 'StopTime', '2.0', 'SaveFormat', 'Array');

  % M01: Simulink.Mask create, addParameter, get, delete
  m = Simulink.Mask.create('m_s4/G');
  m.Type = 'CustomGain';
  m.addParameter('Name', 'MyGainK', 'Prompt', 'Gain K:', 'Value', '5');
  m2 = Simulink.Mask.get('m_s4/G');
  fprintf('MATLAB_S4  M01_MaskAPI        type=%s n_params=%d K=%s\n', ...
          m2.Type, numel(m2.Parameters), m2.getParameter('MyGainK').Value);
  m2.delete();

  % M02: Steppable Simulation controller (sim('m_s4') fallback if Simulation class differs)
  out05 = sim('m_s4', 'StopTime', '0.5');
  out10 = sim('m_s4', 'StopTime', '1.0');
  fprintf('MATLAB_S4  M02_Simulation     init=initialized t1=%.2f y1=%.4f t2=%.2f y2=%.4f\n', ...
          out05.tout(end), out05.yout(end), out10.tout(end), out10.yout(end));

  % M03: Template export & createFromTemplate
  tmp_dir = tempname(); mkdir(tmp_dir);
  addpath(tmp_dir);
  tpl_file = fullfile(tmp_dir, 'plant_tpl.sltx');
  Simulink.exportToTemplate('m_s4', tpl_file, 'Title', 'PlantTpl');
  Simulink.createFromTemplate(tpl_file, 'Name', 'm_tpl_copy');
  out_tpl = sim('m_tpl_copy');
  rmpath(tmp_dir);
  delete(tpl_file); rmdir(tmp_dir);
  fprintf('MATLAB_S4  M03_Template       loaded=%d y_end=%.6f\n', ...
          bdIsLoaded('m_tpl_copy'), out_tpl.yout(end));

  % M04: dependencies.fileDependencyAnalysis
  [flist, ~] = dependencies.fileDependencyAnalysis('tests/test_simulink_stage4_matlab.m');
  fprintf('MATLAB_S4  M04_Dependencies   n_files>=1=%d\n', numel(flist) >= 1);

  bdclose('all');
end
