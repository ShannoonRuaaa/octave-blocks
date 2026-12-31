function test_ob_mixed_transfers ()
  octave = exist ('OCTAVE_VERSION', 'builtin') ~= 0;
  previous = '';
  if octave
    ob_simulink_setup ();
    previous = ob_simulink ('compatibility');
    ob_simulink ('compatibility', 'R2026b');
  else
    load_system ('simulink');
  end
  name = 'ob_mixed_transfers';
  new_system (name);
  cleanup = onCleanup (@() finish_test (name, octave, previous));
  add = @(lib, id, varargin) add_block (['simulink/' lib], [name '/' id], varargin{:});
  wire = @(a,b) add_line (name, a, b);
  add ('Sources/Clock', 'Time');
  add ('Discrete/Zero-Order Hold', 'A', 'SampleTime', '.5');
  add ('Discrete/Zero-Order Hold', 'B', 'SampleTime', '.75');
  wire ('Time/1', 'A/1');
  wire ('Time/1', 'B/1');
  for op = {'Sum','Product'}
    id = op{1};
    add (['Math Operations/' id], id);
    add ('Signal Attributes/Rate Transition', [id 'Transfer'], ...
         'OutPortSampleTime', '.125', 'InitialCondition', '7', ...
         'Integrity', 'on', 'Deterministic', 'on');
    if octave, set_param ([name '/' id 'Transfer'], 'OctaveInputSampleTime', 'auto'); end
    add ('Sinks/Out1', [id 'Out']);
    wire ('A/1', [id '/1']);
    wire ('B/1', [id '/2']);
    wire ([id '/1'], [id 'Transfer/1']);
    wire ([id 'Transfer/1'], [id 'Out/1']);
  end
  set_param (name, 'StopTime', '2', 'Solver', 'ode4', 'FixedStep', '.125', 'SaveFormat', 'Array');
  if ~octave
    set_param (name, 'SolverType', 'Fixed-step', 'SaveOutput', 'on', ...
               'ReturnWorkspaceOutputs', 'on', 'EnableMultiTasking', 'off');
  end
  for b = [.75 1]
    set_param ([name '/B'], 'SampleTime', num2str (b));
    for dest = [.125 .5]
      for id = {'SumTransfer','ProductTransfer'}
        set_param ([name '/' id{1}], 'OutPortSampleTime', num2str (dest));
      end
      out = sim (name);
      t = (0:.125:2)';
      dt = gcd (4, round (8*b)) / 8;
      if dest < dt
        sample = dt * (floor (t/dt) - 1);
      else
        sample = dest * floor (t/dest);
      end
      a_value = .5 * floor (sample/.5);
      b_value = b * floor (sample/b);
      expected = [a_value+b_value a_value.*b_value];
      expected(sample < 0,:) = 7;
      assert (isequal (out.yout, expected));
      if ~octave
        feval (name, [], [], [], 'compile');
        stop = onCleanup (@() feval (name, [], [], [], 'term'));
      end
      for id = {'Sum','Product'}
        assert (isequal (get_param ([name '/' id{1}], 'CompiledSampleTime'), [dt 0]));
        rates = [dest 0];
        if dt ~= dest, rates = {[min(dt,dest) 0]; [max(dt,dest) 0]}; end
        assert (isequal (get_param ([name '/' id{1} 'Transfer'], 'CompiledSampleTime'), rates));
      end
      if octave
        model = ob_simulink ('get_model', name);
        ids = find (strcmp ({model.blocks.type}, 'Outport'));
        idx = [1 2 6 9 14 17];
        for solver = {'rk4','ode45'}
          opts = struct ('solver', solver{1});
          r = ob_run (model, t(idx)', opts);
          c = ob_accelerate (model, t(idx)', opts);
          assert (isequal (cell2mat (r.values(:,ids)), expected(idx,:)));
          assert (isequal (cell2mat (c.values(:,ids)), expected(idx,:)));
        end
      else
        clear stop;
      end
    end
  end

  % A third clock changes the common period from .5 to .25. Library
  % subsystems must account for every input, including the last one.
  add ('Discrete/Zero-Order Hold', 'C', 'SampleTime', '.75');
  wire ('Time/1', 'C/1');
  set_param ([name '/Sum'], 'Inputs', '++-');
  set_param ([name '/Product'], 'Inputs', '3');
  for id = {'Sum','Product'}
    wire ('C/1', [id{1} '/3']);
    set_param ([name '/' id{1} 'Transfer'], 'OutPortSampleTime', '.125');
  end
  out = sim (name);
  sample = .25 * (floor (t/.25) - 1);
  a_value = .5 * floor (sample/.5);
  b_value = floor (sample);
  c_value = .75 * floor (sample/.75);
  expected = [a_value+b_value-c_value a_value.*b_value.*c_value];
  expected(sample < 0,:) = 7;
  assert (isequal (out.yout, expected));
  disp ('Mixed arithmetic Rate Transition checks passed');
end

function finish_test (name, octave, previous)
  close_system (name, 0);
  if octave, ob_simulink ('compatibility', previous); end
end
