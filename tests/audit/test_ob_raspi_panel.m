function test_ob_raspi_panel ()
  setup = ob_test_setup ();
  model = ob_raspi_example ();
  b = ob_test_gpio_board ();
  empty = ob_raspi_loop (model,0,17,27,true,true,b,@() true);
  assert (empty.stopped && isempty (empty.t) && isempty (b.configured));
  partial = ob_raspi_loop (model,[0 10],17,27,true,true,b,@() b.count == 1);
  assert (partial.stopped && isequal (partial.t,0) && numel (partial.elapsed)==1);
  assert (b.written,[27 0]);
  assert (all (strcmp (b.modes,'unset')));
  graphics_toolkit ('qt');
  previous = get (0,'defaultfigurevisible');
  set (0,'defaultfigurevisible','off');
  editor = panel = [];
  unwind_protect
    editor = octave_blocks ();
    click (findall (editor,'label','Button to LED example (offline)'));
    click (findall (editor,'label','Map pins and run...'));
    panel = getappdata (editor,'ob_gpio_panel');
    widget = @(tag) findobj (panel,'tag',tag);
    set (widget ('inputs'),'string','17');
    set (widget ('outputs'),'string','27');
    set (widget ('board'),'string','raspi()');
    click (widget ('preview'));
    samples = get (widget ('samples'),'data');
    assert (samples,[(0:.25:1)' [0;1;1;0;0] [0;0;1;1;0]]);
    click (widget ('live'));
    assert (! isempty (strfind (get (widget ('status'),'string'),'existing raspi')));
    assert (isempty (get (widget ('samples'),'data')));
    set (widget ('outputs'),'string','17');
    click (widget ('preview'));
    assert (! isempty (strfind (get (widget ('status'),'string'),'only once')));
    set (widget ('outputs'),'string','27+1');
    click (widget ('preview'));
    assert (! isempty (strfind (get (widget ('status'),'string'),'space-separated')));
    assert (strcmp (get (widget ('stop'),'enable'),'off'));
    assert (isequal (guidata (editor).model,model));
    delete (editor);
    assert (! ishghandle (panel));
  unwind_protect_cleanup
    if (ishghandle (panel)), delete (panel); endif
    if (ishghandle (editor)), delete (editor); endif
    set (0,'defaultfigurevisible',previous);
  end_unwind_protect
  disp ('GPIO panel and cancellation checks passed');
endfunction

function click (widget)
  assert (isscalar (widget));
  feval (get (widget,'callback'),widget,[]);
endfunction
