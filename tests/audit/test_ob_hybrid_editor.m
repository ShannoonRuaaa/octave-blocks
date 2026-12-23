function test_ob_hybrid_editor ()
  graphics_toolkit ('qt');
  previous = get (0, 'defaultfigurevisible');
  set (0, 'defaultfigurevisible', 'off');
  fig = [];
  unwind_protect
    fig = octave_blocks ();
    invoke (fig, 'Sampled feedback demo');
    state = guidata (fig);
    assert (state.model.sample_times([6 4],:), [.05 0; .2 .05]);
    assert (state.model.blocks(3).type, 'Subsystem');
    ob_check_diagram (state.model);
    for label = {'PID Controller','Discrete PID','Luenberger Observer', ...
                 'RC Low Pass','Series RLC','DC Motor'}
      count = numel (state.model.blocks);
      invoke (fig, label{1});
      state = guidata (fig);
      assert (state.selected, count + 1);
      b = state.model.blocks(end);
      assert (b.type, 'Subsystem');
      assert (b.name, label{1});
      assert (isfield (b.value, 'edges'));
      assert (rows (state.model.sample_times), count + 1);
    endfor
    disp ('Hybrid editor checks passed');
  unwind_protect_cleanup
    if (ishghandle (fig)), delete (fig); endif
    set (0, 'defaultfigurevisible', previous);
  end_unwind_protect
endfunction

function invoke (fig, label)
  item = findall (fig, 'type', 'uimenu', 'label', label);
  assert (numel (item), 1);
  feval (get (item, 'callback'), item, []);
endfunction
