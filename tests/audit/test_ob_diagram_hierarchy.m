function test_ob_diagram_hierarchy ()
  % Static inspection must include bodies that are disabled at time zero.
  m = ob_scalar_initial_example ('nested');
  [report, dims] = ob_check_diagram (m, [5 3 2]);
  assert (dims, [1 2]);
  assert (report.children{5}.sample_times(3,:), [.5 .25]);
  assert (report.children{5}.children{3}.shapes{2}, [1 2]);
  r = ob_run (m, 0:.25:2);
  assert (size (r.values{1,6}), dims);
  assert (size (r.values{end,6}), dims);
  reject (@() ob_check_diagram (m, [5 3 8]), ...
          'octave_blocks:UnknownBlockPath', {'8'});
  bad = m;
  bad.blocks(5).value.blocks(3).value.execution.initial_outputs = {[1;2]};
  reject (@() ob_check_diagram (bad), 'ob_codegen:InvalidShape', ...
          {'Outer','Inner','initial output shape'});
  bad = m;
  bad.blocks(5).value.blocks(3).value.edges(1,1) = 2;
  reject (@() ob_check_diagram (bad), 'ob_execution_order:AlgebraicLoop', ...
          {'Outer','Inner','Triple'});

  m = ob_enabled_multirate_example ();
  m.blocks(1).value = [1;2];
  reject (@() ob_check_diagram (m), 'ob_codegen:InvalidShape', ...
          {'Multirate enabled','Fast Euler','input 2x1','initial 1x1'});
  m.blocks(3).value.blocks(2).value = zeros (2,1);
  m.blocks(3).value.blocks(3).value = zeros (2,1);
  [report, dims] = ob_check_diagram (m, 3);
  assert (dims, [2 1;2 1]);
  assert (report.children{3}.sample_times(2:3,:), [.125 0;.25 0]);
  t = 0:.125:1;
  a = ob_run (m, t);
  b = ob_accelerate (m, t);
  assert (a.values(:,4:5), b.values(:,4:5));
  for port = 1:2
    for k = 1:numel (t)
      assert (size (a.values{k,3+port}), dims(port,:));
    endfor
  endfor
  [unused, dims] = ob_check_diagram (ob_multioutput_example (), 2);
  assert (dims, [1 3;1 3]);
  [unused, dims] = ob_check_diagram (ob_observer_feedback_example (), [11 3]);
  assert (dims, [2 1]);
  disp ('Nested diagram dimensions and algebraic loop checks passed');
endfunction

function reject (fn, id, fragments)
  try
    fn ();
  catch err
    assert (err.identifier, id);
    for fragment = fragments
      assert (! isempty (strfind (err.message, fragment{1})), err.message);
    endfor
    return;
  end_try_catch
  error ('Expected %s', id);
endfunction
