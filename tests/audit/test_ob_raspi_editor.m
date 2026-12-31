function test_ob_raspi_editor ()
  graphics_toolkit ('qt');
  previous = get (0,'defaultfigurevisible');
  set (0,'defaultfigurevisible','off');
  fig = [];
  unwind_protect
    fig = octave_blocks ();
    click_menu (fig, 'Button to LED example (offline)');
    state = guidata (fig);
    assert (isequal (state.model, ob_raspi_example ()));
    assert (state.config, [0 1 .25]);
    click_menu (fig, 'Add digital input');
    state = guidata (fig);
    assert (state.model.blocks(end).name, 'Digital input 2');
    assert (state.model.inputs{2}.values, 0);
    click_menu (fig, 'Add digital output');
    state = guidata (fig);
    assert (state.model.blocks(end).name, 'Digital output 2');
    button = findall (fig,'style','pushbutton','string','Undo');
    assert (isscalar (button));
    feval (get (button,'callback'),button,[]);
    state = guidata (fig);
    assert (state.model.blocks(end).name, 'Digital input 2');
    disp ('Raspberry Pi offline editor checks passed');
  unwind_protect_cleanup
    if (ishghandle (fig)), delete (fig); endif
    set (0,'defaultfigurevisible',previous);
  end_unwind_protect
endfunction

function click_menu (fig, label)
  item = findall (fig, 'type', 'uimenu', 'label', label);
  assert (isscalar (item));
  feval (get (item, 'callback'), item, []);
endfunction
